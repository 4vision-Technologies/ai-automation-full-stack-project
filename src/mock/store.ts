import type {
  AppConfig,
  Character,
  EditSettings,
  Job,
  Project,
  ProjectStats,
  ProjectSummary,
  Scene,
  Script,
} from '../types';
import { clamp, deepClone, describeReference, uid } from './engine';
import {
  ENGINE_SLOTS,
  aiDirectorEngine,
  aiVideoGenerationEngine,
  autoVideoEditingEngine,
  characterConsistencyEngine,
  contentDnaEngine,
  platformOptimizationEngine,
  trendDiscoveryEngine,
} from './engines';
import type { EngineSlot } from './engines';
import { loadMockImage } from './frames';
import { BACKGROUNDS, CHARACTER_PRESETS, EXPORT_PRESETS, PLATFORMS, SAMPLES, VOICES } from './presets';

/**
 * Mock data model for the UI mockup.
 *
 * Implements the same contract as the real API (src/api.ts) entirely in the
 * browser: projects persist to localStorage, AI calls return curated mock
 * results behind simulated latency, and renders/exports advance as timed jobs.
 * The upcoming backend can replace this module without touching the UI.
 */

const STORAGE_KEY = 'origyn.mock.v1';
const STATE_VERSION = 1;

const wait = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));
const nowIso = () => new Date().toISOString();

/* ------------------------------------------------------------------ */
/* Persistence                                                         */
/* ------------------------------------------------------------------ */

interface MockState {
  version: number;
  projects: Project[];
}

let state: MockState | null = null;

function freshState(): MockState {
  return { version: STATE_VERSION, projects: seedProjects() };
}

function ensureState(): MockState {
  if (state) return state;
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (raw) {
      const parsed = JSON.parse(raw) as MockState;
      if (parsed && parsed.version === STATE_VERSION && Array.isArray(parsed.projects)) {
        state = parsed;
        return state;
      }
    }
  } catch {
    /* storage unavailable or corrupt — fall through to a fresh seed */
  }
  state = freshState();
  persist();
  return state;
}

function persist() {
  if (!state) return;
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
  } catch {
    /* storage full or blocked — keep working in memory */
  }
}

function allProjects(): Project[] {
  return ensureState().projects;
}

function findProject(id: string): Project | undefined {
  return allProjects().find((item) => item.id === id);
}

function mustProject(id: string): Project {
  const project = findProject(id);
  if (!project) throw new Error('Project not found');
  return project;
}

function touch(project: Project) {
  project.updatedAt = nowIso();
  project.rev = (project.rev || 0) + 1;
  persist();
}

/** Record which independent engine produced (or cleared) each artifact. */
function markEngines(project: Project, patch: Partial<Record<EngineSlot, string | null>>) {
  const engines: Record<string, string | null> = { ...(project.meta?.engines || {}) };
  for (const slot of ENGINE_SLOTS) {
    if (!(slot in engines)) engines[slot] = null;
  }
  Object.assign(engines, patch);
  project.meta = { ...(project.meta || {}), engines };
}

/* ------------------------------------------------------------------ */
/* Project helpers                                                     */
/* ------------------------------------------------------------------ */

function defaultEdit(project: Project, settings?: Partial<EditSettings>): Project['edit'] {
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
      ...(settings || {}),
    },
    status: 'idle',
    previewUrl: null,
    renderedAt: null,
    duration: 0,
    width: 0,
    height: 0,
  };
}

function invalidateBelowScript(project: Project) {
  project.production = { status: 'idle', frames: [], generatedAt: null };
  project.edit = defaultEdit(project);
  project.exports = [];
}

function blankProject(id: string, url = '', title = ''): Project {
  const now = nowIso();
  return {
    id,
    title: title || 'Untitled project',
    createdAt: now,
    updatedAt: now,
    rev: 1,
    stage: 'reference',
    reference: { url: url.trim(), platform: 'other', creator: '' },
    dna: null,
    ideas: [],
    selectedIdeaId: null,
    character: null,
    script: null,
    production: { status: 'idle', frames: [], generatedAt: null },
    edit: {
      status: 'idle',
      settings: {
        voiceId: '',
        music: 'cinematic',
        musicVolume: 0.34,
        captions: true,
        captionStyle: 'bold',
        pacing: 'balanced',
        colorGrade: 'warm',
        motion: 'dynamic',
      },
      previewUrl: null,
      renderedAt: null,
      duration: 0,
      width: 0,
      height: 0,
    },
    exports: [],
    meta: { engines: {} },
  };
}

function nextRouteFor(project: Project) {
  if (!project.dna) return 'reference';
  if (!project.selectedIdeaId) return 'ideas';
  if (!project.character?.name) return 'character';
  if (!project.script?.scenes?.length) return 'script';
  if (!project.production?.generatedAt) return 'production';
  if (!project.edit?.previewUrl) return 'edit';
  return 'export';
}

function summarizeProject(project: Project): ProjectSummary {
  return {
    id: project.id,
    title: project.title,
    stage: project.stage,
    nextStep: nextRouteFor(project) as ProjectSummary['nextStep'],
    updatedAt: project.updatedAt,
    createdAt: project.createdAt,
    rev: project.rev,
    reference: {
      creator: project.reference?.creator || '',
      platform: project.reference?.platform || 'other',
      url: project.reference?.url || '',
    },
    niche: project.dna?.niche || null,
    theme: project.dna?.theme || null,
    palette: project.dna?.palette || null,
    score: project.dna?.score || null,
    characterName: project.character?.name || null,
    characterImage: project.character?.imageUrl || null,
    sceneCount: project.script?.scenes?.length || 0,
    duration: project.script?.totalDuration || 0,
    hasDraft: Boolean(project.edit?.previewUrl),
    draftUrl: project.edit?.previewUrl || null,
    exportCount: project.exports?.length || 0,
    latestExport: project.exports?.find((item) => item.status === 'ready') || null,
    engines: project.meta?.engines || {},
    titleIdea: project.script?.title || null,
  };
}

function projectStats(projects: Project[]): ProjectStats {
  const allScenes = projects.reduce((sum, p) => sum + (p.script?.scenes?.length || 0), 0);
  const exportsReady = projects.reduce(
    (sum, p) => sum + (p.exports?.filter((e) => e.status === 'ready').length || 0),
    0
  );
  const scored = projects.filter((p) => p.dna?.score);
  const avgScore = scored.length ? Math.round(scored.reduce((sum, p) => sum + (p.dna?.score || 0), 0) / scored.length) : 0;
  const totalSeconds = projects.reduce((sum, p) => sum + (p.edit?.duration || 0), 0);
  return {
    projects: projects.length,
    scenes: allScenes,
    exports: exportsReady,
    avgScore,
    totalSeconds: Math.round(totalSeconds),
  };
}

function sanitizeScript(raw: Script, project: Project): Script {
  const fallbackBg = project.dna?.recommendedBgKeys?.[0] || 'cosmic-field';
  const motions: Scene['motion'][] = ['in', 'out', 'pan-left', 'pan-right'];
  const clip = (value: unknown, fallback: string, max: number) =>
    String(value ?? fallback).trim().slice(0, max) || fallback;
  const rawScenes = Array.isArray(raw.scenes) ? raw.scenes.slice(0, 16) : [];
  const scenes: Scene[] = rawScenes.map((item, i) => {
    const duration = Number(item.duration);
    const onScreen = clip(item.onScreenText || item.title, `Scene ${i + 1}`, 90);
    return {
      id: item.id || uid('sc_'),
      index: i + 1,
      label: clip(item.label, `Scene ${i + 1}`, 40),
      title: onScreen,
      onScreenText: onScreen,
      vo: String(item.vo ?? '').slice(0, 900),
      visual: String(item.visual ?? '').slice(0, 900),
      action: String(item.action ?? '').slice(0, 600),
      camera: clip(item.camera, 'Slow cinematic push-in', 90),
      bgKey: BACKGROUNDS.some((bg) => bg.id === item.bgKey) ? item.bgKey : fallbackBg,
      duration: Math.round(clamp(Number.isFinite(duration) ? duration : 5, 2.5, 20) * 10) / 10,
      transition: clip(item.transition, 'soft cut', 32),
      expression: clip(item.expression, project.character?.expression || 'Grounded', 32),
      pose: clip(item.pose, project.character?.pose || 'Direct to camera', 40),
      sfx: clip(item.sfx, 'subtle whoosh', 40),
      motion: motions.includes(item.motion) ? item.motion : motions[i % motions.length],
    };
  });
  return {
    id: raw.id || uid('scr_'),
    title: clip(raw.title, project.script?.title || project.title || 'Untitled story', 140),
    hook: String(raw.hook ?? scenes[0]?.vo ?? '').slice(0, 600),
    cta: String(raw.cta ?? scenes[scenes.length - 1]?.vo ?? '').slice(0, 600),
    angle: String(raw.angle ?? '').slice(0, 600),
    totalDuration: Math.round(scenes.reduce((sum, scene) => sum + scene.duration, 0)),
    scenes,
    engine: project.script?.engine || 'mock',
    generatedAt: project.script?.generatedAt || nowIso(),
    editedAt: nowIso(),
    instruction: project.script?.instruction || '',
  };
}

/* ------------------------------------------------------------------ */
/* Production / export record helpers                                  */
/* ------------------------------------------------------------------ */

/* ------------------------------------------------------------------ */
/* Seeded demo projects                                                */
/* ------------------------------------------------------------------ */

function seedProjects(): Project[] {
  const now = Date.now();
  const hoursAgo = (h: number) => new Date(now - h * 3600_000).toISOString();

  // 01 — finished cut with draft + platform exports (Mindful Money / Maya)
  const financeSample = SAMPLES[1];
  const done = blankProject('prj_demo_finance', financeSample.url, 'Your paycheck has a 72-hour window');
  done.createdAt = hoursAgo(52);
  done.reference = describeReference(financeSample.url);
  done.dna = contentDnaEngine.run(done.reference);
  done.ideas = trendDiscoveryEngine.run(done.dna);
  done.selectedIdeaId = (done.ideas.find((item) => item.id === 'finance-2') || done.ideas[0]).id;
  done.character = {
    ...deepClone(CHARACTER_PRESETS[1]),
    id: 'chr_maya',
    updatedAt: hoursAgo(50),
  } as Character;
  done.edit = defaultEdit(done);
  done.edit.settings.voiceId = done.character.voiceId || 'Samantha';
  done.script = aiDirectorEngine.run(done);
  done.title = done.script.title;
  done.production = { ...aiVideoGenerationEngine.run(done), generatedAt: hoursAgo(26) };
  done.edit = {
    ...defaultEdit(done),
    status: 'ready',
    previewUrl: `mock://draft/${done.id}?v=${now - 5 * 3600_000}`,
    renderedAt: hoursAgo(5),
    duration: done.script.totalDuration,
    width: 1080,
    height: 1920,
  };
  done.exports = [
    platformOptimizationEngine.createRecord(done, 'tiktok', '9:16', '1080p', hoursAgo(4.6), 'ready'),
    platformOptimizationEngine.createRecord(done, 'reels', '9:16', '1080p', hoursAgo(4.5), 'ready'),
    platformOptimizationEngine.createRecord(done, 'youtube', '16:9', '1080p', hoursAgo(4.4), 'ready'),
  ];
  done.stage = 'export';
  done.updatedAt = hoursAgo(3);
  done.rev = 14;
  markEngines(done, {
    dna: 'mock',
    ideas: 'mock',
    character: 'mock',
    script: 'mock',
    video: 'mock',
    edit: 'mock',
    export: 'mock',
  });

  // 02 — storyboard approved, ready for scene generation (The Stoic Edge / Atlas)
  const stoicSample = SAMPLES[0];
  const scripted = blankProject('prj_demo_stoic', stoicSample.url, 'The 2,000-year-old cure for overthinking');
  scripted.createdAt = hoursAgo(30);
  scripted.reference = describeReference(stoicSample.url);
  scripted.dna = contentDnaEngine.run(scripted.reference);
  scripted.ideas = trendDiscoveryEngine.run(scripted.dna);
  scripted.selectedIdeaId = scripted.ideas[0].id;
  scripted.character = {
    ...deepClone(CHARACTER_PRESETS[0]),
    id: 'chr_atlas',
    updatedAt: hoursAgo(29),
  } as Character;
  scripted.edit = defaultEdit(scripted);
  scripted.script = aiDirectorEngine.run(scripted);
  scripted.title = scripted.script.title;
  scripted.stage = 'script';
  scripted.updatedAt = hoursAgo(7);
  scripted.rev = 9;
  markEngines(scripted, {
    dna: 'mock',
    ideas: 'mock',
    character: 'mock',
    script: 'mock',
    video: null,
    edit: null,
    export: null,
  });

  // 03 — idea locked, character not cast yet (Future Food Lab)
  const foodSample = SAMPLES[2];
  const ideaLocked = blankProject('prj_demo_food', foodSample.url, 'Stop washing your mushrooms');
  ideaLocked.createdAt = hoursAgo(18);
  ideaLocked.reference = describeReference(foodSample.url);
  ideaLocked.dna = contentDnaEngine.run(ideaLocked.reference);
  ideaLocked.ideas = trendDiscoveryEngine.run(ideaLocked.dna);
  ideaLocked.selectedIdeaId = ideaLocked.ideas[0].id;
  ideaLocked.title = ideaLocked.ideas[0].title;
  ideaLocked.stage = 'ideas';
  ideaLocked.updatedAt = hoursAgo(12);
  ideaLocked.rev = 5;
  markEngines(ideaLocked, { dna: 'mock', ideas: 'mock' });

  // 04 — fresh DNA report (Quiet Frame)
  const creativeSample = SAMPLES[3];
  const dnaOnly = blankProject('prj_demo_frame', creativeSample.url, 'Quiet Frame: DNA study');
  dnaOnly.createdAt = hoursAgo(21);
  dnaOnly.reference = describeReference(creativeSample.url);
  dnaOnly.dna = contentDnaEngine.run(dnaOnly.reference);
  dnaOnly.ideas = trendDiscoveryEngine.run(dnaOnly.dna);
  dnaOnly.stage = 'dna';
  dnaOnly.updatedAt = hoursAgo(20);
  dnaOnly.rev = 3;
  markEngines(dnaOnly, { dna: 'mock', ideas: 'mock' });

  return [done, scripted, ideaLocked, dnaOnly];
}

/* ------------------------------------------------------------------ */
/* Simulated jobs                                                      */
/* ------------------------------------------------------------------ */

const DRAFT_PHASES = [
  { at: 0, message: 'Preparing production timeline' },
  { at: 8, message: 'Synthesizing voiceover for each scene' },
  { at: 26, message: 'Composing the music bed' },
  { at: 44, message: 'Applying motion, zooms and transitions' },
  { at: 62, message: 'Burning captions and titles' },
  { at: 80, message: 'Encoding H.264 / AAC' },
  { at: 95, message: 'Finalizing draft' },
];

const EXPORT_PHASES = [
  { at: 0, message: 'Preparing export timeline' },
  { at: 10, message: 'Synthesizing voiceover' },
  { at: 30, message: 'Composing the music bed' },
  { at: 48, message: 'Applying transitions and colour grade' },
  { at: 66, message: 'Burning captions and titles' },
  { at: 82, message: 'Encoding H.264 / AAC' },
  { at: 95, message: 'Muxing audio and packaging MP4' },
];

interface MockJob {
  id: string;
  kind: string;
  projectId: string;
  status: Job['status'];
  progress: number;
  message: string;
  result: Job['result'];
  error: string | null;
  createdAt: string;
  startedAt: number;
  durationMs: number;
  phases: { at: number; message: string }[];
  finalize: () => Record<string, unknown>;
}

const jobs = new Map<string, MockJob>();

function phaseMessage(phases: MockJob['phases'], progress: number) {
  let message = phases[0]?.message || 'Working';
  for (const phase of phases) {
    if (progress >= phase.at) message = phase.message;
  }
  return message;
}

function advanceJob(job: MockJob): Job {
  const elapsed = Date.now() - job.startedAt;
  const pct = Math.min(100, Math.floor((elapsed / job.durationMs) * 100));
  job.progress = Math.max(job.progress, pct);
  job.message = phaseMessage(job.phases, job.progress);
  if (job.progress >= 100 && job.status === 'running') {
    job.progress = 100;
    try {
      job.result = job.finalize();
      job.status = 'done';
      job.message = 'Done';
    } catch (error) {
      job.status = 'error';
      job.error = error instanceof Error ? error.message : 'Render failed';
      job.message = job.error;
    }
  }
  return {
    id: job.id,
    kind: job.kind,
    projectId: job.projectId,
    status: job.status,
    progress: job.progress,
    message: job.message,
    result: job.result,
    error: job.error,
    createdAt: job.createdAt,
  };
}

function createJob(
  kind: string,
  projectId: string,
  durationMs: number,
  phases: MockJob['phases'],
  finalize: () => Record<string, unknown>
): MockJob {
  const job: MockJob = {
    id: uid('job_'),
    kind,
    projectId,
    status: 'running',
    progress: 0,
    message: phases[0]?.message || 'Working',
    result: null,
    error: null,
    createdAt: nowIso(),
    startedAt: Date.now(),
    durationMs,
    phases,
    finalize,
  };
  jobs.set(job.id, job);
  return job;
}

function tickJobs() {
  for (const job of jobs.values()) {
    if (job.status === 'running') advanceJob(job);
  }
  if (jobs.size > 60) {
    const finished = [...jobs.values()].filter((item) => item.status !== 'running').slice(0, 30);
    finished.forEach((item) => jobs.delete(item.id));
  }
}

/* ------------------------------------------------------------------ */
/* Uploaded portrait resizing (mock of server-side sharp resize)       */
/* ------------------------------------------------------------------ */

function readFileAsDataUrl(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result));
    reader.onerror = () => reject(new Error('Could not read that image. Try a PNG, JPG or WebP file.'));
    reader.readAsDataURL(file);
  });
}

function loadHtmlImage(src: string): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => reject(new Error('That image could not be read. Try a PNG, JPG or WebP file.'));
    img.src = src;
  });
}

async function fileToPortrait(file: File): Promise<string> {
  const dataUrl = await readFileAsDataUrl(file);
  const img = await loadHtmlImage(dataUrl);
  const max = 1000;
  const longest = Math.max(img.naturalWidth, img.naturalHeight);
  const scale = Math.min(1, max / (longest || 1));
  if (scale >= 1 && file.size < 1_400_000) return dataUrl;
  const canvas = document.createElement('canvas');
  canvas.width = Math.max(2, Math.round(img.naturalWidth * scale));
  canvas.height = Math.max(2, Math.round(img.naturalHeight * scale));
  const ctx = canvas.getContext('2d');
  if (!ctx) return dataUrl;
  ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
  return canvas.toDataURL('image/jpeg', 0.88);
}

/* ------------------------------------------------------------------ */
/* Mock API implementation                                             */
/* ------------------------------------------------------------------ */

export const mockApi = {
  async getConfig(): Promise<AppConfig> {
    await wait(140);
    return {
      characters: CHARACTER_PRESETS,
      voices: VOICES,
      backgrounds: BACKGROUNDS,
      samples: SAMPLES,
      exportPresets: EXPORT_PRESETS,
      platforms: PLATFORMS,
      health: {
        ok: true,
        mode: 'mock',
        llm: { configured: false, model: 'mock-llm', baseUrl: 'in-browser' },
        media: {
          ffmpeg: false,
          ffprobe: false,
          tts: false,
          aiVideo: false,
          videoProvider: 'kling',
          videoModel: 'kling-4.0-flash',
          elevenLabs: false,
          voiceMap: false,
          lipsync: false,
        },
      },
    };
  },

  async listProjects(): Promise<{ projects: ProjectSummary[]; stats: ProjectStats }> {
    tickJobs();
    await wait(180);
    const projects = [...allProjects()].sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)));
    return { projects: projects.map(summarizeProject), stats: projectStats(projects) };
  },

  async getProject(id: string): Promise<{ project: Project }> {
    tickJobs();
    await wait(110);
    return { project: deepClone(mustProject(id)) };
  },

  async createProject(url: string, title = ''): Promise<{ project: Project }> {
    await wait(280);
    const cleanUrl = String(url || '').trim();
    if (cleanUrl && !/^https?:\/\//i.test(cleanUrl) && !/^[\w.-]+\.[a-z]{2,}\//i.test(cleanUrl)) {
      throw new Error('Enter a valid public channel or video URL');
    }
    const project = blankProject(uid('prj_'), cleanUrl, title);
    allProjects().unshift(project);
    touch(project);
    return { project: deepClone(project) };
  },

  async deleteProject(id: string): Promise<{ ok: boolean }> {
    await wait(200);
    const list = allProjects();
    const index = list.findIndex((item) => item.id === id);
    if (index === -1) throw new Error('Project not found');
    list.splice(index, 1);
    persist();
    return { ok: true };
  },

  async analyzeProject(id: string, url: string, context = ''): Promise<{ project: Project }> {
    const project = mustProject(id);
    const cleanUrl = String(url || project.reference?.url || '').trim();
    if (!cleanUrl) throw new Error('Paste a channel or video URL to analyze');
    if (!/^https?:\/\//i.test(cleanUrl) && !/^[\w.-]+\.[a-z]{2,}\//i.test(cleanUrl)) {
      throw new Error('Enter a valid public channel or video URL');
    }
    const normalizedUrl = /^https?:\/\//i.test(cleanUrl) ? cleanUrl : `https://${cleanUrl}`;
    const reference = describeReference(normalizedUrl, undefined, context);
    if (reference.platform === 'tiktok' && !reference.sampleId) {
      throw new Error('Description-based TikTok analysis needs the Live AI engine. The preview engine cannot analyze it accurately.');
    }
    await wait(contentDnaEngine.meta.latencyMs + trendDiscoveryEngine.meta.latencyMs);
    const dna = contentDnaEngine.run(reference);
    const ideas = trendDiscoveryEngine.run(dna);
    project.reference = reference;
    project.dna = dna;
    project.ideas = ideas;
    project.selectedIdeaId = null;
    project.title = `${reference.creator}: DNA study`;
    if (!project.character) project.edit = defaultEdit(project);
    invalidateBelowScript(project);
    project.script = null;
    project.stage = 'dna';
    markEngines(project, {
      dna: 'mock',
      ideas: 'mock',
      character: project.character?.name ? 'mock' : null,
      script: null,
      video: null,
      edit: null,
      export: null,
    });
    touch(project);
    return { project: deepClone(project) };
  },

  async selectIdea(id: string, payload: { ideaId?: string; customTopic?: string }): Promise<{ project: Project }> {
    const project = mustProject(id);
    if (!project.dna) throw new Error('Analyze a reference before choosing an idea');
    const customTopic = String(payload?.customTopic || '').trim();
    let idea;
    if (customTopic) {
      if (customTopic.length < 4) throw new Error('Describe your idea in a few more words');
      idea = trendDiscoveryEngine.custom(customTopic.slice(0, 160), project.dna);
      project.ideas = [...(project.ideas || []), idea];
    } else {
      const ideaId = String(payload?.ideaId || '');
      idea = (project.ideas || []).find((item) => item.id === ideaId);
      if (!idea) throw new Error('Choose a suggested idea or enter your own topic');
    }
    await wait(trendDiscoveryEngine.meta.latencyMs);
    project.selectedIdeaId = idea.id;
    project.title = idea.title;
    project.script = null;
    markEngines(project, { ideas: 'mock', script: null, video: null, edit: null, export: null });
    invalidateBelowScript(project);
    project.stage = 'ideas';
    touch(project);
    return { project: deepClone(project) };
  },

  async uploadCharacterImage(id: string, file: File): Promise<{ project: Project; character: Character }> {
    const project = mustProject(id);
    if (!file) throw new Error('Choose an image to upload');
    if (!/^image\//i.test(file.type)) throw new Error('Please upload a PNG, JPG or WebP image');
    if (file.size > 14 * 1024 * 1024) throw new Error('That image is larger than 14 MB. Try a smaller file.');
    const imageUrl = await fileToPortrait(file);
    await loadMockImage(imageUrl);
    await wait(320);
    project.character = {
      ...(project.character || {}),
      presetId: null,
      imageFile: 'character.jpg',
      imageUrl,
      updatedAt: nowIso(),
    } as Character;
    touch(project);
    return { project: deepClone(project), character: deepClone(project.character) };
  },

  async saveCharacter(id: string, character: Character): Promise<{ project: Project }> {
    const project = mustProject(id);
    if (!project.dna) throw new Error('Analyze a reference first');
    const body = character || ({} as Character);
    const name = String(body.name || '').trim().slice(0, 60);
    if (name.length < 2) throw new Error('Give your character a name');
    const preset = body.presetId ? CHARACTER_PRESETS.find((item) => item.id === body.presetId) : null;
    const existing: Partial<Character> = project.character || {};
    const voice = VOICES.find((v) => v.id === body.voiceId) || VOICES.find((v) => v.id === preset?.voiceId) || VOICES[1];

    let image: Partial<Character>;
    if (preset) {
      image = { presetId: preset.id, imageFile: null, imageUrl: preset.imageUrl, palette: preset.palette };
    } else if (existing.imageUrl) {
      image = { presetId: null, imageFile: existing.imageFile || 'character.jpg', imageUrl: existing.imageUrl, palette: existing.palette || [] };
    } else {
      throw new Error('Choose a preset or upload a character image');
    }

    const accent = /^#[0-9a-fA-F]{6}$/.test(body.accent || '')
      ? String(body.accent).toUpperCase()
      : preset?.accent || existing.accent || project.dna.palette?.[0] || '#D8FF5F';
    const traits = Array.isArray(body.traits)
      ? body.traits.filter((t) => typeof t === 'string' && t.trim()).map((t) => t.trim().slice(0, 24)).slice(0, 6)
      : preset?.traits || existing.traits || [];

    if (image.imageUrl) await loadMockImage(image.imageUrl);
    await wait(characterConsistencyEngine.meta.latencyMs);

    const locked = {
      ...existing,
      name,
      role: String(body.role || preset?.role || 'On-camera AI host').trim().slice(0, 100),
      description: String(body.description ?? preset?.description ?? '').trim().slice(0, 600),
      style: String(body.style ?? preset?.style ?? '').trim().slice(0, 200),
      wardrobe: String(body.wardrobe ?? preset?.wardrobe ?? '').trim().slice(0, 240),
      expression: String(body.expression || preset?.expression || 'Grounded').trim().slice(0, 32),
      pose: String(body.pose || preset?.pose || 'Direct to camera').trim().slice(0, 40),
      framing: String(body.framing || preset?.framing || 'Medium close-up').trim().slice(0, 40),
      voiceId: voice.id,
      accent,
      traits,
      ...image,
      updatedAt: nowIso(),
    } as Character;
    const lock = characterConsistencyEngine.lock(locked);
    project.character = { ...locked, id: existing.id || `chr_${lock.fingerprint.toLowerCase()}` };

    project.edit = defaultEdit(project);
    project.edit.settings.voiceId = voice.id;
    project.script = null;
    markEngines(project, { character: 'mock', script: null, video: null, edit: null, export: null });
    invalidateBelowScript(project);
    project.stage = 'character';
    touch(project);
    return { project: deepClone(project) };
  },

  async generateScript(id: string, instruction = ''): Promise<{ project: Project }> {
    const project = mustProject(id);
    if (!project.dna) throw new Error('Analyze a reference first');
    const idea = (project.ideas || []).find((item) => item.id === project.selectedIdeaId);
    if (!idea) throw new Error('Select a content idea first');
    if (!project.character?.name) throw new Error('Choose or create a character first');
    const clean = String(instruction || '').trim().slice(0, 500);
    await wait(aiDirectorEngine.meta.latencyMs);
    const script = aiDirectorEngine.run(project, { instruction: clean });
    script.instruction = clean;
    project.script = script;
    project.title = script.title;
    invalidateBelowScript(project);
    project.stage = 'script';
    markEngines(project, { script: 'mock', video: null, edit: null, export: null });
    touch(project);
    return { project: deepClone(project) };
  },

  async updateScript(id: string, script: Script): Promise<{ project: Project }> {
    const project = mustProject(id);
    await wait(220);
    project.script = sanitizeScript(script, project);
    invalidateBelowScript(project);
    project.stage = 'script';
    touch(project);
    return { project: deepClone(project) };
  },

  async startProduction(id: string): Promise<{ project: Project }> {
    const project = mustProject(id);
    if (!project.script?.scenes?.length) throw new Error('Generate a storyboard first');
    if (!project.character?.name) throw new Error('Choose a character first');
    await wait(aiVideoGenerationEngine.meta.latencyMs);
    project.production = aiVideoGenerationEngine.run(project);
    project.edit = defaultEdit(project);
    project.exports = [];
    markEngines(project, { video: 'mock', edit: null, export: null });
    project.stage = 'production';
    touch(project);
    return { project: deepClone(project) };
  },

  async renderDraft(id: string, settings: EditSettings): Promise<{ job: Job }> {
    const project = mustProject(id);
    if (!project.script?.scenes?.length) throw new Error('Generate a storyboard first');
    if (!project.character?.name) throw new Error('Choose a character first');
    const merged: EditSettings = { ...defaultEdit(project).settings, ...(settings || {}) };
    await wait(180);
    const job = createJob('draft', project.id, autoVideoEditingEngine.meta.latencyMs, DRAFT_PHASES, () => {
      const fresh = mustProject(id);
      fresh.edit = autoVideoEditingEngine.render(fresh, merged);
      fresh.exports = [];
      markEngines(fresh, { edit: 'mock', export: null });
      fresh.stage = 'edit';
      touch(fresh);
      const { previewUrl, duration, width, height } = fresh.edit;
      return { previewUrl, duration, width, height, settings: merged };
    });
    return { job: advanceJob(job) };
  },

  async createExport(
    id: string,
    payload: { presetId: string; aspect: string; resolution: string }
  ): Promise<{ job: Job; exportId: string }> {
    const project = mustProject(id);
    if (!project.script?.scenes?.length) throw new Error('Generate a storyboard first');
    if (!project.character?.name) throw new Error('Choose a character first');
    const { preset, aspect, resolution } = platformOptimizationEngine.resolve(payload);
    const record = platformOptimizationEngine.createRecord(project, preset.id, aspect, resolution, nowIso(), 'rendering');
    project.exports = [...(project.exports || []), record];
    persist();
    await wait(200);

    const job = createJob(
      'export',
      project.id,
      platformOptimizationEngine.meta.latencyMs + (resolution === '4K' ? 1800 : 0),
      EXPORT_PHASES,
      () => {
        const fresh = mustProject(id);
        const target = (fresh.exports || []).find((item) => item.id === record.id);
        if (target) {
          Object.assign(target, platformOptimizationEngine.complete(fresh, target));
          markEngines(fresh, { export: 'mock' });
          fresh.stage = 'export';
          touch(fresh);
        }
        return {
          exportId: record.id,
          url: target?.url,
          fileName: target?.fileName,
          size: target?.size,
          duration: target?.duration,
          width: record.width,
          height: record.height,
          aspect,
          resolution,
          platform: preset.platform,
        };
      }
    );
    return { job: advanceJob(job), exportId: record.id };
  },

  async getJob(jobId: string): Promise<{ job: Job }> {
    tickJobs();
    await wait(30);
    const job = jobs.get(jobId);
    if (!job) throw new Error('Job not found. It may have expired after a reload.');
    return { job: advanceJob(job) };
  },
};

/** Reset the mock workspace back to the seeded demo projects. */
export function resetMockWorkspace() {
  state = freshState();
  jobs.clear();
  persist();
}

export const MOCK_GENERATION_MS = {
  analysis: contentDnaEngine.meta.latencyMs + trendDiscoveryEngine.meta.latencyMs,
  script: aiDirectorEngine.meta.latencyMs,
  production: aiVideoGenerationEngine.meta.latencyMs,
  draft: autoVideoEditingEngine.meta.latencyMs,
  export: platformOptimizationEngine.meta.latencyMs,
};
