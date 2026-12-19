import crypto from 'node:crypto';

export const uid = (prefix = '') =>
  `${prefix}${crypto.randomBytes(5).toString('hex')}`;

export const clamp = (value, min, max) => Math.min(max, Math.max(min, value));

export const safeJson = (value, fallback = null) => {
  try {
    return JSON.parse(value);
  } catch {
    return fallback;
  }
};

export function hashString(input = '') {
  let hash = 2166136261;
  for (let i = 0; i < input.length; i += 1) {
    hash ^= input.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  return Math.abs(hash);
}

export function deepClone(value) {
  return JSON.parse(JSON.stringify(value));
}

export function formatDuration(seconds = 0) {
  const total = Math.max(0, Math.round(Number(seconds) || 0));
  const m = Math.floor(total / 60);
  const s = total % 60;
  return `${m}:${String(s).padStart(2, '0')}`;
}
