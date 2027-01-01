#!/usr/bin/env bun
/**
 * Synthesizes the six instrumental loops bundled with the reading soundtrack.
 *
 * Every sound is generated from oscillators and deterministic noise in this
 * script, so the tracks are original to Mestiora and reproducible. The WAVs are
 * encoded to MP3 with ffmpeg (libmp3lame).
 *
 * Usage: bun tool/generate_soundtrack.ts
 */
import { spawnSync } from "node:child_process";
import { mkdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

const SAMPLE_RATE = 44100;
const TWO_PI = Math.PI * 2;

type Buffer = {
  left: Float32Array;
  right: Float32Array;
  duration: number;
};

type Partial = [multiple: number, gain: number];

type VoiceOptions = {
  start: number;
  dur: number;
  freq: number;
  amp: number;
  pan?: number;
  partials?: Partial[];
  attack?: number;
  release?: number;
  decay?: number;
  vibratoRate?: number;
  vibratoDepth?: number;
  detune?: number;
};

type NoiseOptions = {
  amp: number;
  lowCut?: number;
  highCut?: number;
  lfoRate?: number;
  lfoDepth?: number;
  fade?: number;
  pan?: number;
  seed?: number;
  riseStart?: number;
  riseEnd?: number;
};

function makeBuffer(duration: number): Buffer {
  const length = Math.round(duration * SAMPLE_RATE);
  return {
    left: new Float32Array(length),
    right: new Float32Array(length),
    duration: length / SAMPLE_RATE,
  };
}

function clamp(value: number, low: number, high: number): number {
  return Math.max(low, Math.min(high, value));
}

function addWrapped(buffer: Buffer, index: number, left: number, right: number) {
  const length = buffer.left.length;
  const i = ((index % length) + length) % length;
  buffer.left[i] += left;
  buffer.right[i] += right;
}

function panGains(pan: number): [number, number] {
  const p = clamp(pan, -1, 1);
  return [1 - Math.max(0, p), 1 + Math.min(0, p)];
}

/** Adds an enveloped, optionally detuned harmonic voice. */
function addVoice(buffer: Buffer, options: VoiceOptions) {
  const partials = options.partials ?? [
    [1, 1],
  ];
  const attack = Math.max(0.001, options.attack ?? 0.01);
  const release = Math.max(0.001, options.release ?? 0.08);
  const decay = options.decay ?? 0;
  const vibratoRate = options.vibratoRate ?? 0;
  const vibratoDepth = options.vibratoDepth ?? 0;
  const detune = options.detune ?? 0;
  const [gainL, gainR] = panGains(options.pan ?? 0);
  const startIndex = Math.round(options.start * SAMPLE_RATE);
  const sampleCount = Math.max(1, Math.round(options.dur * SAMPLE_RATE));
  const frequencyL = options.freq * (1 - detune);
  const frequencyR = options.freq * (1 + detune);

  // Keep a little tail beyond dur for the release, wrapped circularly so the
  // last notes of the loop decay into its first notes without a click.
  for (let n = 0; n < sampleCount; n++) {
    const t = n / SAMPLE_RATE;
    let envelope = 1;
    if (t < attack) {
      const x = t / attack;
      envelope *= x * x * (3 - 2 * x);
    }
    const remaining = options.dur - t;
    if (remaining < release) {
      const x = clamp(remaining / release, 0, 1);
      envelope *= x * x * (3 - 2 * x);
    }
    if (decay > 0) envelope *= Math.exp(-t * decay);
    if (envelope <= 0.00001) continue;

    const vibrato = vibratoDepth > 0
      ? Math.sin(TWO_PI * vibratoRate * t) * vibratoDepth
      : 0;
    let left = 0;
    let right = 0;
    for (let h = 0; h < partials.length; h++) {
      const [multiple, gain] = partials[h];
      const phaseL = TWO_PI * frequencyL * multiple * t + vibrato + h * 0.37;
      const phaseR = TWO_PI * frequencyR * multiple * t + vibrato + h * 0.37 + (detune > 0 ? 0.9 : 0);
      left += Math.sin(phaseL) * gain;
      right += Math.sin(phaseR) * gain;
    }
    const amp = options.amp * envelope;
    addWrapped(buffer, startIndex + n, left * amp * gainL, right * amp * gainR);
  }
}

function mulberry32(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function lowpassCoefficient(cutoff: number): number {
  return 1 - Math.exp((-TWO_PI * cutoff) / SAMPLE_RATE);
}

/** Adds colored noise with a loop-safe (edge-faded) envelope. */
function addNoise(buffer: Buffer, options: NoiseOptions) {
  const random = mulberry32(options.seed ?? 7);
  const highCut = options.highCut ?? 8000;
  const lowCut = options.lowCut ?? 0;
  const alphaHigh = lowpassCoefficient(highCut);
  const alphaLow = lowpassCoefficient(Math.max(1, lowCut));
  const fade = options.fade ?? Math.min(2, buffer.duration * 0.1);
  const lfoRate = options.lfoRate ?? 0;
  const lfoDepth = options.lfoDepth ?? 0;
  const [gainL, gainR] = panGains(options.pan ?? 0);
  const length = buffer.left.length;
  let lpHighL = 0;
  let lpHighR = 0;
  let lpLowL = 0;
  let lpLowR = 0;
  for (let n = 0; n < length; n++) {
    const t = n / SAMPLE_RATE;
    const whiteL = random() * 2 - 1;
    const whiteR = random() * 2 - 1;
    lpHighL += alphaHigh * (whiteL - lpHighL);
    lpHighR += alphaHigh * (whiteR - lpHighR);
    let valueL = lpHighL;
    let valueR = lpHighR;
    if (lowCut > 0) {
      lpLowL += alphaLow * (whiteL - lpLowL);
      lpLowR += alphaLow * (whiteR - lpLowR);
      valueL -= lpLowL;
      valueR -= lpLowR;
    }
    let envelope = 1;
    if (fade > 0) envelope *= Math.min(1, t / fade, (buffer.duration - t) / fade);
    if (options.riseStart != null && options.riseEnd != null) {
      const x = clamp((t - options.riseStart) / Math.max(0.01, options.riseEnd - options.riseStart), 0, 1);
      envelope *= x * x * (3 - 2 * x);
    }
    const lfo = lfoRate > 0
      ? 1 - lfoDepth + lfoDepth * (0.5 + 0.5 * Math.sin(TWO_PI * lfoRate * t))
      : 1;
    const amp = options.amp * envelope * lfo;
    buffer.left[n] += valueL * amp * gainL;
    buffer.right[n] += valueR * amp * gainR;
  }
}

function addKick(
  buffer: Buffer,
  start: number,
  amp: number,
  options: { from?: number; to?: number; decay?: number; pan?: number; dur?: number } = {},
) {
  const from = options.from ?? 95;
  const to = options.to ?? 42;
  const decay = options.decay ?? 16;
  const dur = options.dur ?? 0.7;
  const [gainL, gainR] = panGains(options.pan ?? 0);
  const startIndex = Math.round(start * SAMPLE_RATE);
  const count = Math.round(dur * SAMPLE_RATE);
  let phase = 0;
  for (let n = 0; n < count; n++) {
    const t = n / SAMPLE_RATE;
    const frequency = to + (from - to) * Math.exp(-t * 18);
    phase += (TWO_PI * frequency) / SAMPLE_RATE;
    const attack = Math.min(1, t / 0.004);
    const envelope = Math.exp(-t * decay) * attack;
    const value = Math.sin(phase) * envelope * amp;
    addWrapped(buffer, startIndex + n, value * gainL, value * gainR);
  }
}

function addShaker(buffer: Buffer, start: number, amp: number, pan: number, seed: number) {
  const random = mulberry32(seed);
  const dur = 0.09;
  const [gainL, gainR] = panGains(pan);
  const startIndex = Math.round(start * SAMPLE_RATE);
  const count = Math.round(dur * SAMPLE_RATE);
  let lp = 0;
  for (let n = 0; n < count; n++) {
    const t = n / SAMPLE_RATE;
    const white = random() * 2 - 1;
    lp += 0.55 * (white - lp);
    const high = white - lp;
    const envelope = Math.sin((Math.PI * n) / count) ** 2 * Math.exp(-t * 18);
    const value = high * envelope * amp;
    addWrapped(buffer, startIndex + n, value * gainL, value * gainR);
  }
}

/** Ping-pong delay taps, wrapped around the loop. */
function addDelay(buffer: Buffer, taps: Array<[delaySeconds: number, gain: number, cross: boolean]>) {
  const dryL = Float32Array.from(buffer.left);
  const dryR = Float32Array.from(buffer.right);
  const length = buffer.left.length;
  for (const [delay, gain, cross] of taps) {
    const offset = Math.round(delay * SAMPLE_RATE);
    for (let i = 0; i < length; i++) {
      const source = ((i - offset) % length + length) % length;
      buffer.left[i] += (cross ? dryR[source] : dryL[source]) * gain;
      buffer.right[i] += (cross ? dryL[source] : dryR[source]) * gain;
    }
  }
}

function normalize(buffer: Buffer, peak = 0.86) {
  let max = 0;
  for (let i = 0; i < buffer.left.length; i++) {
    max = Math.max(max, Math.abs(buffer.left[i]), Math.abs(buffer.right[i]));
  }
  if (max <= 0) return;
  const gain = peak / max;
  for (let i = 0; i < buffer.left.length; i++) {
    buffer.left[i] *= gain;
    buffer.right[i] *= gain;
  }
}

function writeWav(buffer: Buffer, path: string) {
  const channels = 2;
  const bytesPerSample = 2;
  const dataLength = buffer.left.length * channels * bytesPerSample;
  const out = Buffer.alloc(44 + dataLength);
  out.write("RIFF", 0);
  out.writeUInt32LE(36 + dataLength, 4);
  out.write("WAVE", 8);
  out.write("fmt ", 12);
  out.writeUInt32LE(16, 16);
  out.writeUInt16LE(1, 20);
  out.writeUInt16LE(channels, 22);
  out.writeUInt32LE(SAMPLE_RATE, 24);
  out.writeUInt32LE(SAMPLE_RATE * channels * bytesPerSample, 28);
  out.writeUInt16LE(channels * bytesPerSample, 32);
  out.writeUInt16LE(16, 34);
  out.write("data", 36);
  out.writeUInt32LE(dataLength, 40);
  for (let i = 0; i < buffer.left.length; i++) {
    const l = clamp(buffer.left[i], -1, 1);
    const r = clamp(buffer.right[i], -1, 1);
    out.writeInt16LE(Math.round(l * 32767), 44 + i * 4);
    out.writeInt16LE(Math.round(r * 32767), 44 + i * 4 + 2);
  }
  writeFileSync(path, out);
}

const PIANO: Partial[] = [
  [1, 1],
  [2, 0.42],
  [3, 0.16],
  [4, 0.075],
  [5, 0.03],
];
const WARM_STRINGS: Partial[] = [
  [1, 1],
  [2, 0.48],
  [3, 0.24],
  [4, 0.12],
  [5, 0.075],
  [6, 0.04],
];
const SOFT_PAD: Partial[] = [
  [1, 1],
  [2, 0.28],
  [3, 0.1],
  [4, 0.045],
];
const PLUCK: Partial[] = [
  [1, 1],
  [2, 0.22],
  [3, 0.08],
];
const BELL: Partial[] = [
  [1, 1],
  [2.01, 0.32],
  [3.92, 0.16],
  [5.43, 0.08],
];
const GLASS: Partial[] = [
  [1, 1],
  [2.76, 0.24],
  [5.19, 0.08],
];
const MIDI_A4 = 69;
const midi = (note: number) => 440 * 2 ** ((note - MIDI_A4) / 12);

// ---------------------------------------------------------------------------
// 1. Fog over the Moors — eerie drone, distant bells, cold wind.
// ---------------------------------------------------------------------------
function fogOverTheMoors(): Buffer {
  const bpm = 54;
  const bar = (60 / bpm) * 4; // 4.444…s
  const bars = 9;
  const buffer = makeBuffer(bar * bars); // 40.0s
  // Low drone bed.
  addVoice(buffer, { start: 0, dur: buffer.duration, freq: midi(38), amp: 0.2, attack: 5, release: 5, partials: SOFT_PAD, detune: 0.002 });
  addVoice(buffer, { start: 0, dur: buffer.duration, freq: midi(45), amp: 0.075, attack: 5, release: 5, partials: SOFT_PAD, detune: 0.003 });
  addVoice(buffer, { start: 0, dur: buffer.duration, freq: midi(50), amp: 0.045, attack: 6, release: 5, partials: [[1, 1], [2, 0.2]], pan: -0.25, detune: 0.002 });
  // Slow minor motif drifting in and out.
  const motif: Array<[bar: number, beat: number, note: number, dur: number, amp: number]> = [
    [1, 1.5, 62, 4.5, 0.06],
    [1, 2.4, 65, 5.0, 0.055],
    [3, 0.5, 64, 5.0, 0.06],
    [4, 2.0, 62, 4.5, 0.05],
    [5, 1.1, 69, 4.0, 0.038],
    [6, 0.4, 65, 5.5, 0.055],
    [7, 1.8, 64, 5.0, 0.052],
    [8, 0.8, 62, 5.5, 0.05],
  ];
  for (const [b, beat, note, dur, amp] of motif) {
    addVoice(buffer, {
      start: b * bar + beat * (bar / 4),
      dur,
      freq: midi(note),
      amp,
      attack: 0.3,
      release: 2.4,
      decay: 0.16,
      partials: [[1, 1], [2, 0.18], [3, 0.05]],
      vibratoRate: 4.1,
      vibratoDepth: 0.35,
      pan: -0.2,
    });
  }
  // Distant inharmonic bells.
  const bells: Array<[bar: number, beat: number, note: number, pan: number]> = [
    [0.6, 2.1, 74, 0.45],
    [2.4, 0.6, 77, -0.5],
    [4.2, 2.8, 76, 0.35],
    [6.1, 1.3, 81, -0.4],
    [7.8, 2.2, 77, 0.3],
  ];
  for (const [b, beat, note, pan] of bells) {
    addVoice(buffer, {
      start: b * bar + beat * (bar / 4),
      dur: 5.5,
      freq: midi(note),
      amp: 0.05,
      pan,
      attack: 0.012,
      release: 2.5,
      decay: 1.05,
      partials: BELL,
    });
  }
  // Sub swells.
  addVoice(buffer, { start: bar * 3.8, dur: 3.2, freq: midi(33), amp: 0.11, attack: 1.8, release: 2.0, partials: [[1, 1], [2, 0.15]] });
  addVoice(buffer, { start: bar * 7.1, dur: 3.8, freq: midi(33), amp: 0.1, attack: 2.0, release: 2.2, partials: [[1, 1], [2, 0.15]] });
  addNoise(buffer, { amp: 0.075, highCut: 520, lfoRate: 0.07, lfoDepth: 0.75, fade: 3, seed: 11 });
  addNoise(buffer, { amp: 0.018, lowCut: 3800, highCut: 9000, lfoRate: 0.03, lfoDepth: 0.8, fade: 3, pan: -0.3, seed: 12 });
  addDelay(buffer, [[0.21, 0.22, true], [0.37, 0.13, false], [0.59, 0.07, true]]);
  normalize(buffer, 0.48);
  return buffer;
}

// ---------------------------------------------------------------------------
// 2. Lantern in the Rain — felt piano over soft rain.
// ---------------------------------------------------------------------------
function lanternInTheRain(): Buffer {
  const bpm = 66;
  const bar = (60 / bpm) * 4; // 3.636…s
  const bars = 12;
  const buffer = makeBuffer(bar * bars); // 43.636s
  const chords: number[][] = [
    [53, 57, 60, 64], // Fmaj7
    [50, 53, 57, 60], // Dm7
    [46, 50, 53, 57], // Bbmaj7
    [48, 52, 55, 62], // Cadd9
  ];
  const melody: Array<Array<number | null>> = [
    [69, null, 72, 69],
    [65, null, 69, 67],
    [65, null, 70, 69],
    [67, null, 64, 67],
    [72, null, 69, 72],
    [74, null, 72, 69],
    [70, null, 69, 67],
    [67, null, 64, 62],
    [69, null, 72, 76],
    [72, null, 74, 69],
    [70, null, 69, 65],
    [67, null, 64, 67],
  ];
  for (let b = 0; b < bars; b++) {
    const chord = chords[b % chords.length];
    const start = b * bar;
    // Rolling chord, slightly spread.
    chord.forEach((note, i) => {
      addVoice(buffer, {
        start: start + i * 0.055,
        dur: bar + 1.4,
        freq: midi(note),
        amp: 0.078,
        pan: -0.2 + i * 0.12,
        attack: 0.012,
        release: 1.1,
        decay: 1.25,
        partials: PIANO,
      });
    });
    addVoice(buffer, {
      start,
      dur: bar + 0.8,
      freq: midi(chord[0] - 12),
      amp: 0.105,
      attack: 0.02,
      release: 0.9,
      decay: 1.15,
      partials: [[1, 1], [2, 0.24], [3, 0.06]],
    });
    // Gentle second touch mid-bar.
    addVoice(buffer, {
      start: start + bar * 0.5,
      dur: bar * 0.6,
      freq: midi(chord[2]),
      amp: 0.036,
      pan: 0.22,
      attack: 0.015,
      release: 0.7,
      decay: 1.8,
      partials: PIANO,
    });
    // Right-hand melody.
    const notes = melody[b];
    for (let beat = 0; beat < 4; beat++) {
      const note = notes[beat];
      if (note == null) continue;
      addVoice(buffer, {
        start: start + beat * (bar / 4),
        dur: bar * 0.9,
        freq: midi(note),
        amp: 0.073,
        pan: 0.16,
        attack: 0.015,
        release: 1.0,
        decay: 1.15,
        partials: PIANO,
        vibratoRate: 4.8,
        vibratoDepth: 0.12,
      });
    }
  }
  addNoise(buffer, { amp: 0.036, lowCut: 700, highCut: 5200, lfoRate: 0.09, lfoDepth: 0.22, fade: 2.5, seed: 21 });
  addNoise(buffer, { amp: 0.014, lowCut: 5000, highCut: 10000, lfoRate: 0.17, lfoDepth: 0.35, fade: 2.5, pan: 0.25, seed: 22 });
  addDelay(buffer, [[0.19, 0.18, true], [0.31, 0.1, false], [0.47, 0.055, true]]);
  normalize(buffer, 0.88);
  return buffer;
}

// ---------------------------------------------------------------------------
// 3. The Long Road — warm strings, plucked arpeggio, steady pulse.
// ---------------------------------------------------------------------------
function theLongRoad(): Buffer {
  const bpm = 84;
  const bar = (60 / bpm) * 4; // 2.857…s
  const bars = 16;
  const buffer = makeBuffer(bar * bars); // 45.714s
  const chords: Array<{ root: number; notes: number[] }> = [
    { root: 43, notes: [55, 59, 62, 67] }, // G
    { root: 38, notes: [50, 54, 57, 62] }, // D
    { root: 40, notes: [52, 55, 59, 64] }, // Em
    { root: 36, notes: [48, 52, 55, 60] }, // C
  ];
  const melody: Array<[note: number, beat: number, len: number]> = [
    [74, 0, 2], [76, 2, 1], [74, 3, 1],
    [69, 0, 2], [71, 2, 1], [69, 3, 1],
    [71, 0, 2], [74, 2, 1], [76, 3, 1],
    [79, 0, 1.5], [76, 1.5, 0.5], [74, 2, 2],
    [74, 0, 1], [76, 1, 1], [79, 2, 2],
    [78, 0, 2], [74, 2, 1], [71, 3, 1],
    [71, 0, 1], [74, 1, 1], [76, 2, 2],
    [76, 0, 1], [74, 1, 1], [72, 2, 2],
  ];
  for (let b = 0; b < bars; b++) {
    const chord = chords[b % chords.length];
    const start = b * bar;
    // String pad.
    for (let n = 0; n < chord.notes.length; n++) {
      addVoice(buffer, {
        start: start - 0.15,
        dur: bar + 0.35,
        freq: midi(chord.notes[n] - 12),
        amp: 0.045,
        pan: -0.35 + n * 0.23,
        attack: 0.5,
        release: 0.9,
        partials: WARM_STRINGS,
        detune: 0.0032,
        vibratoRate: 4.6,
        vibratoDepth: 0.09,
      });
    }
    // Bass on each beat.
    for (let beat = 0; beat < 4; beat++) {
      addVoice(buffer, {
        start: start + beat * (bar / 4),
        dur: 1.5,
        freq: midi(chord.root - 12 + 12),
        amp: 0.11,
        attack: 0.012,
        release: 0.3,
        decay: 1.9,
        partials: [[1, 1], [2, 0.28], [3, 0.08]],
      });
    }
    // Plucked eighth-note arpeggio, up and down.
    const arp = [0, 1, 2, 3, 2, 1, 2, 3];
    for (let step = 0; step < 8; step++) {
      const note = chord.notes[arp[step]] + 12;
      addVoice(buffer, {
        start: start + step * (bar / 8),
        dur: 1.15,
        freq: midi(note),
        amp: step % 2 === 0 ? 0.052 : 0.04,
        pan: step % 2 === 0 ? -0.22 : 0.22,
        attack: 0.006,
        release: 0.55,
        decay: 3.8,
        partials: PLUCK,
      });
    }
    // Soft hand drum on 1 and 3, a quieter pickup before 3.
    addKick(buffer, start, 0.17, { from: 82, to: 50, decay: 20, dur: 0.45 });
    addKick(buffer, start + bar * 0.5, 0.13, { from: 78, to: 48, decay: 22, dur: 0.4 });
    addKick(buffer, start + bar * 0.75, 0.06, { from: 72, to: 48, decay: 25, dur: 0.3 });
    for (let step = 0; step < 8; step++) {
      addShaker(buffer, start + step * (bar / 8), step % 2 === 0 ? 0.018 : 0.03, 0.35, 300 + b * 16 + step);
    }
  }
  for (let pass = 0; pass < 2; pass++) {
    for (const [note, beat, len] of melody) {
      addVoice(buffer, {
        start: pass * 4 * bar + beat * (bar / 4),
        dur: len * (bar / 4) + 0.9,
        freq: midi(note),
        amp: 0.085,
        pan: 0.08,
        attack: 0.14,
        release: 0.9,
        decay: 0.12,
        partials: [[1, 1], [2, 0.26], [3, 0.1], [4, 0.04]],
        vibratoRate: 5.1,
        vibratoDepth: 0.22,
      });
    }
  }
  addDelay(buffer, [[0.18, 0.13, true], [0.3, 0.075, false], [0.46, 0.04, true]]);
  normalize(buffer, 0.88);
  return buffer;
}

// ---------------------------------------------------------------------------
// 4. Paper Moons — pizzicato, marimba, and twinkling bells.
// ---------------------------------------------------------------------------
function paperMoons(): Buffer {
  const bpm = 104;
  const bar = (60 / bpm) * 4; // 2.3077s
  const bars = 16;
  const buffer = makeBuffer(bar * bars); // 36.923s
  const chords: number[][] = [
    [48, 52, 55, 60], // C
    [45, 48, 52, 57], // Am
    [41, 45, 48, 53], // F
    [43, 47, 50, 55], // G
  ];
  const melodies: number[][] = [
    [72, 76, 79, 76, 84, 79, 76, 74],
    [72, 76, 81, 76, 79, 76, 72, 69],
    [72, 77, 81, 77, 84, 81, 77, 72],
    [74, 79, 83, 79, 81, 79, 74, 71],
  ];
  for (let b = 0; b < bars; b++) {
    const chord = chords[b % chords.length];
    const start = b * bar;
    // Bouncy bass on beats 1 and 3.
    addVoice(buffer, { start, dur: 0.9, freq: midi(chord[0] - 12), amp: 0.16, attack: 0.006, release: 0.25, decay: 4.2, partials: PLUCK });
    addVoice(buffer, { start: start + bar * 0.5, dur: 0.8, freq: midi(chord[2] - 12), amp: 0.12, attack: 0.006, release: 0.22, decay: 4.6, partials: PLUCK });
    addVoice(buffer, { start: start + bar * 0.75, dur: 0.6, freq: midi(chord[1] - 12), amp: 0.065, attack: 0.006, release: 0.2, decay: 5, partials: PLUCK });
    // Off-beat pizzicato chords.
    for (const beat of [1, 3]) {
      for (let n = 0; n < 3; n++) {
        addVoice(buffer, {
          start: start + beat * (bar / 4) + n * 0.012,
          dur: 0.5,
          freq: midi(chord[n + 1] + 12),
          amp: 0.04,
          pan: -0.25 + n * 0.25,
          attack: 0.004,
          release: 0.16,
          decay: 8,
          partials: PLUCK,
        });
      }
    }
    // Marimba melody in eighths.
    const melody = melodies[b % melodies.length];
    for (let step = 0; step < 8; step++) {
      const note = melody[step];
      const accent = step === 0 || step === 4;
      addVoice(buffer, {
        start: start + step * (bar / 8),
        dur: 0.55,
        freq: midi(note),
        amp: accent ? 0.105 : 0.086,
        pan: step % 2 === 0 ? 0.16 : -0.12,
        attack: 0.004,
        release: 0.22,
        decay: 7.5,
        partials: [[1, 1], [3.98, 0.2], [9.2, 0.04]],
      });
      if (step === 2 || step === 6) {
        addVoice(buffer, {
          start: start + step * (bar / 8),
          dur: 0.45,
          freq: midi(note + 12),
          amp: 0.03,
          pan: -0.32,
          attack: 0.004,
          release: 0.2,
          decay: 6.5,
          partials: GLASS,
        });
      }
    }
    // Celesta sparkle at the top of each bar.
    addVoice(buffer, {
      start,
      dur: 1.6,
      freq: midi(chord[3] + 24),
      amp: 0.034,
      pan: b % 2 === 0 ? 0.38 : -0.38,
      attack: 0.004,
      release: 0.8,
      decay: 2.8,
      partials: BELL,
    });
    // Light shaker on the off-beats.
    for (let step = 0; step < 8; step++) {
      if (step % 2 === 1) addShaker(buffer, start + step * (bar / 8), 0.038, -0.3, 500 + b * 8 + step);
    }
    // Glue pad, very quiet.
    for (let n = 0; n < chord.length; n++) {
      addVoice(buffer, {
        start: start - 0.05,
        dur: bar + 0.25,
        freq: midi(chord[n]),
        amp: 0.024,
        pan: -0.25 + n * 0.16,
        attack: 0.25,
        release: 0.45,
        partials: SOFT_PAD,
        detune: 0.0018,
      });
    }
  }
  addDelay(buffer, [[0.13, 0.1, true], [0.23, 0.055, false], [0.37, 0.03, true]]);
  normalize(buffer, 0.82);
  return buffer;
}

// ---------------------------------------------------------------------------
// 5. Embers and Ash — ostinato pulse, taiko hits, dark swells.
// ---------------------------------------------------------------------------
function embersAndAsh(): Buffer {
  const bpm = 96;
  const bar = (60 / bpm) * 4; // 2.5s
  const bars = 16;
  const buffer = makeBuffer(bar * bars); // 40s
  const pulseNotes = [36, 36, 39, 36, 43, 36, 34, 36, 36, 36, 39, 36, 46, 43, 39, 36];
  const pulsePartials: Partial[] = [[1, 1], [2, 0.42], [3, 0.22], [4, 0.1], [5, 0.05]];
  for (let b = 0; b < bars; b++) {
    const start = b * bar;
    // Low ostinato in eighths.
    for (let step = 0; step < 8; step++) {
      const note = pulseNotes[(b % 2) * 8 + step];
      addVoice(buffer, {
        start: start + step * (bar / 8),
        dur: 0.42,
        freq: midi(note),
        amp: step === 0 ? 0.19 : 0.155,
        attack: 0.008,
        release: 0.1,
        decay: 3.2,
        partials: pulsePartials,
      });
    }
    // Taiko pattern.
    addKick(buffer, start, 0.34, { from: 88, to: 38, decay: 13, dur: 0.8 });
    addKick(buffer, start + bar * 0.375, 0.16, { from: 78, to: 40, decay: 19, dur: 0.5 });
    addKick(buffer, start + bar * 0.5, 0.26, { from: 84, to: 38, decay: 15, dur: 0.7 });
    addKick(buffer, start + bar * 0.875, 0.13, { from: 76, to: 40, decay: 22, dur: 0.4 });
    // Offbeat noise hits like muted metal.
    addShaker(buffer, start + bar * 0.25, 0.075, -0.25, 700 + b * 11);
    addShaker(buffer, start + bar * 0.625, 0.06, 0.25, 730 + b * 11);
    addShaker(buffer, start + bar * 0.75, 0.085, -0.1, 760 + b * 11);
  }
  // Tremolo minor-second string cluster swelling through the loop.
  const stringNotes = [72, 75, 78, 79];
  for (let b = 0; b < bars; b += 2) {
    const start = b * bar;
    for (let n = 0; n < stringNotes.length; n++) {
      addVoice(buffer, {
        start: start - 0.25,
        dur: bar * 2 + 0.7,
        freq: midi(stringNotes[n]),
        amp: 0.036,
        pan: -0.4 + n * 0.27,
        attack: bar * 0.9,
        release: bar * 0.45,
        partials: WARM_STRINGS,
        detune: 0.004,
        vibratoRate: 6.2,
        vibratoDepth: 0.26,
      });
    }
  }
  // Low horn motif.
  const horn: Array<[bar: number, note: number, len: number]> = [
    [3, 51, 2],
    [3.9, 50, 1.8],
    [5.8, 48, 2.2],
    [7, 51, 1.8],
    [11, 51, 2],
    [11.9, 50, 1.8],
    [13.8, 48, 2.2],
    [15, 46, 1.8],
  ];
  for (const [b, note, len] of horn) {
    addVoice(buffer, {
      start: b * bar,
      dur: len * bar * 0.5,
      freq: midi(note),
      amp: 0.095,
      pan: -0.12,
      attack: 0.25,
      release: 0.5,
      partials: [[1, 1], [2, 0.4], [3, 0.22], [4, 0.1], [5, 0.06]],
      vibratoRate: 4.3,
      vibratoDepth: 0.14,
      detune: 0.0018,
    });
  }
  // Swells into every fourth bar.
  for (let b = 0; b < bars; b += 4) {
    const start = b * bar;
    addNoise(buffer, {
      amp: 0.085,
      lowCut: 180,
      highCut: 3200,
      fade: 0,
      riseStart: start - 0.001,
      riseEnd: start + bar * 0.98,
      seed: 900 + b,
    });
  }
  addNoise(buffer, { amp: 0.022, lowCut: 2400, highCut: 7000, lfoRate: 0.1, lfoDepth: 0.7, fade: 2, seed: 55 });
  addDelay(buffer, [[0.2, 0.14, true], [0.34, 0.08, false]]);
  normalize(buffer, 0.78);
  return buffer;
}

// ---------------------------------------------------------------------------
// 6. Still Water — slow pads, glassy harmonics, quiet water.
// ---------------------------------------------------------------------------
function stillWater(): Buffer {
  const bpm = 50;
  const bar = (60 / bpm) * 4; // 4.8s
  const bars = 8;
  const buffer = makeBuffer(bar * bars); // 38.4s
  const chords: Array<{ root: number; notes: number[] }> = [
    { root: 38, notes: [50, 57, 62, 66, 64] }, // Dmaj9-ish
    { root: 35, notes: [47, 54, 59, 62, 61] }, // Bm9
    { root: 43, notes: [55, 59, 62, 66] }, // Gmaj7
    { root: 45, notes: [57, 59, 64, 71] }, // Aadd9
  ];
  const glass: Array<[bar: number, beat: number, note: number, pan: number, amp: number]> = [
    [0, 1.5, 78, 0.4, 0.04],
    [1, 2.3, 81, -0.35, 0.034],
    [2, 0.7, 76, 0.3, 0.036],
    [3, 1.2, 83, -0.3, 0.032],
    [4, 2.4, 78, 0.42, 0.038],
    [5, 0.8, 81, -0.38, 0.034],
    [6, 1.7, 86, 0.28, 0.028],
    [7, 2.6, 76, -0.25, 0.034],
  ];
  for (let b = 0; b < bars; b++) {
    const chord = chords[b % chords.length];
    const start = b * bar;
    for (let n = 0; n < chord.notes.length; n++) {
      addVoice(buffer, {
        start: start - 0.4,
        dur: bar + 1.2,
        freq: midi(chord.notes[n]),
        amp: 0.06,
        pan: -0.38 + n * 0.19,
        attack: 1.3,
        release: 2.0,
        partials: SOFT_PAD,
        detune: 0.0024,
        vibratoRate: 3.7,
        vibratoDepth: 0.07,
      });
    }
    addVoice(buffer, {
      start,
      dur: bar + 0.8,
      freq: midi(chord.root),
      amp: 0.095,
      attack: 0.9,
      release: 1.8,
      partials: [[1, 1], [2, 0.2], [3, 0.05]],
    });
    addVoice(buffer, {
      start: start + bar * 0.5,
      dur: bar * 0.45,
      freq: midi(chord.notes[1] - 12),
      amp: 0.045,
      pan: 0.1,
      attack: 0.5,
      release: 1.2,
      partials: [[1, 1], [2, 0.2]],
    });
    // Soft high shimmer pad.
    addVoice(buffer, {
      start: start - 0.2,
      dur: bar + 0.7,
      freq: midi(chord.notes[chord.notes.length - 1] + 12),
      amp: 0.018,
      pan: b % 2 === 0 ? 0.32 : -0.32,
      attack: 1.6,
      release: 1.8,
      partials: [[1, 1], [2, 0.1]],
      vibratoRate: 5.2,
      vibratoDepth: 0.18,
    });
  }
  for (const [b, beat, note, pan, amp] of glass) {
    addVoice(buffer, {
      start: b * bar + beat * (bar / 4),
      dur: 4.5,
      freq: midi(note),
      amp,
      pan,
      attack: 0.008,
      release: 2.2,
      decay: 1.15,
      partials: GLASS,
    });
  }
  addNoise(buffer, { amp: 0.038, lowCut: 300, highCut: 1800, lfoRate: 0.11, lfoDepth: 0.8, fade: 2.5, seed: 61 });
  addNoise(buffer, { amp: 0.018, lowCut: 3500, highCut: 8000, lfoRate: 0.07, lfoDepth: 0.9, fade: 2.5, pan: 0.3, seed: 62 });
  addDelay(buffer, [[0.33, 0.2, true], [0.51, 0.12, false], [0.79, 0.065, true]]);
  normalize(buffer, 0.58);
  return buffer;
}

const tracks: Array<{ id: string; render: () => Buffer }> = [
  { id: "fog_over_the_moors", render: fogOverTheMoors },
  { id: "lantern_in_the_rain", render: lanternInTheRain },
  { id: "the_long_road", render: theLongRoad },
  { id: "paper_moons", render: paperMoons },
  { id: "embers_and_ash", render: embersAndAsh },
  { id: "still_water", render: stillWater },
];

const root = resolve(import.meta.dir, "..");
const outDir = join(root, "assets", "audio");
mkdirSync(outDir, { recursive: true });
const tmp = tmpdir();

for (const track of tracks) {
  const started = performance.now();
  const buffer = track.render();
  const wavPath = join(tmp, `mestiora-${track.id}.wav`);
  const mp3Path = join(outDir, `${track.id}.mp3`);
  writeWav(buffer, wavPath);
  const encoded = spawnSync(
    "ffmpeg",
    [
      "-y",
      "-hide_banner",
      "-loglevel",
      "error",
      "-i",
      wavPath,
      "-codec:a",
      "libmp3lame",
      "-b:a",
      "96k",
      "-ar",
      String(SAMPLE_RATE),
      "-ac",
      "2",
      mp3Path,
    ],
    { stdio: "inherit" },
  );
  rmSync(wavPath, { force: true });
  if (encoded.status !== 0) {
    throw new Error(`ffmpeg failed for ${track.id}`);
  }
  console.log(
    `${track.id}.mp3  ${buffer.duration.toFixed(2)}s  (${Math.round(performance.now() - started)} ms)`,
  );
}
