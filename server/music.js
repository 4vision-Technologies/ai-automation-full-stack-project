import fs from 'node:fs/promises';

const SR = 44100;

const midi = (n) => 440 * 2 ** ((n - 69) / 12);

const CHORDS = {
  cinematic: [
    [45, 57, 60, 64],
    [41, 53, 57, 60],
    [48, 55, 60, 64],
    [43, 50, 55, 59],
  ],
  lofi: [
    [48, 52, 55, 59],
    [45, 48, 52, 55],
    [41, 45, 48, 52],
    [43, 47, 50, 55],
  ],
  uplift: [
    [48, 55, 60, 64],
    [43, 50, 55, 59],
    [45, 52, 57, 60],
    [41, 48, 53, 57],
  ],
  ambient: [
    [38, 50, 57, 62],
    [43, 55, 59, 62],
    [36, 48, 55, 60],
    [41, 53, 57, 60],
  ],
};

const MOOD_CONFIG = {
  cinematic: { chordBeats: 4, bpm: 72, padGain: 0.2, pluckGain: 0.16, kickGain: 0.32, hatGain: 0.0, arpGain: 0.0, noise: 0.006 },
  lofi: { chordBeats: 4, bpm: 82, padGain: 0.16, pluckGain: 0.2, kickGain: 0.3, hatGain: 0.05, arpGain: 0, noise: 0.014 },
  uplift: { chordBeats: 4, bpm: 108, padGain: 0.12, pluckGain: 0.1, kickGain: 0.36, hatGain: 0.07, arpGain: 0.15, noise: 0.008 },
  ambient: { chordBeats: 6, bpm: 60, padGain: 0.22, pluckGain: 0.1, kickGain: 0, hatGain: 0, arpGain: 0, noise: 0.005 },
};

function addPad(L, R, startSample, durSamples, freqs, gain) {
  const total = L.length;
  const attack = Math.min(Math.floor(0.9 * SR), Math.floor(durSamples * 0.35));
  const release = Math.min(Math.floor(1.2 * SR), Math.floor(durSamples * 0.4));
  const phases = freqs.map((_, i) => i * 1.7);
  const detunes = freqs.map((_, i) => (i % 2 === 0 ? 1.0025 : 0.9977));
  for (let n = 0; n < durSamples; n += 1) {
    const idx = startSample + n;
    if (idx >= total) break;
    let env = 1;
    if (n < attack) env = n / attack;
    else if (n > durSamples - release) env = Math.max(0, (durSamples - n) / release);
    env = env * env * (3 - 2 * env);
    const t = n / SR;
    let left = 0;
    let right = 0;
    for (let v = 0; v < freqs.length; v += 1) {
      const f = freqs[v] * detunes[v];
      const p = phases[v] + 2 * Math.PI * f * t;
      const tone = Math.sin(p) + 0.28 * Math.sin(2 * p) + 0.1 * Math.sin(3 * p);
      const pan = v % 2 === 0 ? 0.38 : 0.62;
      left += tone * (1 - pan);
      right += tone * pan;
    }
    const slowLfo = 0.86 + 0.14 * Math.sin(2 * Math.PI * 0.11 * t + startSample / SR);
    L[idx] += (left / freqs.length) * env * gain * slowLfo;
    R[idx] += (right / freqs.length) * env * gain * slowLfo;
  }
}

function addPluck(L, R, startSample, durSamples, freq, gain, pan = 0.5, decay = 0.35) {
  const total = L.length;
  const attack = Math.floor(0.008 * SR);
  const decaySamples = Math.max(1, decay * SR);
  let phase = 0;
  let phase2 = 0;
  for (let n = 0; n < durSamples; n += 1) {
    const idx = startSample + n;
    if (idx >= total) break;
    const env = (n < attack ? n / attack : 1) * Math.exp(-n / decaySamples);
    const step = (2 * Math.PI * freq * (1 + 0.0008 * Math.sin(n / 900))) / SR;
    phase += step;
    phase2 += step * 2;
    const tone = Math.sin(phase) + 0.32 * Math.sin(phase2) + 0.08 * Math.sin(phase * 3);
    const val = tone * env * gain;
    L[idx] += val * (1 - pan) * 1.2;
    R[idx] += val * pan * 1.2;
  }
}

function addKick(L, R, startSample, gain) {
  const total = L.length;
  const dur = Math.floor(0.28 * SR);
  let phase = 0;
  for (let n = 0; n < dur; n += 1) {
    const idx = startSample + n;
    if (idx >= total) break;
    const t = n / SR;
    const freq = 48 + 85 * Math.exp(-t / 0.028);
    phase += (2 * Math.PI * freq) / SR;
    const env = Math.exp(-t / 0.075) * Math.min(1, n / 60);
    const val = Math.sin(phase) * env * gain;
    L[idx] += val;
    R[idx] += val;
  }
}

function addHat(L, R, startSample, gain, rng) {
  const total = L.length;
  const dur = Math.floor(0.055 * SR);
  let prev = 0;
  for (let n = 0; n < dur; n += 1) {
    const idx = startSample + n;
    if (idx >= total) break;
    const env = Math.exp(-n / (0.012 * SR));
    const white = rng() * 2 - 1;
    const high = white - prev * 0.82;
    prev = white;
    const val = high * env * gain;
    L[idx] += val * 0.9;
    R[idx] += val * 1.1;
  }
}

function addNoiseBed(L, R, gain, rng) {
  let lpL = 0;
  let lpR = 0;
  for (let i = 0; i < L.length; i += 1) {
    lpL = lpL * 0.985 + (rng() * 2 - 1) * 0.015;
    lpR = lpR * 0.985 + (rng() * 2 - 1) * 0.015;
    const crackle = rng() > 0.9997 ? (rng() - 0.5) * 0.25 : 0;
    L[i] += (lpL + crackle) * gain;
    R[i] += (lpR + crackle) * gain;
  }
}

function writeWav(file, L, R) {
  const n = L.length;
  const buffer = Buffer.alloc(44 + n * 4);
  buffer.write('RIFF', 0);
  buffer.writeUInt32LE(36 + n * 4, 4);
  buffer.write('WAVE', 8);
  buffer.write('fmt ', 12);
  buffer.writeUInt32LE(16, 16);
  buffer.writeUInt16LE(1, 20);
  buffer.writeUInt16LE(2, 22);
  buffer.writeUInt32LE(SR, 24);
  buffer.writeUInt32LE(SR * 4, 28);
  buffer.writeUInt16LE(4, 32);
  buffer.writeUInt16LE(16, 34);
  buffer.write('data', 36);
  buffer.writeUInt32LE(n * 4, 40);
  let offset = 44;
  for (let i = 0; i < n; i += 1) {
    const l = Math.max(-1, Math.min(1, L[i]));
    const r = Math.max(-1, Math.min(1, R[i]));
    buffer.writeInt16LE(Math.round(l * 32767), offset);
    buffer.writeInt16LE(Math.round(r * 32767), offset + 2);
    offset += 4;
  }
  return fs.writeFile(file, buffer);
}

export async function synthesizeMusic({ duration, mood = 'cinematic', outputPath, seed = 7 }) {
  if (!outputPath || !duration || duration <= 0) return null;
  if (!MOOD_CONFIG[mood]) mood = 'cinematic';
  const cfg = MOOD_CONFIG[mood];
  const chords = CHORDS[mood];
  const total = Math.ceil(duration * SR) + Math.floor(0.4 * SR);
  const L = new Float32Array(total);
  const R = new Float32Array(total);

  let seedState = (seed * 2654435761) >>> 0;
  const rng = () => {
    seedState = (seedState * 1664525 + 1013904223) >>> 0;
    return seedState / 4294967296;
  };

  const beatSec = 60 / cfg.bpm;
  const chordSec = cfg.chordBeats * beatSec;
  const chordDur = chordSec + 1.6;

  let block = 0;
  for (let startSec = 0; startSec < duration + chordSec; startSec += chordSec) {
    const notes = chords[block % chords.length];
    const freqs = notes.map((n) => midi(n));
    freqs.push(midi(notes[0] - 12));
    addPad(L, R, Math.floor(startSec * SR), Math.floor(chordDur * SR), freqs, cfg.padGain);
    if (block > 0 || startSec === 0) {
      addPluck(
        L,
        R,
        Math.floor(startSec * SR),
        Math.floor(2.2 * SR),
        midi(notes[notes.length - 1] + 12),
        cfg.pluckGain * 1.4,
        0.42,
        0.55
      );
      addPluck(
        L,
        R,
        Math.floor((startSec + beatSec * 1.5) * SR),
        Math.floor(1.6 * SR),
        midi(notes[1] + 12),
        cfg.pluckGain,
        0.62,
        0.4
      );
    }
    block += 1;
  }

  const beatCount = Math.ceil(duration / beatSec);
  for (let b = 0; b < beatCount; b += 1) {
    const t = b * beatSec;
    const sample = Math.floor(t * SR);
    if (cfg.kickGain > 0 && (b % 2 === 0 || mood === 'uplift')) addKick(L, R, sample, cfg.kickGain);
    if (cfg.hatGain > 0) addHat(L, R, Math.floor((t + beatSec / 2) * SR), cfg.hatGain, rng);
    if (cfg.arpGain > 0) {
      const chord = chords[Math.floor(t / chordSec) % chords.length];
      const note = chord[b % chord.length] + 12;
      addPluck(L, R, sample, Math.floor(0.42 * SR), midi(note), cfg.arpGain, b % 2 ? 0.34 : 0.66, 0.09);
    }
  }

  if (cfg.noise > 0) addNoiseBed(L, R, cfg.noise, rng);

  let peak = 0;
  for (let i = 0; i < total; i += 1) {
    peak = Math.max(peak, Math.abs(L[i]), Math.abs(R[i]));
  }
  const norm = peak > 0 ? 0.86 / peak : 1;
  const fadeIn = Math.floor(0.7 * SR);
  const fadeOut = Math.floor(1.4 * SR);
  for (let i = 0; i < total; i += 1) {
    let g = norm;
    if (i < fadeIn) g *= i / fadeIn;
    if (i > total - fadeOut) g *= Math.max(0, (total - i) / fadeOut);
    L[i] = Math.tanh(L[i] * g * 1.12) / 1.12;
    R[i] = Math.tanh(R[i] * g * 1.12) / 1.12;
  }
  await writeWav(outputPath, L, R);
  return outputPath;
}
