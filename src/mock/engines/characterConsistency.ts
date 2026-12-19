import type { Character } from '../../types';
import { hashString } from '../engine';
import type { EngineMeta } from './types';

/**
 * 03 — Character Consistency Engine
 * Maintains the same character appearance across generated scenes.
 */

const meta: EngineMeta = {
  id: 'character-consistency',
  order: 3,
  name: 'Character Consistency Engine',
  shortName: 'Character Consistency',
  step: 'character',
  stepLabel: 'AI Character',
  tagline: 'Maintains the same character appearance across generated scenes.',
  description:
    'Locks face, wardrobe, palette, expression and framing into a stable identity seed, then hands that reference to every downstream scene and frame so the character never drifts.',
  inputs: ['Preset or uploaded portrait', 'Profile, wardrobe & palette'],
  outputs: ['Character identity lock', 'Reference prompt & seed', 'Consistency rules for scenes'],
  capabilities: ['Identity locking', 'Reference anchoring', 'Wardrobe & palette lock', 'Cross-scene consistency'],
  latencyMs: 420,
};

export interface CharacterLock {
  seed: number;
  fingerprint: string;
  token: string;
  attributes: { label: string; value: string }[];
  rules: string[];
}

function slugify(value: string) {
  return (
    value
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, '-')
      .replace(/^-+|-+$/g, '') || 'character'
  );
}

export function lockCharacter(character: Partial<Character>): CharacterLock {
  const name = String(character.name || '').trim() || 'Unnamed character';
  const traits = (character.traits || []).filter(Boolean);
  const accent = /^#[0-9a-f]{6}$/i.test(character.accent || '')
    ? String(character.accent).toUpperCase()
    : '#D8FF5F';
  const framing = character.framing || 'Medium close-up';
  const expression = character.expression || 'Grounded';
  const wardrobe = character.wardrobe || 'Locked to reference';
  const anchor = character.presetId
    ? `Preset · ${character.presetId}`
    : character.imageUrl
      ? 'Uploaded portrait'
      : 'None';

  const identity = [
    name,
    character.role || '',
    character.style || '',
    wardrobe,
    expression,
    character.pose || '',
    framing,
    accent,
    traits.join(','),
    anchor,
  ].join('|');
  const seed = hashString(identity) % 1_000_000;
  const fingerprint = seed.toString(16).toUpperCase().padStart(5, '0');

  return {
    seed,
    fingerprint,
    token: `${slugify(name)}-${fingerprint}`,
    attributes: [
      { label: 'Role', value: character.role || 'On-camera AI host' },
      { label: 'Framing', value: framing },
      { label: 'Expression', value: expression },
      { label: 'Wardrobe', value: wardrobe },
      { label: 'Palette', value: accent },
      { label: 'Anchor', value: anchor },
    ],
    rules: [
      'Same facial identity in every scene',
      `Wardrobe and palette stay locked to ${accent}`,
      `Framing defaults to ${framing.toLowerCase()}`,
      'Reference anchor is composited into every generated frame',
    ],
  };
}

export const characterConsistencyEngine = {
  meta,
  lock: lockCharacter,
};
