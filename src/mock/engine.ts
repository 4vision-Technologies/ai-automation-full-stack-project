import type { Reference } from '../types';
import { PLATFORMS, SAMPLES, THEMES, THEME_ALIASES } from './presets';

/**
 * Shared deterministic helpers for the mock AI engines (reference parsing,
 * ids, hashing). The seven core engines — Content DNA, Trend Discovery,
 * Character Consistency, AI Director, AI Video Generation, Automated Video
 * Editing and Platform Optimization — each live in their own module under
 * ./engines. Swap them for real LLM / image / video APIs later.
 */

export const uid = (prefix = '') =>
  `${prefix}${Math.random().toString(36).slice(2, 8)}${Date.now().toString(36).slice(-4)}`;

export const clamp = (value: number, min: number, max: number) => Math.min(max, Math.max(min, value));

export const deepClone = <T,>(value: T): T => JSON.parse(JSON.stringify(value)) as T;

export function hashString(input = '') {
  let hash = 2166136261;
  for (let i = 0; i < input.length; i += 1) {
    hash ^= input.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  return Math.abs(hash);
}

export function detectPlatform(url = '') {
  const value = url.toLowerCase();
  if (value.includes('youtube.com') || value.includes('youtu.be')) return 'youtube';
  if (value.includes('tiktok.com')) return 'tiktok';
  if (value.includes('instagram.com')) return 'instagram';
  if (value.includes('facebook.com') || value.includes('fb.watch')) return 'facebook';
  return 'other';
}

export interface DescribedReference extends Reference {
  forcedTheme: string | null;
}

export function describeReference(url = '', forcedTheme?: string, context = ''): DescribedReference {
  const normalized = url.trim();
  const platform = detectPlatform(normalized);
  const sample = SAMPLES.find((item) => {
    const strip = (v: string) => v.toLowerCase().replace(/https?:\/\/(www\.)?/, '').replace(/\/+$/, '');
    return strip(item.url) === strip(normalized) || normalized.toLowerCase().includes(item.id);
  });

  let handle = '';
  try {
    const parsed = new URL(normalized.startsWith('http') ? normalized : `https://${normalized}`);
    const parts = parsed.pathname.split('/').filter(Boolean);
    handle = parts[0] || parsed.hostname.replace('www.', '');
  } catch {
    handle = normalized.replace(/^@/, '') || 'your reference';
  }

  const pretty = handle
    .replace(/^@/, '')
    .replace(/[._-]+/g, ' ')
    .replace(/\b\w/g, (c) => c.toUpperCase())
    .trim();

  const creator = sample?.creator || pretty || 'Reference creator';

  return {
    url: normalized,
    platform,
    platformLabel: PLATFORMS[platform]?.label || 'Web',
    creator,
    title: sample?.label || creator,
    context: context.trim() || undefined,
    sampleId: sample?.id || null,
    forcedTheme: forcedTheme || sample?.theme || null,
    meta: sample?.meta || `${PLATFORMS[platform]?.label || 'Social'} public profile`,
    analyzedAt: new Date().toISOString(),
  };
}

export function pickTheme(reference: Partial<Reference> & { forcedTheme?: string | null } = {}) {
  const forced = reference.forcedTheme || undefined;
  if (forced && THEMES[forced]) return forced;

  const text = `${reference.url || ''} ${reference.title || ''} ${reference.creator || ''} ${reference.context || ''}`.toLowerCase();
  const tokens = text.split(/[^a-z]+/).filter(Boolean);
  for (const token of tokens) {
    if (THEME_ALIASES[token]) return THEME_ALIASES[token];
  }
  const fallback = ['stoic', 'finance', 'food', 'creative'];
  return fallback[hashString(text) % fallback.length];
}
