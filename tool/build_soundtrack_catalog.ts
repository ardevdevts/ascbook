#!/usr/bin/env bun
/**
 * Builds the downloadable soundtrack catalog.
 *
 * Each spec entry points at a Wikimedia Commons recording whose license is
 * public domain, CC0, or CC BY. This script:
 *   1. resolves the Commons audio file to a small MP3 transcode (or original
 *      MP3 when that is already the source),
 *   2. picks a 38-second excerpt with steady, audible energy (or uses the
 *      pinned `startSeconds` from the spec),
 *   3. crossfades the excerpt into a seamless loop, normalizes loudness, and
 *      encodes a 112 kbps MP3,
 *   4. computes size and SHA-256, and
 *   5. writes `assets/soundtrack/catalog.json` and the attribution README.
 *
 * Built MP3s stay under `build/soundtrack_catalog/` (git-ignored) and are
 * uploaded to the GitHub release with `tool/upload_soundtrack_catalog.ts`.
 *
 *   bun tool/build_soundtrack_catalog.ts
 *   bun tool/build_soundtrack_catalog.ts --only km-horroriffic
 */
import { spawn, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import {
  attributionFor,
  SOUNDTRACK_CATALOG_RELEASE_TAG,
  SOUNDTRACK_CATALOG_RELEASE_URL,
  SOUNDTRACK_CATALOG_SPEC,
  type SoundtrackCatalogSpecTrack,
  sourcePageUrl,
} from "./soundtrack_catalog_spec.ts";

const SAMPLE_RATE = 44100;
const SCAN_RATE = 8000;
const TARGET_RMS = 0.11;
const PEAK_CEILING = 0.92;
const MP3_BITRATE = "112k";
const USER_AGENT = "MestioraCatalogBuilder/0.1 (local build script)";

const root = resolve(import.meta.dir, "..");
const outDir = join(root, "build", "soundtrack_catalog");
const audioDir = join(outDir, "audio");
const manifestPath = join(root, "assets", "soundtrack", "catalog.json");
const readmePath = join(root, "assets", "soundtrack", "README.md");
const sourceCacheDir = join(tmpdir(), "mestiora-soundtrack-catalog-sources");
const workDir = mkdtempSync(join(tmpdir(), "mestiora-soundtrack-catalog-"));

mkdirSync(audioDir, { recursive: true });
mkdirSync(sourceCacheDir, { recursive: true });
mkdirSync(join(root, "assets", "soundtrack"), { recursive: true });

const onlyArg = process.argv.indexOf("--only");
const only = new Set(
  onlyArg >= 0 && process.argv[onlyArg + 1]
    ? process.argv[onlyArg + 1].split(",").map((value) => value.trim())
    : [],
);
const specs = SOUNDTRACK_CATALOG_SPEC.filter(
  (spec) => only.size === 0 || only.has(spec.id),
);

function runChecked(command: string[], label: string, cwd?: string) {
  const result = spawnSync(command[0], command.slice(1), {
    stdio: ["ignore", "pipe", "pipe"],
    cwd,
    maxBuffer: 256 * 1024 * 1024,
  });
  if (result.status !== 0) {
    const stderr = result.stderr?.toString() ?? "";
    throw new Error(`${label} failed with exit code ${result.status}: ${stderr.slice(0, 400)}`);
  }
  return result.stdout;
}

function curlJson(url: string): any {
  const out = runChecked(
    ["curl", "-sS", "--fail", "--max-time", "60", "-A", USER_AGENT, url],
    `fetch ${url}`,
  );
  return JSON.parse(out.toString());
}

function cleanMetadata(value: any): string {
  return String(value?.value ?? "")
    .replace(/<[^>]*>/g, " ")
    .replace(/\s+/g, " ")
    .trim();
}

type SourceResolution = {
  downloadUrl: string;
  license: string;
  artist: string;
  duration: number;
  descriptionUrl: string;
};

function resolveSources(tracks: SoundtrackCatalogSpecTrack[]): Map<string, SourceResolution> {
  const byTitle = new Map<string, SourceResolution>();
  for (let i = 0; i < tracks.length; i += 20) {
    const batch = tracks.slice(i, i + 20);
    const url = new URL("https://commons.wikimedia.org/w/api.php");
    url.searchParams.set("action", "query");
    url.searchParams.set("titles", batch.map((track) => track.sourceTitle).join("|"));
    url.searchParams.set("prop", "videoinfo");
    url.searchParams.set("viprop", "url|size|mime|derivatives|extmetadata");
    url.searchParams.set("format", "json");
    const data = curlJson(url.toString());
    const pages = new Map<string, any>();
    for (const page of Object.values(data.query?.pages ?? {}) as any[]) {
      pages.set(page.title, page);
    }
    for (const track of batch) {
      const page = pages.get(track.sourceTitle);
      const info = page?.videoinfo?.[0];
      if (!info) {
        throw new Error(`Commons file not found: ${track.sourceTitle}`);
      }
      const license = cleanMetadata(info.extmetadata?.LicenseShortName);
      if (
        !/^(Public domain|CC0|CC BY)/i.test(license) ||
        /(SA|NC|ND)\b/i.test(license)
      ) {
        throw new Error(
          `${track.id}: disallowed recording license "${license}" on ${track.sourceTitle}`,
        );
      }
      if (!license.toLowerCase().startsWith(track.license.toLowerCase().slice(0, 5))) {
        console.warn(
          `${track.id}: spec license "${track.license}" differs from Commons "${license}"`,
        );
      }
      const derivative = (info.derivatives ?? []).find(
        (entry: any) => entry.type === "audio/mpeg",
      )?.src;
      const downloadUrl = derivative ?? (info.mime === "audio/mpeg" ? info.url : "");
      if (!downloadUrl) {
        throw new Error(`${track.id}: no MP3 source or transcode available`);
      }
      byTitle.set(track.sourceTitle, {
        downloadUrl,
        license,
        artist: cleanMetadata(info.extmetadata?.Artist),
        duration: Number(info.duration ?? 0),
        descriptionUrl: String(info.descriptionurl ?? ""),
      });
    }
  }
  return byTitle;
}

function runAsync(command: string[]): Promise<void> {
  return new Promise((resolvePromise, rejectPromise) => {
    const child = spawn(command[0], command.slice(1), {
      stdio: ["ignore", "ignore", "pipe"],
    });
    let stderr = "";
    child.stderr?.on("data", (chunk) => {
      if (stderr.length < 400) stderr += chunk.toString();
    });
    child.on("error", rejectPromise);
    child.on("close", (code) => {
      if (code === 0) {
        resolvePromise();
      } else {
        rejectPromise(new Error(`${command[0]} exited ${code}: ${stderr.slice(0, 300)}`));
      }
    });
  });
}

async function downloadSource(
  track: SoundtrackCatalogSpecTrack,
  source: SourceResolution,
): Promise<string> {
  const cached = join(sourceCacheDir, `${track.id}.mp3`);
  if (existsSync(cached) && readFileSync(cached).length > 20_000) return cached;
  console.log(`download  ${track.id}`);
  const temporary = `${cached}.part`;
  let lastError: unknown;
  for (let attempt = 1; attempt <= 4; attempt++) {
    try {
      await runAsync([
        "curl",
        "-L",
        "--fail",
        "--silent",
        "--show-error",
        "--max-time",
        "300",
        "--retry",
        "2",
        "--retry-delay",
        "1",
        "-A",
        USER_AGENT,
        "-o",
        temporary,
        source.downloadUrl,
      ]);
      if (readFileSync(temporary).length < 10_000) {
        throw new Error("downloaded source is too small");
      }
      spawnSync("mv", [temporary, cached]);
      return cached;
    } catch (error) {
      lastError = error;
      try {
        rmSync(temporary, { force: true });
      } catch {
        // Ignore cleanup failures before retrying.
      }
      if (attempt < 4) {
        console.log(`retry     ${track.id} (${attempt}/4)`);
        await new Promise((resolvePromise) => setTimeout(resolvePromise, attempt * 1500));
      }
    }
  }
  throw new Error(`${track.id}: download failed: ${String(lastError)}`);
}

async function downloadAll(
  tracks: SoundtrackCatalogSpecTrack[],
  sources: Map<string, SourceResolution>,
  concurrency = 5,
): Promise<void> {
  const queue = [...tracks];
  const workers = Array.from(
    { length: Math.min(concurrency, Math.max(1, queue.length)) },
    async () => {
      while (queue.length > 0) {
        const track = queue.shift()!;
        await downloadSource(track, sources.get(track.sourceTitle)!);
      }
    },
  );
  await Promise.all(workers);
}

function probeDuration(path: string): number {
  const out = runChecked(
    [
      "ffprobe",
      "-v",
      "error",
      "-show_entries",
      "format=duration",
      "-of",
      "default=noprint_wrappers=1:nokey=1",
      path,
    ],
    `probe ${path}`,
  );
  return Number(out.toString().trim());
}

function scanRms(sourcePath: string): number[] {
  const out = runChecked(
    [
      "ffmpeg",
      "-hide_banner",
      "-loglevel",
      "error",
      "-i",
      sourcePath,
      "-map",
      "0:a:0",
      "-vn",
      "-ac",
      "1",
      "-ar",
      String(SCAN_RATE),
      "-f",
      "f32le",
      "pipe:1",
    ],
    `scan ${sourcePath}`,
  );
  const samples = new Float32Array(
    out.buffer,
    out.byteOffset,
    Math.floor(out.byteLength / 4),
  );
  const seconds = Math.floor(samples.length / SCAN_RATE);
  const rms: number[] = [];
  for (let second = 0; second < seconds; second++) {
    let sum = 0;
    const start = second * SCAN_RATE;
    for (let i = 0; i < SCAN_RATE; i++) {
      const value = samples[start + i];
      sum += value * value;
    }
    rms.push(Math.sqrt(sum / SCAN_RATE));
  }
  return rms;
}

function chooseStart(
  track: SoundtrackCatalogSpecTrack,
  duration: number,
  rms: number[],
  loopSeconds: number,
  fadeSeconds: number,
): number {
  if (track.startSeconds != null) return track.startSeconds;
  const total = loopSeconds + fadeSeconds;
  const maxStart = Math.max(0, duration - total - 0.5);
  if (maxStart <= 0) {
    throw new Error(`${track.id}: source ${duration.toFixed(1)}s is too short for ${total}s`);
  }
  const minStart = duration > 90 ? Math.min(maxStart, duration * 0.04) : 0;
  const upperStart = Math.min(maxStart, duration > 90 ? duration * 0.7 : maxStart);
  let bestStart = minStart;
  let bestScore = -1;
  for (let start = minStart; start <= upperStart + 1e-6; start += 0.5) {
    const from = Math.floor(start);
    const to = Math.min(rms.length, Math.ceil(start + loopSeconds));
    if (to <= from) continue;
    let energy = 0;
    let quiet = 0;
    let count = 0;
    for (let second = from; second < to; second++) {
      const value = rms[second] ?? 0;
      energy += value * value;
      if (value < 0.004) quiet++;
      count++;
    }
    if (count === 0) continue;
    const score = Math.sqrt(energy / count) - quiet * 0.0015;
    if (score > bestScore) {
      bestScore = score;
      bestStart = start;
    }
  }
  return Math.round(bestStart * 10) / 10;
}

function smoothstep(x: number): number {
  const t = Math.max(0, Math.min(1, x));
  return t * t * (3 - 2 * t);
}

function buildLoop(
  track: SoundtrackCatalogSpecTrack,
  sourcePath: string,
  startSeconds: number,
  loopSeconds: number,
  fadeSeconds: number,
): Float32Array {
  const rawPath = join(workDir, `${track.id}.f32le`);
  const total = loopSeconds + fadeSeconds;
  runChecked(
    [
      "ffmpeg",
      "-hide_banner",
      "-loglevel",
      "error",
      "-y",
      "-ss",
      String(startSeconds),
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
    `decode ${track.id}`,
  );
  const bytes = readFileSync(rawPath);
  const source = new Float32Array(bytes.buffer, bytes.byteOffset, bytes.byteLength / 4);
  const loopFrames = Math.round(loopSeconds * SAMPLE_RATE);
  const fadeFrames = Math.round(fadeSeconds * SAMPLE_RATE);
  const availableFrames = Math.floor(source.length / 2);
  if (availableFrames < loopFrames + fadeFrames) {
    throw new Error(
      `${track.id}: source excerpt has ${availableFrames} frames, need ${loopFrames + fadeFrames}`,
    );
  }
  const out = new Float32Array(loopFrames * 2);
  for (let frame = 0; frame < loopFrames; frame++) {
    const main = frame * 2;
    const tail = (frame + loopFrames) * 2;
    if (frame < fadeFrames) {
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
  return out;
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

function buildTrack(
  track: SoundtrackCatalogSpecTrack,
  source: SourceResolution,
  sourcePath: string,
): {
  manifestEntry: Record<string, unknown>;
  startSeconds: number;
  duration: number;
  sizeBytes: number;
  sha256: string;
} {
  const duration = probeDuration(sourcePath);
  const loopSeconds = track.loopSeconds ?? 38;
  const fadeSeconds = track.fadeSeconds ?? 2.2;
  const rms = scanRms(sourcePath);
  const startSeconds = chooseStart(track, duration, rms, loopSeconds, fadeSeconds);
  const samples = buildLoop(track, sourcePath, startSeconds, loopSeconds, fadeSeconds);
  const wavPath = join(workDir, `${track.id}.wav`);
  const mp3Path = join(audioDir, `${track.id}.mp3`);
  writeWav(samples, wavPath);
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
      MP3_BITRATE,
      "-ar",
      String(SAMPLE_RATE),
      "-ac",
      "2",
      "-metadata",
      `title=${track.title}`,
      "-metadata",
      `artist=${track.composer}`,
      "-metadata",
      `album=Reading soundtrack catalog`,
      mp3Path,
    ],
    `encode ${track.id}`,
  );
  rmSync(wavPath, { force: true });
  const bytes = readFileSync(mp3Path);
  const sha256 = createHash("sha256").update(bytes).digest("hex");
  const actualDuration = probeDuration(mp3Path);
  const fileName = `${track.id}.mp3`;
  const manifestEntry = {
    id: track.id,
    title: track.title,
    composer: track.composer,
    year: track.year,
    performer: track.performer,
    mood: track.mood,
    moodGroup: track.moodGroup,
    kind: track.kind,
    description: track.description,
    traits: track.traits,
    instrumentation: track.instrumentation,
    useFor: track.useFor,
    avoidFor: track.avoidFor,
    energy: track.energy,
    warmth: track.warmth,
    defaultVolume: track.defaultVolume,
    cueReason: track.cueReason,
    sourceName: track.sourceName,
    sourceUrl: sourcePageUrl(track),
    license: track.license,
    licenseUrl: track.licenseUrl,
    attribution: attributionFor(track),
    downloadUrl: `${SOUNDTRACK_CATALOG_RELEASE_URL}/${fileName}`,
    fileName,
    sizeBytes: bytes.length,
    sha256,
    loopSeconds: Math.round(actualDuration * 10) / 10,
  };
  console.log(
    `${track.id}.mp3  ${actualDuration.toFixed(1)}s  ${(bytes.length / 1024).toFixed(0)} KB  start=${startSeconds.toFixed(1)}s`,
  );
  return {
    manifestEntry,
    startSeconds,
    duration,
    sizeBytes: bytes.length,
    sha256,
  };
}

const existingManifest = existsSync(manifestPath)
  ? JSON.parse(readFileSync(manifestPath, "utf8"))
  : null;
const existingById = new Map<string, Record<string, unknown>>(
  (existingManifest?.tracks ?? []).map((entry: Record<string, unknown>) => [
    entry.id as string,
    entry,
  ]),
);

const sources = resolveSources(specs);
await downloadAll(specs, sources);
const entries: Record<string, unknown>[] = [];
const report: Record<string, unknown>[] = [];
let totalBytes = 0;

for (const spec of specs) {
  const source = sources.get(spec.sourceTitle)!;
  const sourcePath = join(sourceCacheDir, `${spec.id}.mp3`);
  const result = buildTrack(spec, source, sourcePath);
  entries.push(result.manifestEntry);
  totalBytes += result.sizeBytes;
  report.push({
    id: spec.id,
    sourceTitle: spec.sourceTitle,
    sourceUrl: sourcePageUrl(spec),
    sourceDownloadUrl: source.downloadUrl,
    license: spec.license,
    commonsLicense: source.license,
    durationSeconds: Math.round(result.duration * 10) / 10,
    startSeconds: result.startSeconds,
    loopSeconds: result.manifestEntry.loopSeconds,
    sizeBytes: result.sizeBytes,
    sha256: result.sha256,
  });
}

// A partial `--only` run updates those entries in an existing manifest.
const tracks =
  only.size > 0 && existingManifest
    ? SOUNDTRACK_CATALOG_SPEC.map(
        (spec) => entries.find((entry) => entry.id === spec.id) ?? existingById.get(spec.id),
      ).filter(Boolean)
    : entries;

const manifest = {
  version: 1,
  releaseTag: SOUNDTRACK_CATALOG_RELEASE_TAG,
  generatedAt: new Date().toISOString(),
  tracks,
};
writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);
writeFileSync(
  join(outDir, "catalog.json"),
  `${JSON.stringify(manifest, null, 2)}\n`,
);
writeFileSync(
  join(outDir, "build_report.json"),
  `${JSON.stringify(report, null, 2)}\n`,
);

// Keep the full attribution/source list readable in the repository.
const readmeLines = [
  "# Downloadable soundtrack catalog",
  "",
  "This directory holds the manifest for the optional downloadable music",
  "catalog. The MP3 loops are **not bundled in the app binary**; the app",
  "downloads them on demand from the GitHub release below and verifies each",
  "file's size and SHA-256 before installing it.",
  "",
  `- Release tag: \`${SOUNDTRACK_CATALOG_RELEASE_TAG}\``,
  `- Release URL: <${SOUNDTRACK_CATALOG_RELEASE_URL}>`,
  "- Manifest: [`catalog.json`](catalog.json)",
  "- Build tool: `tool/build_soundtrack_catalog.ts`",
  "- Upload tool: `tool/upload_soundtrack_catalog.ts`",
  "- GitHub Actions workflow: `.github/workflows/soundtrack-catalog.yml`",
  "",
  `The curated source list in \`tool/soundtrack_catalog_spec.ts\` contains ${SOUNDTRACK_CATALOG_SPEC.length} tracks`,
  "(30 public-domain classical works and 18 CC0/CC BY instrumental or ambient",
  "pieces, 8 per mood). The manifest contains only tracks that have been built;",
  "a partial build such as `--only km-horroriffic` writes a partial manifest",
  "until the full build is run without `--only`.",
  "",
  ...(tracks.length < SOUNDTRACK_CATALOG_SPEC.length
    ? [
        "## Current build status",
        "",
        `This manifest currently contains ${tracks.length} of ${SOUNDTRACK_CATALOG_SPEC.length} built tracks.`,
        "Run the **Soundtrack catalog** GitHub Actions workflow (or the local",
        "build/upload commands below) to complete the catalog and publish the",
        "GitHub release. The remaining curated entries are listed below.",
        "",
      ]
    : []),
  "Every recording is from Wikimedia Commons and is public domain, CC0 1.0,",
  "or CC BY (3.0, 3.0 US, or 4.0). No share-alike, non-commercial, or",
  "no-derivatives recording is used. Each loop is an edited excerpt: trimmed,",
  "crossfaded for seamless looping, loudness-normalized, and encoded at",
  "112 kbps MP3 (about 38 seconds each).",
  "",
  "## Tracks and attribution",
  "",
  "| Id | Title | Composer / artist | Year | Performer / recording | License | Source |",
  "| --- | --- | --- | --- | --- | --- | --- |",
  ...SOUNDTRACK_CATALOG_SPEC.map(
    (track) =>
      `| \`${track.id}\` | ${track.title.replace(/\|/g, "\\|")} | ${track.composer} | ${track.year} | ${track.performer} | ${track.license} | [Commons](${sourcePageUrl(track)}) |`,
  ),
  "",
  "## Full attribution notices",
  "",
  ...SOUNDTRACK_CATALOG_SPEC.flatMap((track) => [
    `- **${track.id}** — ${attributionFor(track)} Source: <${sourcePageUrl(track)}>. License: ${track.license} <${track.licenseUrl}>.`,
  ]),
  "",
  "## Rebuilding and publishing",
  "",
  "Run the **Soundtrack catalog** workflow from the repository's **Actions** tab",
  "(or push a change to the catalog spec/tooling on `master`). The workflow",
  "downloads the sources, builds all 48 looped MP3s, uploads them to the GitHub",
  "release, and commits the refreshed `catalog.json` and README back to the",
  "branch. It uses GitHub-hosted runner bandwidth instead of local data.",
  "",
  "To build locally instead:",
  "",
  "```sh",
  "bun tool/build_soundtrack_catalog.ts",
  "bun tool/upload_soundtrack_catalog.ts",
  "```",
  "",
  "The build writes MP3s to `build/soundtrack_catalog/audio/` and updates",
  "`assets/soundtrack/catalog.json`. It downloads the source recordings from",
  "Wikimedia Commons, so use the workflow if you want to avoid that local data",
  "use. The upload tool verifies every built file against the manifest",
  "(`--dry-run` works offline) and creates or updates the GitHub release with",
  "every MP3 plus `catalog.json`. The app loads the bundled manifest and never",
  "depends on a third-party music API at runtime.",
  "",
];
writeFileSync(readmePath, readmeLines.join("\n"));

rmSync(workDir, { recursive: true, force: true });
console.log(
  `\nBuilt ${entries.length} track(s), ${(totalBytes / (1024 * 1024)).toFixed(1)} MB total.`,
);
console.log(`Manifest: ${manifestPath}`);
console.log(`Audio:    ${audioDir}`);
