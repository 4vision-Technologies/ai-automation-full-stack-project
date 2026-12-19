import type { Dna, Idea } from '../../types';
import { deepClone, uid } from '../engine';
import { THEMES } from '../presets';
import type { EngineMeta } from './types';

/**
 * 02 — Trend Discovery Engine
 * Identifies trending topics and content opportunities.
 */

const meta: EngineMeta = {
  id: 'trend-discovery',
  order: 2,
  name: 'Trend Discovery Engine',
  shortName: 'Trend Discovery',
  step: 'ideas',
  stepLabel: 'Trend Discovery',
  tagline: 'Identifies trending topics and content opportunities.',
  description:
    'Reads the DNA report together with niche signals to surface original, high-potential content ideas — each with a hook, tension, insight, proof, shift and call to action.',
  inputs: ['Content DNA', 'Niche trend signals'],
  outputs: ['Original content ideas', 'Hooks & narrative outlines', 'Opportunity scores'],
  capabilities: ['Trend scanning', 'Idea angles', 'Hook generation', 'Custom topic ideation'],
  latencyMs: 600,
};

export function generateIdeas(dna: Partial<Dna> = {}): Idea[] {
  const theme = THEMES[dna.theme || 'creative'] || THEMES.creative;
  return deepClone(theme.ideas).map((idea) => ({ ...idea, source: 'ai' }));
}

export function customIdea(topic: string, dna: Partial<Dna> = {}): Idea {
  const clean = topic.trim().replace(/\s+/g, ' ');
  const subject = clean.replace(/[.!?]+$/, '');
  const lower = subject.charAt(0).toLowerCase() + subject.slice(1);
  const theme = THEMES[dna.theme || 'creative'] || THEMES.creative;
  const bg: string[] = theme.bgKeys;
  return {
    id: `custom-${uid()}`,
    title: `The quiet truth about ${lower}`,
    angle: `An original take on ${lower}, shaped for an audience that already cares about ${dna.niche || theme.niche}.`,
    hook: `Everyone has an opinion about ${lower}. Almost nobody explains what is actually happening underneath it.`,
    tension: `You have heard the usual advice about ${lower}, followed it carefully, and still felt like something important was missing.`,
    insight: `The missing piece is not more effort. It is seeing ${lower} through the right frame — the one your audience already half-suspects.`,
    proof: `When you look closely at how ${lower} really works, the small details explain the result everyone else treats like luck.`,
    shift: `So today, test one small change: notice the moment before ${lower} becomes automatic, and make one deliberate choice instead.`,
    cta: `Save this for later, share it with someone thinking about ${lower}, and follow for more original ideas in this space.`,
    onScreen: [subject, 'The usual advice', 'The missing frame', 'Look closer', 'One deliberate choice', 'Save this'],
    bgs: [bg[0], bg[1 % bg.length], bg[2 % bg.length], bg[3 % bg.length], bg[1 % bg.length], bg[0]],
    format: 'Original concept · custom topic',
    duration: '38s',
    potential: 91,
    whyNow: 'Custom angle built from the reference DNA and your audience’s interests.',
    tags: ['Custom angle', theme.niche.split(' ')[0], 'Original'],
    source: 'custom',
  };
}

export const trendDiscoveryEngine = {
  meta,
  run: generateIdeas,
  custom: customIdea,
};
