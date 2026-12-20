import {
  BACKGROUNDS,
  PLATFORMS,
  SAMPLES,
  THEMES,
  THEME_ALIASES,
} from './presets.js';
import { clamp, deepClone, hashString, uid } from './utils.js';

const BG_IDS = new Set(BACKGROUNDS.map((bg) => bg.id));

export function detectPlatform(url = '') {
  const value = url.toLowerCase();
  if (value.includes('youtube.com') || value.includes('youtu.be')) return 'youtube';
  if (value.includes('tiktok.com')) return 'tiktok';
  if (value.includes('instagram.com')) return 'instagram';
  if (value.includes('facebook.com') || value.includes('fb.watch')) return 'facebook';
  return 'other';
}

export function describeReference(url = '', forcedTheme, context = '') {
  const normalized = url.trim();
  const platform = detectPlatform(normalized);
  const sample = SAMPLES.find((item) => {
    const strip = (v) => v.toLowerCase().replace(/https?:\/\/(www\.)?/, '').replace(/\/+$/, '');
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
    context: String(context || '').trim() || undefined,
    sampleId: sample?.id || null,
    forcedTheme: forcedTheme || sample?.theme || null,
    meta: sample?.meta || `${PLATFORMS[platform]?.label || 'Social'} public profile`,
  };
}

export function pickTheme(reference = {}) {
  const forced = reference.forcedTheme || reference.theme;
  if (forced && THEMES[forced]) return forced;

  const text = `${reference.url || ''} ${reference.title || ''} ${reference.creator || ''} ${reference.context || ''}`.toLowerCase();
  const tokens = text.split(/[^a-z]+/).filter(Boolean);
  for (const token of tokens) {
    if (THEME_ALIASES[token]) return THEME_ALIASES[token];
  }
  const fallback = ['stoic', 'finance', 'food', 'creative'];
  return fallback[hashString(text) % fallback.length];
}

export function generateDNA(reference = {}) {
  const key = pickTheme(reference);
  const theme = deepClone(THEMES[key]);
  const hasTikTokContext = reference.platform === 'tiktok' && Boolean(reference.context);
  return {
    theme: key,
    niche: hasTikTokContext ? 'TikTok content described by the creator' : theme.niche,
    subNiche: hasTikTokContext
      ? 'Provisional analysis based only on the creator-provided description; the original video was not accessed.'
      : theme.subNiche,
    summary: hasTikTokContext
      ? `This provisional report uses only the creator-provided description: ${reference.context.slice(0, 400)}`
      : theme.summary,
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
    engine: 'demo',
  };
}

export function generateIdeas(dna = {}) {
  const theme = THEMES[dna.theme] || THEMES.creative;
  return deepClone(theme.ideas).map((idea) => ({ ...idea, source: 'ai' }));
}

export function customIdea(topic, dna = {}) {
  const clean = topic.trim().replace(/\s+/g, ' ');
  const subject = clean.replace(/[.!?]+$/, '');
  const lower = subject.charAt(0).toLowerCase() + subject.slice(1);
  const theme = THEMES[dna.theme] || THEMES.creative;
  const bg = theme.bgKeys;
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

const CAMERAS = [
  'Slow cinematic push-in',
  'Handheld drift, eye level',
  'Low-angle orbit',
  'Macro detail sweep',
  'Rack focus onto subject',
  'Slow pull-back reveal',
];

const TRANSITIONS = ['soft cut', 'whip pan', 'flash cut', 'match cut', 'fade', 'zoom punch'];
const MOTIONS = ['in', 'pan-right', 'out', 'in', 'pan-left', 'out'];
const SOUNDS = ['sub drop', 'riser', 'tape stop', 'soft impact', 'sparkle', 'chime'];
const SCENE_LABELS = ['Cold open', 'The tension', 'The reframe', 'The proof', 'The shift', 'The close'];

function estimateDuration(text = '') {
  const words = text.trim().split(/\s+/).filter(Boolean).length;
  return Math.round(clamp(words / 2.45 + 1.55, 3.8, 9.5) * 10) / 10;
}

function rotate(list, offset) {
  const n = list.length;
  const shift = ((offset % n) + n) % n;
  return [...list.slice(shift), ...list.slice(0, shift)];
}

export function generateScript(project = {}, options = {}) {
  const dna = project.dna || generateDNA(project.reference);
  const theme = THEMES[dna.theme] || THEMES.creative;
  const ideas = project.ideas?.length ? project.ideas : generateIdeas(dna);
  const idea =
    ideas.find((item) => item.id === project.selectedIdeaId) || ideas[0];
  const character = project.character || {};
  const name = character.name || 'Your character';
  const baseExpression = character.expression || 'Grounded';
  const basePose = character.pose || 'Direct to camera';
  const offset = (hashString(`${options.instruction || ''}${Date.now()}`) % 6);

  const lineKeys = ['hook', 'tension', 'insight', 'proof', 'shift', 'cta'];
  const onScreenFallback = [
    idea.title?.split(' ').slice(0, 3).join(' ') || 'The big idea',
    'The usual advice',
    'The missing frame',
    'Look closer',
    'One deliberate change',
    'Save this',
  ];
  const visualNotes = [
    `A commanding opening frame built around “${idea.title}” — bold, immediate and impossible to scroll past.`,
    `Tactile details that mirror the tension: ${idea.tags?.[0] || theme.niche.toLowerCase()}, framed tightly with room for the headline.`,
    `A visual reveal that makes the central insight feel physical and unmistakable.`,
    `Layered textures and directional light add weight and credibility to the proof.`,
    `A lighter, forward-moving composition that points toward the new action.`,
    `An open, confident final frame with breathing room for the invitation.`,
  ];
  const expressions = [baseExpression, 'Curious', 'Focused', 'Warm', 'Confident', 'Inviting'];
  const poses = [basePose, 'Thinking', 'Explaining', 'In motion', 'Turning toward viewer', 'Open gesture'];
  const delays = [0, 1, 2, 3, 4, 5].map((n) => n * 0.05);

  const cameras = CAMERAS.map((_, i) => CAMERAS[(i + offset) % CAMERAS.length]);
  const transitions = TRANSITIONS.map((_, i) => (i === 5 ? 'fade' : TRANSITIONS[(i + offset) % (TRANSITIONS.length - 1)]));
  const motions = MOTIONS.map((_, i) => MOTIONS[(i + offset) % MOTIONS.length]);
  const sounds = SOUNDS.map((_, i) => SOUNDS[(i + offset) % SOUNDS.length]);

  const scenes = lineKeys.map((key, i) => {
    const vo = String(idea[key] || '').trim();
    const onScreenText = idea.onScreen?.[i] || onScreenFallback[i];
    const bgKey = BG_IDS.has(idea.bgs?.[i]) ? idea.bgs[i] : theme.bgKeys[i % theme.bgKeys.length];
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
      action: `${name} ${pose.toLowerCase()} with a ${expression.toLowerCase()} expression, ${character.framing ? character.framing.toLowerCase() : 'medium close-up'}.`,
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
    title: idea.title,
    hook: idea.hook,
    cta: idea.cta,
    angle: idea.angle,
    totalDuration: Math.round(scenes.reduce((sum, s) => sum + s.duration, 0)),
    scenes,
    engine: 'demo',
    generatedAt: new Date().toISOString(),
    instruction: options.instruction || '',
  };
}

export function sceneBackgrounds() {
  return BACKGROUNDS;
}
