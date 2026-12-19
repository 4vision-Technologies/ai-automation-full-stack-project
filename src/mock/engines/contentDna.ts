import type { Dna, Reference } from '../../types';
import { deepClone, pickTheme } from '../engine';
import { THEMES } from '../presets';
import type { EngineMeta } from './types';

/**
 * 01 — Content DNA Engine
 * Understands viral content patterns, storytelling, audience and creative strategies.
 */

const meta: EngineMeta = {
  id: 'content-dna',
  order: 1,
  name: 'Content DNA Engine',
  shortName: 'Content DNA',
  step: 'dna',
  stepLabel: 'Content DNA',
  tagline: 'Understands viral content patterns, storytelling, audience and creative strategies.',
  description:
    'Breaks a reference channel or video down into a structured creative genome: niche, audience, hooks, story structure, editing language and the factors that make it spread.',
  inputs: ['Reference URL', 'Platform signal'],
  outputs: ['Content DNA report', 'Audience map', 'Hook, structure & format blueprint'],
  capabilities: ['Channel analysis', 'Storytelling patterns', 'Audience profiling', 'Viral factor scoring'],
  latencyMs: 900,
};

export function generateDNA(reference: Partial<Reference> & { forcedTheme?: string | null } = {}): Dna {
  const key = pickTheme(reference);
  const theme = deepClone(THEMES[key]);
  return {
    theme: key,
    niche: theme.niche,
    subNiche: theme.subNiche,
    summary: theme.summary,
    audience: theme.audience,
    score: theme.score,
    metrics: theme.metrics,
    toneWords: theme.toneWords,
    palette: theme.palette,
    pillars: theme.pillars,
    hooks: theme.hooks,
    structure: theme.structure,
    editing: theme.editing,
    viralFactors: theme.viralFactors,
    opportunities: theme.opportunities,
    recommendedBgKeys: theme.bgKeys,
    engine: 'mock',
  };
}

export const contentDnaEngine = {
  meta,
  run: generateDNA,
};
