import './env.js';
import express from 'express';
import multer from 'multer';
import sharp from 'sharp';
import fs from 'node:fs/promises';
import path from 'node:path';
import {
  BACKGROUNDS,
  CHARACTER_PRESETS,
  EXPORT_PRESETS,
  PLATFORMS,
  SAMPLES,
  VOICES,
} from './presets.js';
import {
  customIdea,
  describeReference,
  detectPlatform,
  generateDNA,
  generateIdeas,
  generateScript,
} from './demo-engine.js';
import {
  enhanceDNA,
  enhanceIdeas,
  enhanceScript,
  llmStatus,
  suggestCharacter,
} from './llm.js';
import {
  createProject,
  dataDir,
  deleteProject,
  getProject,
  initStore,
  listProjects,
  nextRouteFor,
  projectFile,
  projectStats,
  projectUrl,
  removeArtifacts,
  saveProject,
  summarizeProject,
} from './store.js';
import { aspectDims, generateCover, generateFrame, generateProductionFrames } from './frames.js';
import {
  environmentStatus,
  mergeFlowClips,
  normalizeSettings,
  renderDraft,
  renderExport,
} from './renderer.js';
import { videoProviderConfig } from './ai-media.js';
import { seedIfEmpty } from './seed.js';
import { clamp, deepClone, uid } from './utils.js';

const PORT = Number(process.env.PORT) || 8787;
const app = express();
const jobs = new Map();
const projectLocks = new Map();

let mediaStatus = {
  ffmpeg: false,
  ffprobe: false,
  tts: false,
  aiVideo: false,
  videoProvider: 'kling',
  videoModel: 'kling-4.0-flash',
  elevenLabs: false,
  voiceMap: false,
  lipsync: false,
};
const BG_IDS = new Set(BACKGROUNDS.map((bg) => bg.id));
const ALLOWED_ASPECTS = ['9:16', '16:9', '1:1'];
const ALLOWED_RESOLUTIONS = ['720p', '1080p', '4K'];

const httpError = (status, message) => {
  const error = new Error(message);
  error.status = status;
  error.publicMessage = message;
  return error;
};

function publicJob(job) {
  return {
    id: job.id,
    kind: job.kind,
    projectId: job.projectId,
    status: job.status,
    progress: job.progress,
    message: job.message,
    result: job.status === 'done' ? job.result : null,
    error: job.error,
    createdAt: job.createdAt,
  };
}

function safeJobError(error) {
  const message = String(error?.publicMessage || error?.message || 'The render failed. Please try again.');
  return message
    .replace(/Bearer\s+\S+/gi, 'Bearer [redacted]')
    .replace(/\b(?:sk|rk|pk)-[A-Za-z0-9_-]{20,}\b/g, '[redacted key]')
    .slice(0, 600);
}

function startJob(kind, projectId, runner) {
  if (projectLocks.has(projectId)) {
    throw httpError(409, 'A render is already running for this project. Hold tight until it finishes.');
  }
  const job = {
    id: uid('job_'),
    kind,
    projectId,
    status: 'running',
    progress: 0,
    message: 'Starting render',
    result: null,
    error: null,
    createdAt: new Date().toISOString(),
  };
  jobs.set(job.id, job);
  projectLocks.set(projectId, job.id);

  const report = (progress, message) => {
    job.progress = clamp(Math.round(Number(progress) || 0), 0, 100);
    if (message) job.message = message;
  };

  (async () => {
    try {
      job.result = await runner(report);
      job.progress = 100;
      job.status = 'done';
      job.message = kind === 'export' ? 'Export ready' : 'Draft ready';
    } catch (error) {
      console.error(`[job:${kind}:${job.id}]`, error);
      job.status = 'error';
      job.error = `${kind === 'export' ? 'Export failed' : 'Video draft failed'}: ${safeJobError(error)} (reference ${job.id})`;
      job.message = job.error;
    } finally {
      projectLocks.delete(projectId);
      if (jobs.size > 80) {
        const stale = [...jobs.values()]
          .filter((item) => item.status !== 'running')
          .sort((a, b) => a.createdAt.localeCompare(b.createdAt))
          .slice(0, 30);
        stale.forEach((item) => jobs.delete(item.id));
      }
    }
  })();

  return job;
}

async function mustProject(id) {
  const project = await getProject(id);
  if (!project) throw httpError(404, 'Project not found');
  return project;
}

function validateRenderConfiguration(project, settings) {
  const videoConfig = videoProviderConfig();
  if (!videoConfig.apiKey) {
    throw httpError(503, `Real AI video rendering is unavailable: add ${videoConfig.envKey} to the server environment. Still-image video fallback is disabled.`);
  }
  if (!mediaStatus.ffmpeg || !mediaStatus.ffprobe) {
    throw httpError(503, 'Video rendering requires ffmpeg and ffprobe on the server.');
  }
  if (
    process.env.NODE_ENV === 'production'
    && settings.voiceId !== 'none'
    && (!process.env.ELEVENLABS_API_KEY || !(process.env.ELEVENLABS_VOICE_ID || process.env.ELEVENLABS_VOICE_MAP))
  ) {
    throw httpError(503, 'Voiceover is unavailable: configure ELEVENLABS_API_KEY and an ElevenLabs voice ID on the server.');
  }
  const hasDialogue = (project.script?.scenes || []).some((scene) => String(scene.dialogue || '').trim());
  if (hasDialogue && (
    !process.env.ELEVENLABS_API_KEY
    || !(process.env.ELEVENLABS_VOICE_ID || process.env.ELEVENLABS_VOICE_MAP)
    || process.env.ELEVENLABS_LIPSYNC_ENABLED !== 'true'
  )) {
    throw httpError(503, 'Character dialogue requires an ElevenLabs voice ID and ELEVENLABS_LIPSYNC_ENABLED=true.');
  }
}

function defaultEdit(project) {
  return {
    settings: {
      voiceId: project.character?.voiceId || 'Daniel',
      music: 'cinematic',
      musicVolume: 0.34,
      captions: true,
      captionStyle: 'bold',
      pacing: 'balanced',
      colorGrade: 'warm',
      motion: 'dynamic',
      ...(project.edit?.settings || {}),
    },
    status: 'idle',
    previewUrl: null,
    renderedAt: null,
    duration: 0,
    width: 0,
    height: 0,
  };
}

function invalidateBelowScript(project) {
  project.production = { status: 'idle', frames: [], generatedAt: null };
  project.edit = { ...defaultEdit(project), previewUrl: null, renderedAt: null, duration: 0, width: 0, height: 0 };
  project.exports = [];
}

function sanitizeScript(rawScript, project) {
  const fallbackBg = project.dna?.recommendedBgKeys?.[0] || 'cosmic-field';
  const rawScenes = Array.isArray(rawScript?.scenes) ? rawScript.scenes : [];
  if (!rawScenes.length) throw httpError(400, 'A storyboard needs at least one scene');
  if (rawScenes.length > 16) throw httpError(400, 'A storyboard can have at most 16 scenes');
  const motions = ['in', 'pan-right', 'out', 'pan-left'];
  const text = (value, fallback, max) =>
    typeof value === 'string' && value.trim() ? value.trim().slice(0, max) : fallback;

  const scenes = rawScenes.map((raw, i) => {
    const rawDuration = Number(raw?.duration);
    return {
      id: typeof raw?.id === 'string' && /^[a-zA-Z0-9_-]+$/.test(raw.id) ? raw.id : uid('sc_'),
      index: i + 1,
      label: text(raw?.label, `Scene ${i + 1}`, 40),
      title: text(raw?.title || raw?.onScreenText, `Scene ${i + 1}`, 90),
      onScreenText: text(raw?.onScreenText || raw?.title, `Scene ${i + 1}`, 90),
      vo: text(raw?.vo, '', 900),
      dialogue: text(raw?.dialogue, '', 900),
      dialogueVoiceId: VOICES.some((voice) => voice.id === raw?.dialogueVoiceId)
        ? raw.dialogueVoiceId
        : project.character?.voiceId || 'Daniel',
      visual: text(raw?.visual, '', 900),
      action: text(raw?.action, '', 600),
      camera: text(raw?.camera, 'Slow cinematic push-in', 90),
      bgKey: BG_IDS.has(raw?.bgKey) ? raw.bgKey : fallbackBg,
      duration: Math.round(clamp(Number.isFinite(rawDuration) ? rawDuration : 5, 2.5, 20) * 10) / 10,
      transition: text(raw?.transition, 'soft cut', 32),
      expression: text(raw?.expression, project.character?.expression || 'Grounded', 32),
      pose: text(raw?.pose, project.character?.pose || 'Direct to camera', 40),
      sfx: text(raw?.sfx, 'subtle whoosh', 40),
      motion: motions.includes(raw?.motion) ? raw.motion : motions[i % motions.length],
    };
  });

  return {
    id: typeof rawScript?.id === 'string' ? rawScript.id : uid('scr_'),
    title: text(rawScript?.title, project.title || 'Untitled story', 140),
    hook: text(rawScript?.hook, scenes[0].vo, 600),
    cta: text(rawScript?.cta, scenes[scenes.length - 1].vo, 600),
    angle: text(rawScript?.angle, '', 600),
    totalDuration: Math.round(scenes.reduce((sum, scene) => sum + scene.duration, 0)),
    scenes,
    engine: project.script?.engine || 'user',
    generatedAt: project.script?.generatedAt || new Date().toISOString(),
    editedAt: new Date().toISOString(),
    instruction: project.script?.instruction || '',
  };
}

app.disable('x-powered-by');
app.use(express.json({ limit: '4mb' }));

app.use(
  '/files',
  express.static(dataDir(), {
    index: false,
    fallthrough: true,
    setHeaders: (res) => {
      res.setHeader('Accept-Ranges', 'bytes');
    },
  })
);

app.get('/api/health', async (req, res) => {
  const llm = llmStatus();
  res.json({
    ok: true,
    mode: llm.configured ? 'ai' : 'demo',
    llm,
    media: mediaStatus,
  });
});

app.get('/api/config', async (req, res) => {
  const llm = llmStatus();
  res.json({
    characters: CHARACTER_PRESETS,
    voices: VOICES,
    backgrounds: BACKGROUNDS,
    samples: SAMPLES,
    exportPresets: EXPORT_PRESETS,
    platforms: PLATFORMS,
    health: {
      ok: true,
      mode: llm.configured ? 'ai' : 'demo',
      llm,
      media: mediaStatus,
    },
  });
});

app.get('/api/projects', async (req, res) => {
  const projects = await listProjects();
  const stats = await projectStats();
  res.json({ projects: projects.map(summarizeProject), stats });
});

app.post('/api/projects', async (req, res) => {
  const url = String(req.body?.url || '').trim();
  if (url && !/^https?:\/\//i.test(url) && !/^[\w.-]+\.[a-z]{2,}\//i.test(url)) {
    throw httpError(400, 'Enter a valid public channel or video URL');
  }
  const project = await createProject({ url, title: req.body?.title || '' });
  res.status(201).json({ project });
});

app.get('/api/projects/:id', async (req, res) => {
  const project = await mustProject(req.params.id);
  res.json({ project });
});

app.delete('/api/projects/:id', async (req, res) => {
  await mustProject(req.params.id);
  await deleteProject(req.params.id);
  res.json({ ok: true });
});

app.post('/api/projects/:id/analyze', async (req, res) => {
  const project = await mustProject(req.params.id);
  const url = String(req.body?.url || project.reference?.url || '').trim();
  if (!url) throw httpError(400, 'Paste a channel or video URL to analyze');
  if (!/^https?:\/\//i.test(url) && !/^[\w.-]+\.[a-z]{2,}\//i.test(url)) {
    throw httpError(400, 'Enter a valid public channel or video URL');
  }
  const normalizedUrl = /^https?:\/\//i.test(url) ? url : `https://${url}`;
  const rawContext = req.body?.context;
  if (rawContext !== undefined && typeof rawContext !== 'string') {
    throw httpError(400, 'TikTok description must be plain text');
  }
  const context = rawContext?.trim() || '';
  if (context.length > 2000) throw httpError(400, 'Keep the TikTok description under 2,000 characters');
  const reference = describeReference(normalizedUrl, undefined, context);
  const needsTikTokContext = reference.platform === 'tiktok' && !reference.sampleId;
  if (needsTikTokContext && context.length < 20) {
    throw httpError(400, 'TikTok content is not available to this app. Add its caption or a short description before analysis.');
  }
  const llm = llmStatus();
  if (needsTikTokContext && !llm.configured) {
    throw httpError(503, 'Description-based TikTok analysis requires the Live AI engine. No generic report was created.');
  }
  let dna = generateDNA(reference);
  let dnaEngine = 'demo';
  if (llm.configured) {
    try {
      dna = await enhanceDNA(reference, dna);
      dnaEngine = 'ai';
    } catch (error) {
      if (needsTikTokContext) {
        console.warn('[analyze] TikTok description analysis failed:', error.message);
        throw httpError(502, 'The TikTok description could not be analyzed. No generic report was created; please try again.');
      }
      console.warn('[analyze] LLM DNA enhancement failed, using local engine:', error.message);
    }
  }
  let ideas = generateIdeas(dna);
  let ideasEngine = 'demo';
  if (llm.configured) {
    try {
      ideas = await enhanceIdeas(dna, ideas);
      ideasEngine = 'ai';
    } catch (error) {
      if (needsTikTokContext) {
        console.warn('[analyze] TikTok idea generation failed:', error.message);
        throw httpError(502, 'Ideas could not be generated from the TikTok description. No generic ideas were substituted; please try again.');
      }
      console.warn('[analyze] LLM idea generation failed, using local engine:', error.message);
    }
  }

  project.reference = { ...reference, platform: detectPlatform(normalizedUrl), analyzedAt: new Date().toISOString() };
  project.dna = dna;
  project.ideas = ideas;
  project.selectedIdeaId = null;
  project.title = `${reference.creator} — DNA study`;
  if (!project.character) project.edit = defaultEdit(project);
  invalidateBelowScript(project);
  project.script = null;
  project.stage = 'dna';
  project.meta = { ...(project.meta || {}), engines: { ...(project.meta?.engines || {}), dna: dnaEngine, ideas: ideasEngine, script: null } };
  await removeArtifacts(project.id, ['frames', 'draft', 'exports', 'renders']);
  await saveProject(project);
  res.json({ project });
});

app.post('/api/projects/:id/ideas/select', async (req, res) => {
  const project = await mustProject(req.params.id);
  if (!project.dna) throw httpError(400, 'Analyze a reference before choosing an idea');
  const customTopic = String(req.body?.customTopic || '').trim();
  let idea = null;
  if (customTopic) {
    if (customTopic.length < 4) throw httpError(400, 'Describe your idea in a few more words');
    idea = customIdea(customTopic.slice(0, 160), project.dna);
    project.ideas = [...(project.ideas || []), idea];
  } else {
    const ideaId = String(req.body?.ideaId || '');
    idea = (project.ideas || []).find((item) => item.id === ideaId);
    if (!idea) throw httpError(400, 'Choose a suggested idea or enter your own topic');
  }
  project.selectedIdeaId = idea.id;
  project.title = idea.title;
  project.script = null;
  project.meta = { ...(project.meta || {}), engines: { ...(project.meta?.engines || {}), script: null } };
  invalidateBelowScript(project);
  project.stage = 'ideas';
  await removeArtifacts(project.id, ['frames', 'draft', 'exports', 'renders']);
  await saveProject(project);
  res.json({ project });
});

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 14 * 1024 * 1024 },
  fileFilter: (req, file, cb) => {
    if (/^image\//i.test(file.mimetype)) cb(null, true);
    else cb(httpError(400, 'Please upload a PNG, JPG or WebP image'));
  },
});

const flowClipUpload = multer({
  storage: multer.diskStorage({
    destination(req, _file, callback) {
      const directory = projectFile(req.params.id, 'flow-clips', req.flowBatchId);
      fs.mkdir(directory, { recursive: true }).then(
        () => callback(null, directory),
        callback
      );
    },
    filename(req, _file, callback) {
      req.flowClipIndex = (req.flowClipIndex || 0) + 1;
      callback(null, `clip-${String(req.flowClipIndex).padStart(2, '0')}.mp4`);
    },
  }),
  limits: { files: 6, fileSize: 40 * 1024 * 1024 },
  fileFilter: (req, file, callback) => {
    if (file.mimetype === 'video/mp4' || path.extname(file.originalname).toLowerCase() === '.mp4') {
      callback(null, true);
    } else {
      callback(httpError(400, 'Flow clips must be MP4 files.'));
    }
  },
});

async function receiveFlowClips(req, res, next) {
  try {
    await mustProject(req.params.id);
    req.flowBatchId = uid('flow_');
    req.flowClipIndex = 0;
    flowClipUpload.array('clips', 6)(req, res, next);
  } catch (error) {
    next(error);
  }
}

app.post('/api/projects/:id/character/image', upload.single('image'), async (req, res) => {
  const project = await mustProject(req.params.id);
  if (!req.file) throw httpError(400, 'Choose an image to upload');
  let processed;
  try {
    processed = await sharp(req.file.buffer)
      .rotate()
      .resize({ width: 1200, height: 1200, fit: 'inside', withoutEnlargement: true })
      .png({ compressionLevel: 8 })
      .toBuffer();
  } catch {
    throw httpError(400, 'That image could not be read. Try a PNG, JPG or WebP file.');
  }
  await fs.mkdir(projectFile(project.id, 'assets'), { recursive: true });
  await fs.writeFile(projectFile(project.id, 'assets', 'character.png'), processed);
  project.character = {
    ...(project.character || {}),
    presetId: null,
    imageFile: 'character.png',
    imageUrl: `${projectUrl(project.id, 'assets', 'character.png')}?v=${Date.now()}`,
    updatedAt: new Date().toISOString(),
  };
  await saveProject(project);
  res.json({ project, character: project.character });
});

app.post('/api/projects/:id/character/suggest', async (req, res) => {
  const project = await mustProject(req.params.id);
  if (!project.dna) throw httpError(400, 'Analyze a reference before suggesting a character.');
  if (!llmStatus().configured) {
    throw httpError(503, 'AI character suggestions require a configured Live AI key.');
  }
  const suggestion = await suggestCharacter(project);
  res.json({ suggestion });
});

app.post('/api/projects/:id/character', async (req, res) => {
  const project = await mustProject(req.params.id);
  if (!project.dna) throw httpError(400, 'Analyze a reference first');
  const body = req.body || {};
  const name = String(body.name || '').trim().slice(0, 60);
  if (name.length < 2) throw httpError(400, 'Give your character a name');
  const preset = body.presetId ? CHARACTER_PRESETS.find((item) => item.id === body.presetId) : null;
  const existing = project.character || {};
  const voice = VOICES.find((v) => v.id === body.voiceId) || VOICES.find((v) => v.id === preset?.voiceId) || VOICES[1];

  let image = {};
  if (preset) {
    image = { presetId: preset.id, imageFile: null, imageUrl: preset.imageUrl, palette: preset.palette };
  } else if (existing.imageFile) {
    image = { presetId: null, imageFile: existing.imageFile, imageUrl: existing.imageUrl, palette: existing.palette || [] };
  } else {
    throw httpError(400, 'Choose a preset or upload a character image');
  }

  const accent = /^#[0-9a-fA-F]{6}$/.test(body.accent || '') ? body.accent : preset?.accent || existing.accent || project.dna.palette?.[0] || '#D8FF5F';
  const traits = Array.isArray(body.traits)
    ? body.traits.filter((t) => typeof t === 'string' && t.trim()).map((t) => t.trim().slice(0, 24)).slice(0, 6)
    : preset?.traits || existing.traits || [];

  project.character = {
    id: preset?.id || existing.id || uid('char_'),
    name,
    role: String(body.role ?? preset?.role ?? existing.role ?? 'On-camera AI host').trim().slice(0, 100),
    description: String(body.description ?? preset?.description ?? existing.description ?? '').trim().slice(0, 600),
    style: String(body.style ?? preset?.style ?? existing.style ?? '').trim().slice(0, 200),
    wardrobe: String(body.wardrobe ?? preset?.wardrobe ?? existing.wardrobe ?? '').trim().slice(0, 240),
    expression: String(body.expression ?? preset?.expression ?? existing.expression ?? 'Grounded').trim().slice(0, 32),
    pose: String(body.pose ?? preset?.pose ?? existing.pose ?? 'Direct to camera').trim().slice(0, 40),
    framing: String(body.framing ?? preset?.framing ?? existing.framing ?? 'Medium close-up').trim().slice(0, 40),
    voiceId: voice.id,
    traits,
    accent,
    ...image,
    updatedAt: new Date().toISOString(),
  };

  // Keep chosen editor settings aligned with the character's default voice unless the user picked one.
  project.edit = defaultEdit(project);
  project.edit.settings.voiceId = voice.id;
  project.script = null;
  project.meta = { ...(project.meta || {}), engines: { ...(project.meta?.engines || {}), script: null } };
  invalidateBelowScript(project);
  project.stage = 'character';
  await removeArtifacts(project.id, ['frames', 'draft', 'exports', 'renders']);
  await saveProject(project);
  res.json({ project });
});

app.post('/api/projects/:id/script/generate', async (req, res) => {
  const project = await mustProject(req.params.id);
  if (!project.dna) throw httpError(400, 'Analyze a reference first');
  const idea = (project.ideas || []).find((item) => item.id === project.selectedIdeaId);
  if (!idea) throw httpError(400, 'Select a content idea first');
  if (!project.character?.name) throw httpError(400, 'Choose or create a character first');
  const instruction = String(req.body?.instruction || '').trim().slice(0, 500);
  project.script = { instruction };
  let script = generateScript(project, { instruction });
  if (llmStatus().configured) {
    try {
      script = await enhanceScript(project, script);
    } catch (error) {
      console.warn('[script] LLM script enhancement failed, using local engine:', error.message);
      script.engine = 'demo';
    }
  }
  script.instruction = instruction;
  project.script = script;
  project.title = script.title;
  invalidateBelowScript(project);
  project.stage = 'script';
  project.meta = { ...(project.meta || {}), engines: { ...(project.meta?.engines || {}), script: script.engine } };
  await removeArtifacts(project.id, ['frames', 'draft', 'exports', 'renders']);
  await saveProject(project);
  res.json({ project });
});

app.patch('/api/projects/:id/script', async (req, res) => {
  const project = await mustProject(req.params.id);
  if (!project.dna || !project.character?.name) throw httpError(400, 'Complete the earlier steps first');
  const script = sanitizeScript(req.body?.script, project);
  project.script = script;
  project.title = script.title;
  invalidateBelowScript(project);
  project.stage = 'script';
  await removeArtifacts(project.id, ['frames', 'draft', 'exports', 'renders']);
  await saveProject(project);
  res.json({ project });
});

app.get('/api/projects/:id/scenes/:sceneId/frame.png', async (req, res) => {
  const project = await mustProject(req.params.id);
  const scenes = project.script?.scenes || [];
  const sceneIndex = scenes.findIndex((item) => item.id === req.params.sceneId);
  if (sceneIndex === -1) throw httpError(404, 'Scene not found');
  const aspect = ALLOWED_ASPECTS.includes(String(req.query.aspect)) ? String(req.query.aspect) : '9:16';
  const logical = aspectDims(aspect, '1080p');
  const width = clamp(Math.round(Number(req.query.w) || Math.round(logical.width * 0.5)), 160, 1920);
  const height = clamp(Math.round(Number(req.query.h) || Math.round((width * logical.height) / logical.width)), 160, 1920);
  const buffer = await generateFrame(project, scenes[sceneIndex], sceneIndex, {
    aspect,
    width,
    height,
    captions: req.query.captions === '0' ? false : undefined,
    totalScenes: scenes.length,
  });
  res.setHeader('Content-Type', 'image/png');
  res.setHeader('Cache-Control', 'no-store');
  res.send(buffer);
});

app.get('/api/projects/:id/cover.png', async (req, res) => {
  const project = await mustProject(req.params.id);
  const buffer = await generateCover(project);
  res.setHeader('Content-Type', 'image/png');
  res.setHeader('Cache-Control', 'no-store');
  res.send(buffer);
});

app.post('/api/projects/:id/production/start', async (req, res) => {
  const project = await mustProject(req.params.id);
  if (!project.script?.scenes?.length) throw httpError(400, 'Generate a storyboard first');
  if (!project.character?.name) throw httpError(400, 'Choose a character first');
  if (projectLocks.has(project.id)) throw httpError(409, 'A render is already running for this project');
  const frames = await generateProductionFrames(project);
  project.production = {
    status: 'ready',
    frames,
    generatedAt: new Date().toISOString(),
    width: 1080,
    height: 1920,
  };
  project.edit = { ...defaultEdit(project), previewUrl: null, renderedAt: null, duration: 0, width: 0, height: 0 };
  project.exports = [];
  project.stage = 'production';
  await removeArtifacts(project.id, ['draft', 'exports', 'renders']);
  await saveProject(project);
  res.json({ project });
});

app.post('/api/projects/:id/edit/render', async (req, res) => {
  const project = await mustProject(req.params.id);
  if (!project.script?.scenes?.length) throw httpError(400, 'Generate a storyboard first');
  if (!project.character?.name) throw httpError(400, 'Choose a character first');
  const merged = normalizeSettings(project, req.body?.settings || {});
  validateRenderConfiguration(project, merged);
  const snapshot = deepClone(project);
  const job = startJob('draft', project.id, async (report) => {
    const result = await renderDraft(snapshot, { settings: merged, onProgress: report });
    await removeArtifacts(project.id, ['exports']);
    const fresh = await mustProject(project.id);
    fresh.edit = {
      settings: merged,
      status: 'ready',
      previewUrl: result.previewUrl,
      renderedAt: new Date().toISOString(),
      duration: result.duration,
      width: result.width,
      height: result.height,
    };
    fresh.production = {
      ...fresh.production,
      videoScenes: result.sceneAssets,
      audioScenes: result.audioAssets,
    };
    fresh.exports = [];
    fresh.stage = 'edit';
    await saveProject(fresh);
    return {
      previewUrl: result.previewUrl,
      duration: result.duration,
      width: result.width,
      height: result.height,
      settings: merged,
      videoScenes: result.sceneAssets,
      audioScenes: result.audioAssets,
    };
  });
  res.status(202).json({ job: publicJob(job) });
});

app.post('/api/projects/:id/flow-clips/merge', receiveFlowClips, async (req, res) => {
  const project = await mustProject(req.params.id);
  const files = Array.isArray(req.files) ? req.files : [];
  if (!files.length) throw httpError(400, 'Choose at least one Flow MP4 clip.');

  const batchId = req.flowBatchId;
  const outputPath = projectFile(project.id, 'flow-clips', batchId, 'merged.mp4');
  let result;
  try {
    result = await mergeFlowClips(project.id, files.map((file) => file.path), outputPath);
  } catch (error) {
    if (error?.code === 'FLOW_CLIP_INVALID') {
      throw httpError(422, error.message);
    }
    throw error;
  }

  project.flowMerge = {
    previewUrl: `${projectUrl(project.id, 'flow-clips', batchId, 'merged.mp4')}?v=${Date.now()}`,
    duration: result.duration,
    width: result.width,
    height: result.height,
    clipCount: result.clipCount,
    createdAt: new Date().toISOString(),
  };
  await saveProject(project);
  res.json({ project });
});

app.post('/api/projects/:id/exports', async (req, res) => {
  const project = await mustProject(req.params.id);
  if (!project.script?.scenes?.length) throw httpError(400, 'Generate a storyboard first');
  if (!project.character?.name) throw httpError(400, 'Choose a character first');
  const preset = EXPORT_PRESETS.find((item) => item.id === req.body?.presetId) || EXPORT_PRESETS[1];
  const aspect = ALLOWED_ASPECTS.includes(req.body?.aspect) ? req.body.aspect : preset.aspect;
  const resolution = ALLOWED_RESOLUTIONS.includes(req.body?.resolution) ? req.body.resolution : preset.resolution;
  const settings = normalizeSettings(project, project.edit?.settings);
  validateRenderConfiguration(project, settings);
  const dims = aspectDims(aspect, resolution);
  const exportId = uid('exp_');
  const record = {
    id: exportId,
    presetId: preset.id,
    platform: preset.platform,
    format: preset.format,
    label: preset.platform,
    aspect,
    resolution,
    width: dims.width,
    height: dims.height,
    status: 'rendering',
    url: null,
    fileName: null,
    size: 0,
    duration: 0,
    createdAt: new Date().toISOString(),
  };
  project.exports = [...(project.exports || []), record];
  await saveProject(project);

  const snapshot = deepClone(project);
  let job;
  try {
    job = startJob('export', project.id, async (report) => {
      try {
        const result = await renderExport(snapshot, {
          preset,
          aspect,
          resolution,
          settings: snapshot.edit?.settings,
          exportId,
          onProgress: report,
        });
        const fresh = await mustProject(project.id);
        const rec = (fresh.exports || []).find((item) => item.id === exportId);
        if (rec) {
          Object.assign(rec, {
            status: 'ready',
            url: result.url,
            fileName: result.fileName,
            size: result.size,
            duration: result.duration,
            width: result.width,
            height: result.height,
            completedAt: new Date().toISOString(),
          });
          fresh.stage = 'export';
          fresh.production = {
            ...fresh.production,
            videoScenes: result.sceneAssets,
            audioScenes: result.audioAssets,
          };
          fresh.updatedAt = new Date().toISOString();
          fresh.rev = (fresh.rev || 0) + 1;
          await saveProject(fresh);
        }
        return {
          exportId,
          url: result.url,
          fileName: result.fileName,
          size: result.size,
          duration: result.duration,
          width: result.width,
          height: result.height,
          aspect: result.aspect,
          resolution: result.resolution,
          platform: preset.platform,
        };
      } catch (error) {
        const fresh = await getProject(project.id);
        const rec = fresh?.exports?.find((item) => item.id === exportId);
        if (fresh && rec) {
          rec.status = 'error';
          rec.error = safeJobError(error);
          await saveProject(fresh);
        }
        throw error;
      }
    });
  } catch (error) {
    const fresh = await mustProject(project.id);
    fresh.exports = (fresh.exports || []).filter((item) => item.id !== exportId);
    await saveProject(fresh);
    throw error;
  }
  res.status(202).json({ job: publicJob(job), exportId });
});

app.get('/api/jobs/:jobId', async (req, res) => {
  const job = jobs.get(req.params.jobId);
  if (!job) throw httpError(404, 'Job not found. It may have expired after a server restart.');
  res.json({ job: publicJob(job) });
});

const distDir = path.join(process.cwd(), 'dist');
if (process.env.NODE_ENV === 'production') {
  app.use(express.static(distDir, { index: false }));
  app.use(async (req, res, next) => {
    if (req.method !== 'GET' || req.path.startsWith('/api') || req.path.startsWith('/files')) return next();
    try {
      await fs.access(path.join(distDir, 'index.html'));
      res.sendFile(path.join(distDir, 'index.html'));
    } catch {
      next();
    }
  });
}

app.use((req, res, next) => {
  if (req.path.startsWith('/api')) return res.status(404).json({ error: 'API route not found' });
  return next();
});

app.use((error, req, res, next) => {
  if (res.headersSent) return next(error);
  const status = error.status || (error.code === 'LIMIT_FILE_SIZE' ? 413 : 500);
  if (status >= 500) {
    const errorId = uid('err_');
    console.error(`[api:${errorId}] ${req.method} ${req.originalUrl}`, error);
    return res.status(status).json({
      error: error.publicMessage || 'The studio could not complete this request. Your project is saved; please try again.',
      errorId,
    });
  }
  const message = error.code === 'LIMIT_FILE_SIZE'
    ? 'Image is too large (14MB max)'
    : error.message || 'The request could not be completed';
  return res.status(status).json({ error: message });
});

async function start() {
  await initStore();
  await seedIfEmpty();
  mediaStatus = await environmentStatus();
  app.listen(PORT, () => {
    const llm = llmStatus();
    console.log(`\n  4Vision Technologies API ready → http://localhost:${PORT}`);
    console.log(`  Intelligence: ${llm.configured ? `live (${llm.model})` : 'local demo engine'} · Media: ffmpeg=${mediaStatus.ffmpeg} ${mediaStatus.videoProvider}=${mediaStatus.aiVideo} ElevenLabs=${mediaStatus.elevenLabs} lip-sync=${mediaStatus.lipsync}\n`);
  });
}

start().catch((error) => {
  console.error('Failed to start 4Vision Technologies API:', error);
  process.exit(1);
});
