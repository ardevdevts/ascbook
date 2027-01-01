#!/usr/bin/env bun
/**
 * Builds the six bundled soundtrack loops from public recordings.
 *
 * Every source is a recording on Wikimedia Commons with a public-domain, CC0,
 * or CC BY 3.0 license. This script downloads each recording, cuts an excerpt,
 * makes it loop cleanly with a short crossfade, normalizes loudness, and
 * encodes the result as 112 kbps MP3 with ffmpeg/libmp3lame.
 *
 * The generated MP3 files are committed under assets/audio/, so running the
 * app never needs the network. Re-run this only to refresh the excerpts:
 *
 *   bun tool/build_soundtrack.ts
 *
 * Attribution and source links for the committed files are recorded in
 * assets/audio/README.md and in lib/features/soundtrack/soundtrack_models.dart.
 */
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

const SAMPLE_RATE = 44100;
const TARGET_RMS = 0.11; // about -19 dBFS, so every loop sits at a similar bed level
const PEAK_CEILING = 0.92;
const USER_AGENT = "MestioraSoundtrackBuilder/0.1 (local build script)";

type TrackSpec = {
  id: string;
  title: string;
  source: string;
  license: string;
  downloadUrl: string;
  startSeconds: number;
  loopSeconds: number;
  fadeSeconds: number;
};

const SPECS: TrackSpec[] = [
  {
    id: "danse_macabre",
    title: "Danse Macabre, Op. 40 — Philadelphia Symphony Orchestra / Stokowski (1925)",
    source: "https://commons.wikimedia.org/wiki/File:PhiladelphiaSymphonyOrchestra-DanseMacabre.ogg",
    license: "Public domain",
    downloadUrl:
      "https://upload.wikimedia.org/wikipedia/commons/7/76/PhiladelphiaSymphonyOrchestra-DanseMacabre.ogg",
    startSeconds: 82,
    loopSeconds: 36,
    fadeSeconds: 2.2,
  },
  {
    id: "gymnopedie_no_1",
    title: "Gymnopédie No. 1 — Teknopazzo",
    source: "https://commons.wikimedia.org/wiki/File:Gymnopedie_No._1..ogg",
    license: "CC0 1.0",
    downloadUrl:
      "https://commons.wikimedia.org/wiki/Special:FilePath/Gymnopedie_No._1..ogg",
    startSeconds: 14,
    loopSeconds: 38,
    fadeSeconds: 2.4,
  },
  {
    id: "morning_mood",
    title: "Morning Mood (Peer Gynt Suite No. 1, Op. 46) — Musopen Symphony Orchestra",
    source: "https://commons.wikimedia.org/wiki/File:Musopen_-_Morning.ogg",
    license: "Public domain (Musopen)",
    downloadUrl:
      "https://upload.wikimedia.org/wikipedia/commons/1/1a/Musopen_-_Morning.ogg",
    startSeconds: 46,
    loopSeconds: 38,
    fadeSeconds: 2.4,
  },
  {
    id: "sugar_plum_fairy",
    title: "Dance of the Sugar Plum Fairy — Kevin MacLeod",
    source:
      "https://commons.wikimedia.org/wiki/File:Dance_of_the_Sugar_Plum_Fairy_(ISRC_USUAN1100625).mp3",
    license: "CC BY 3.0 (Kevin MacLeod, incompetech.com)",
    downloadUrl:
      "https://upload.wikimedia.org/wikipedia/commons/d/d1/Dance_of_the_Sugar_Plum_Fairy_%28ISRC_USUAN1100625%29.mp3",
    startSeconds: 22,
    loopSeconds: 36,
    fadeSeconds: 2.0,
  },
  {
    id: "mountain_king",
    title: "In the Hall of the Mountain King (Peer Gynt Suite No. 1, Op. 46) — Musopen Symphony Orchestra",
    source:
      "https://commons.wikimedia.org/wiki/File:Grieg_-_Peer_Gynt_Suite_No._1,_Op._46_-_IV._In_the_Hall_of_the_Mountain_King_(Musopen_Symphony).flac",
    license: "Public domain (Musopen)",
    downloadUrl:
      "https://commons.wikimedia.org/wiki/Special:FilePath/Grieg_-_Peer_Gynt_Suite_No._1%2C_Op._46_-_IV._In_the_Hall_of_the_Mountain_King_%28Musopen_Symphony%29.flac",
    startSeconds: 95,
    loopSeconds: 36,
    fadeSeconds: 1.6,
  },
  {
    id: "canon_in_d",
    title: "Canon in D — The United States Air Force Band, Strolling Strings",
    source:
      "https://commons.wikimedia.org/wiki/File:Canon_(2004)_-_Strolling_Strings_-_United_States_Air_Force_Band.mp3",
    license: "Public domain (U.S. Air Force Band)",
    downloadUrl:
      "https://upload.wikimedia.org/wikipedia/commons/1/12/Canon_%282004%29_-_Strolling_Strings_-_United_States_Air_Force_Band.mp3",
    startSeconds: 10,
    loopSeconds: 38,
    fadeSeconds: 2.4,
  },
];

const root = resolve(import.meta.dir, "..");
const outDir = join(root, "assets", "audio");
const cacheDir = join(tmpdir(), "mestiora-soundtrack-sources");
const workDir = mkdtempSync(join(tmpdir(), "mestiora-soundtrack-"));
mkdirSync(outDir, { recursive: true });
mkdirSync(cacheDir, { recursive: true });

function runChecked(command: string[], label: string) {
  const result = spawnSync(command[0], command.slice(1), { stdio: "inherit" });
  if (result.status !== 0) {
    throw new Error(`${label} failed with exit code ${result.status}`);
  }
}

function download(spec: TrackSpec): string {
  const cached = join(cacheDir, spec.id + sourceExtension(spec.downloadUrl));
  if (existsSync(cached) && readFileSync(cached).length > 50_000) return cached;
  console.log(`download  ${spec.id}`);
  runChecked(
    [
      "curl",
      "-L",
      "--fail",
      "--silent",
      "--show-error",
      "--max-time",
      "240",
      "-A",
      USER_AGENT,
      "-o",
      cached,
      spec.downloadUrl,
    ],
    `download ${spec.id}`,
  );
  return cached;
}

function sourceExtension(url: string): string {
  if (/\.flac(?:$|\?)/i.test(url)) return ".flac";
  if (/\.mp3(?:$|\?)/i.test(url)) return ".mp3";
  if (/\.oga(?:$|\?)/i.test(url)) return ".oga";
  return ".ogg";
}

function smoothstep(x: number): number {
  const t = Math.max(0, Math.min(1, x));
  return t * t * (3 - 2 * t);
}

/** Cuts [start, start + loop + fade], then blends the extra tail into the start. */
function buildLoop(spec: TrackSpec, sourcePath: string): { samples: Float32Array; seconds: number } {
  const rawPath = join(workDir, spec.id + ".f32le");
  const total = spec.loopSeconds + spec.fadeSeconds;
  runChecked(
    [
      "ffmpeg",
      "-hide_banner",
      "-loglevel",
      "error",
      "-y",
      "-ss",
      String(spec.startSeconds),
      "-t",
      String(total),
      "-i",
      sourcePath,
      "-map",
      "0:a:0",
      "-vn",
      "-ac",
      "2",
      "-ar",
      String(SAMPLE_RATE),
      "-f",
      "f32le",
      rawPath,
    ],
    `decode ${spec.id}`,
  );
  const bytes = readFileSync(rawPath);
  const source = new Float32Array(bytes.buffer, bytes.byteOffset, bytes.byteLength / 4);
  const loopFrames = Math.round(spec.loopSeconds * SAMPLE_RATE);
  const fadeFrames = Math.round(spec.fadeSeconds * SAMPLE_RATE);
  const availableFrames = Math.floor(source.length / 2);
  if (availableFrames < loopFrames + fadeFrames) {
    throw new Error(
      `${spec.id}: source excerpt has ${availableFrames} frames, need ${loopFrames + fadeFrames}`,
    );
  }
  const out = new Float32Array(loopFrames * 2);
  for (let frame = 0; frame < loopFrames; frame++) {
    const main = frame * 2;
    const tail = (frame + loopFrames) * 2;
    if (frame < fadeFrames) {
      // At frame 0 the output is the audio from one loop later, so the wrap
      // from the last output frame back to frame 0 continues the performance.
      const mix = smoothstep(frame / fadeFrames);
      for (let channel = 0; channel < 2; channel++) {
        out[main + channel] =
          source[main + channel] * mix + source[tail + channel] * (1 - mix);
      }
    } else {
      out[main] = source[main];
      out[main + 1] = source[main + 1];
    }
  }

  // Normalize to a consistent bed loudness, then guard the peak.
  let sumSquares = 0;
  let peak = 0;
  for (let i = 0; i < out.length; i++) {
    sumSquares += out[i] * out[i];
    peak = Math.max(peak, Math.abs(out[i]));
  }
  const rms = Math.sqrt(sumSquares / out.length);
  let gain = rms > 1e-6 ? TARGET_RMS / rms : 1;
  if (peak * gain > PEAK_CEILING) gain = PEAK_CEILING / peak;
  for (let i = 0; i < out.length; i++) out[i] *= gain;
  rmSync(rawPath, { force: true });
  return { samples: out, seconds: spec.loopSeconds };
}

function writeWav(samples: Float32Array, path: string) {
  const channels = 2;
  const bytesPerSample = 2;
  const frames = samples.length / 2;
  const dataLength = samples.length * bytesPerSample;
  const buffer = Buffer.alloc(44 + dataLength);
  buffer.write("RIFF", 0);
  buffer.writeUInt32LE(36 + dataLength, 4);
  buffer.write("WAVE", 8);
  buffer.write("fmt ", 12);
  buffer.writeUInt32LE(16, 16);
  buffer.writeUInt16LE(1, 20);
  buffer.writeUInt16LE(channels, 22);
  buffer.writeUInt32LE(SAMPLE_RATE, 24);
  buffer.writeUInt32LE(SAMPLE_RATE * channels * bytesPerSample, 28);
  buffer.writeUInt16LE(channels * bytesPerSample, 32);
  buffer.writeUInt16LE(16, 34);
  buffer.write("data", 36);
  buffer.writeUInt32LE(dataLength, 40);
  for (let i = 0; i < frames * 2; i++) {
    const value = Math.max(-1, Math.min(1, samples[i]));
    buffer.writeInt16LE(Math.round(value * 32767), 44 + i * 2);
  }
  writeFileSync(path, buffer);
}

for (const spec of SPECS) {
  const started = performance.now();
  const sourcePath = download(spec);
  const loop = buildLoop(spec, sourcePath);
  const wavPath = join(workDir, spec.id + ".wav");
  const mp3Path = join(outDir, spec.id + ".mp3");
  writeWav(loop.samples, wavPath);
  runChecked(
    [
      "ffmpeg",
      "-hide_banner",
      "-loglevel",
      "error",
      "-y",
      "-i",
      wavPath,
      "-codec:a",
      "libmp3lame",
      "-b:a",
      "112k",
      "-ar",
      String(SAMPLE_RATE),
      "-ac",
      "2",
      mp3Path,
    ],
    `encode ${spec.id}`,
  );
  console.log(
    `${spec.id}.mp3  ${loop.seconds.toFixed(1)}s  (${Math.round(performance.now() - started)} ms)`,
  );
}
rmSync(workDir, { recursive: true, force: true });
