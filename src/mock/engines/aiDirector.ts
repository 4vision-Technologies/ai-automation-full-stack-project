import type { Character, Dna, Idea, Project, Reference, Scene, Script } from '../../types';
import { clamp, hashString, uid } from '../engine';
import { BACKGROUNDS, THEMES } from '../presets';
import { generateDNA } from './contentDna';
import { generateIdeas } from './trendDiscovery';
import type { EngineMeta } from './types';

/**
 * 04 — AI Director Engine
 * Creates scripts, storyboards, scenes, camera angles, and visual directions.
 */

const meta: EngineMeta = {
  id: 'ai-director',
  order: 4,
  name: 'AI Director Engine',
  shortName: 'AI Director',
  step: 'script',
  stepLabel: 'Script & Storyboard',
  tagline: 'Creates scripts, storyboards, scenes, camera angles and visual directions.',
  description:
    'Turns the locked idea and cast character into a directed storyboard: scene structure, spoken lines, on-screen text, camera moves, transitions, SFX and per-scene visual direction.',
  inputs: ['Selected idea', 'Character profile', 'Content DNA'],
  outputs: ['Script & voiceover', 'Storyboard scenes', 'Camera, motion & SFX cues'],
  capabilities: ['Script writing', 'Scene breakdown', 'Camera direction', 'Visual prompting'],
  latencyMs: 1900,
};

const BG_IDS = new Set(BACKGROUNDS.map((bg) => bg.id));

const CAMERAS = [
  'Slow cinematic push-in',
  'Handheld drift, eye level',
  'Low-angle orbit',
  'Macro detail sweep',
  'Rack focus onto subject',
  'Slow pull-back reveal',
];

const TRANSITIONS = ['soft cut', 'whip pan', 'flash cut', 'match cut', 'fade', 'zoom punch'];
const MOTIONS: Scene['motion'][] = ['in', 'pan-right', 'out', 'in', 'pan-left', 'out'];
const SOUNDS = ['sub drop', 'riser', 'tape stop', 'soft impact', 'sparkle', 'chime'];
const SCENE_LABELS = ['Cold open', 'The tension', 'The reframe', 'The proof', 'The shift', 'The close'];

function estimateDuration(text = '') {
  const words = text.trim().split(/\s+/).filter(Boolean).length;
  return Math.round(clamp(words / 2.45 + 1.55, 3.8, 9.5) * 10) / 10;
}

export function generateScript(
  project: Partial<Project> & { dna?: Dna | null; reference?: Partial<Reference> },
  options: { instruction?: string } = {}
): Script {
  const dna = project.dna || generateDNA(project.reference || {});
  const theme = THEMES[dna.theme] || THEMES.creative;
  const ideas = project.ideas?.length ? project.ideas : generateIdeas(dna);
  const idea: Partial<Idea> = ideas.find((item) => item.id === project.selectedIdeaId) || ideas[0] || {};
  const character: Partial<Character> = project.character || {};
  const name = character.name || 'Your character';
  const baseExpression = character.expression || 'Grounded';
  const basePose = character.pose || 'Direct to camera';
  const offset = hashString(`${options.instruction || ''}${Date.now()}`) % 6;

  const lineKeys: (keyof Idea)[] = ['hook', 'tension', 'insight', 'proof', 'shift', 'cta'];
  const onScreenFallback = [
    idea.title?.split(' ').slice(0, 3).join(' ') || 'The big idea',
    'The usual advice',
    'The missing frame',
    'Look closer',
    'One deliberate change',
    'Save this',
  ];
  const visualNotes = [
    `A commanding opening frame built around “${idea.title}”. Make it bold, immediate and impossible to scroll past.`,
    `Tactile details that mirror the tension: ${idea.tags?.[0] || theme.niche.toLowerCase()}, framed tightly with room for the headline.`,
    `A visual reveal that makes the central insight feel physical and unmistakable.`,
    `Layered textures and directional light add weight and credibility to the proof.`,
    `A lighter, forward-moving composition that points toward the new action.`,
    `An open, confident final frame with breathing room for the invitation.`,
  ];
  const expressions = [baseExpression, 'Curious', 'Focused', 'Warm', 'Confident', 'Inviting'];
  const poses = [basePose, 'Thinking', 'Explaining', 'In motion', 'Turning toward viewer', 'Open gesture'];

  const cameras = CAMERAS.map((_, i) => CAMERAS[(i + offset) % CAMERAS.length]);
  const transitions = TRANSITIONS.map((_, i) => (i === 5 ? 'fade' : TRANSITIONS[(i + offset) % (TRANSITIONS.length - 1)]));
  const motions = MOTIONS.map((_, i) => MOTIONS[(i + offset) % MOTIONS.length]);
  const sounds = SOUNDS.map((_, i) => SOUNDS[(i + offset) % SOUNDS.length]);

  const scenes: Scene[] = lineKeys.map((key, i) => {
    const vo = String(idea[key] || '').trim();
    const onScreenText = idea.onScreen?.[i] || onScreenFallback[i];
    const bgKey = idea.bgs?.[i] && BG_IDS.has(idea.bgs[i]) ? idea.bgs[i] : theme.bgKeys[i % theme.bgKeys.length];
    const expression = expressions[i];
    const pose = poses[i];
    return {
      id: uid('sc_'),
      index: i + 1,
      label: SCENE_LABELS[i],
      title: onScreenText,
      onScreenText,
      vo,
      visual: `${theme.visualPrefix}. ${visualNotes[i]}`,
      action: `${name} ${pose.toLowerCase()} with a ${expression.toLowerCase()} expression, ${
        character.framing ? character.framing.toLowerCase() : 'medium close-up'
      }.`,
      camera: cameras[i],
      bgKey,
      duration: estimateDuration(vo),
      transition: transitions[i],
      expression,
      pose,
      sfx: sounds[i],
      motion: motions[i],
    };
  });

  return {
    id: uid('scr_'),
    title: idea.title || 'Untitled story',
    hook: idea.hook || '',
    cta: idea.cta || '',
    angle: idea.angle || '',
    totalDuration: Math.round(scenes.reduce((sum, s) => sum + s.duration, 0)),
    scenes,
    engine: 'mock',
    generatedAt: new Date().toISOString(),
    instruction: options.instruction || '',
  };
}

export const aiDirectorEngine = {
  meta,
  run: generateScript,
};
