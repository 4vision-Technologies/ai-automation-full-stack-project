import type {
  AppConfig,
  Character,
  EditSettings,
  Job,
  Project,
  CharacterSuggestion,
  ProjectStats,
  ProjectSummary,
  Scene,
  Script,
} from './types';
import { mockCoverUrl, mockFrameUrl } from './mock/frames';
import { mockApi } from './mock/store';

/**
 * API boundary for the studio.
 *
 * - `mock` (default): every call is served by the in-browser mock data model
 *   in src/mock/ — no server, no keys, no FFmpeg required. This is the UI
 *   mockup mode.
 * - `live`: talks to the HTTP API (server/ today, the real backend later).
 *   Enable with VITE_API_MODE=live.
 */
export const API_MODE: 'mock' | 'live' = import.meta.env.VITE_API_MODE === 'live' ? 'live' : 'mock';
export const IS_MOCK = API_MODE === 'mock';

async function request<T>(path: string, options: RequestInit = {}): Promise<T> {
  const headers = new Headers(options.headers || {});
  if (options.body && !(options.body instanceof FormData) && !headers.has('Content-Type')) {
    headers.set('Content-Type', 'application/json');
  }
  let response: Response;
  try {
    response = await fetch(path, { ...options, headers });
  } catch {
    throw new Error('The studio service could not be reached. Your project is saved; check your connection and try again.');
  }
  const text = await response.text();
  let payload: unknown = null;
  try {
    payload = text ? JSON.parse(text) : null;
  } catch {
    payload = null;
  }
  if (!response.ok) {
    const body = payload && typeof payload === 'object' ? payload as Record<string, unknown> : null;
    const serverMessage = typeof body?.error === 'string' && body.error ? body.error : '';
    const fallbackMessage = response.status >= 500
      ? 'The studio could not complete this request. Your project is saved; please try again in a moment.'
      : 'The request could not be completed. Please check the information and try again.';
    const errorId = typeof body?.errorId === 'string' && body.errorId ? ` (Reference: ${body.errorId})` : '';
    throw new Error(`${serverMessage || fallbackMessage}${errorId}`);
  }
  return payload as T;
}

const liveApi = {
  getConfig: () => request<AppConfig>('/api/config'),
  listProjects: () => request<{ projects: ProjectSummary[]; stats: ProjectStats }>('/api/projects'),
  getProject: (id: string) => request<{ project: Project }>(`/api/projects/${id}`),
  createProject: (url: string, title = '') =>
    request<{ project: Project }>('/api/projects', {
      method: 'POST',
      body: JSON.stringify({ url, title }),
    }),
  deleteProject: (id: string) => request<{ ok: boolean }>(`/api/projects/${id}`, { method: 'DELETE' }),
  analyzeProject: (id: string, url: string, context = '') =>
    request<{ project: Project }>(`/api/projects/${id}/analyze`, {
      method: 'POST',
      body: JSON.stringify({ url, context }),
    }),
  selectIdea: (id: string, payload: { ideaId?: string; customTopic?: string }) =>
    request<{ project: Project }>(`/api/projects/${id}/ideas/select`, {
      method: 'POST',
      body: JSON.stringify(payload),
    }),
  uploadCharacterImage: (id: string, file: File) => {
    const form = new FormData();
    form.append('image', file);
    return request<{ project: Project; character: Character }>(`/api/projects/${id}/character/image`, {
      method: 'POST',
      body: form,
    });
  },
  saveCharacter: (id: string, character: Character) =>
    request<{ project: Project }>(`/api/projects/${id}/character`, {
      method: 'POST',
      body: JSON.stringify(character),
    }),
  generateScript: (id: string, instruction = '') =>
    request<{ project: Project }>(`/api/projects/${id}/script/generate`, {
      method: 'POST',
      body: JSON.stringify({ instruction }),
    }),
  updateScript: (id: string, script: Script) =>
    request<{ project: Project }>(`/api/projects/${id}/script`, {
      method: 'PATCH',
      body: JSON.stringify({ script }),
    }),
  startProduction: (id: string) =>
    request<{ project: Project }>(`/api/projects/${id}/production/start`, {
      method: 'POST',
      body: JSON.stringify({}),
    }),
  renderDraft: (id: string, settings: EditSettings) =>
    request<{ job: Job }>(`/api/projects/${id}/edit/render`, {
      method: 'POST',
      body: JSON.stringify({ settings }),
    }),
  createExport: (
    id: string,
    payload: { presetId: string; aspect: string; resolution: string }
  ) =>
    request<{ job: Job; exportId: string }>(`/api/projects/${id}/exports`, {
      method: 'POST',
      body: JSON.stringify(payload),
    }),
  getJob: (jobId: string) => request<{ job: Job }>(`/api/jobs/${jobId}`),
};

export const api = (IS_MOCK ? mockApi : liveApi) as typeof liveApi;

export async function mergeFlowClips(id: string, clips: File[]): Promise<{ project: Project }> {
  if (IS_MOCK) throw new Error('Switch the studio to Live API mode to merge Flow MP4 clips.');
  const form = new FormData();
  clips.forEach((clip) => form.append('clips', clip));
  return request<{ project: Project }>(`/api/projects/${id}/flow-clips/merge`, {
    method: 'POST',
    body: form,
  });
}

export async function suggestCharacter(id: string): Promise<{ suggestion: CharacterSuggestion }> {
  if (IS_MOCK) throw new Error('Switch the studio to Live API mode to get an AI character suggestion.');
  return request<{ suggestion: CharacterSuggestion }>(`/api/projects/${id}/character/suggest`, {
    method: 'POST',
    body: JSON.stringify({}),
  });
}

export interface FrameOptions {
  aspect?: string;
  w?: number;
  h?: number;
  captions?: boolean;
  grade?: string;
  totalScenes?: number;
}

export const frameUrl = (project: Project, scene: Scene, options: FrameOptions = {}) => {
  if (IS_MOCK) return mockFrameUrl(project, scene, options);
  const params = new URLSearchParams();
  params.set('aspect', options.aspect || '9:16');
  if (options.w) params.set('w', String(options.w));
  if (options.h) params.set('h', String(options.h));
  if (options.captions === false) params.set('captions', '0');
  params.set('v', String(project.rev));
  return `/api/projects/${project.id}/scenes/${scene.id}/frame.png?${params.toString()}`;
};

export const coverUrl = (project: ProjectSummary) => {
  if (IS_MOCK) return mockCoverUrl(project);
  return `/api/projects/${project.id}/cover.png?v=${project.rev}`;
};

export const sleep = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));

export async function pollJob(
  jobId: string,
  onUpdate?: (job: Job) => void,
  isCancelled?: () => boolean
): Promise<Job> {
  // AI video jobs can take several minutes; keep the long-running job observable.
  const maxAttempts = IS_MOCK ? 900 : 2400;
  for (let attempt = 0; attempt < maxAttempts; attempt += 1) {
    if (isCancelled?.()) throw new Error('cancelled');
    const { job } = await api.getJob(jobId);
    onUpdate?.(job);
    if (job.status === 'done') return job;
    if (job.status === 'error') throw new Error(job.error || 'Render failed');
    await sleep(IS_MOCK ? 220 : 3000);
  }
  throw new Error('Render is taking too long. Check the studio again in a moment.');
}

export const formatTime = (seconds = 0) => {
  const total = Math.max(0, Math.round(Number(seconds) || 0));
  const m = Math.floor(total / 60);
  const s = total % 60;
  return `${m}:${String(s).padStart(2, '0')}`;
};

export const formatBytes = (bytes = 0) => {
  if (!bytes) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB'];
  const idx = Math.min(units.length - 1, Math.floor(Math.log(bytes) / Math.log(1024)));
  const value = bytes / 1024 ** idx;
  return `${value >= 100 || idx === 0 ? Math.round(value) : value.toFixed(1)} ${units[idx]}`;
};

export const formatRelative = (iso?: string | null) => {
  if (!iso) return '';
  const date = new Date(iso);
  const diff = Date.now() - date.getTime();
  const mins = Math.floor(diff / 60000);
  if (mins < 1) return 'just now';
  if (mins < 60) return `${mins}m ago`;
  const hours = Math.floor(mins / 60);
  if (hours < 24) return `${hours}h ago`;
  const days = Math.floor(hours / 24);
  if (days < 7) return `${days}d ago`;
  return date.toLocaleDateString(undefined, { month: 'short', day: 'numeric' });
};

export const STEP_LABELS: { key: string; label: string; short: string }[] = [
  { key: 'reference', label: 'Reference URL', short: 'Reference' },
  { key: 'dna', label: 'Content DNA', short: 'DNA' },
  { key: 'ideas', label: 'Trend Discovery', short: 'Trends' },
  { key: 'character', label: 'AI Character', short: 'Character' },
  { key: 'script', label: 'Script & Storyboard', short: 'Script' },
  { key: 'production', label: 'Scene Generation', short: 'Scenes' },
  { key: 'edit', label: 'Auto Video Edit', short: 'Edit' },
  { key: 'export', label: 'Multi-Platform Export', short: 'Export' },
];

export const stepDone = (project: Project, step: string): boolean => {
  switch (step) {
    case 'reference':
      return Boolean(project.reference?.url && project.dna);
    case 'dna':
      return Boolean(project.dna);
    case 'ideas':
      return Boolean(project.selectedIdeaId);
    case 'character':
      return Boolean(project.character?.name);
    case 'script':
      return Boolean(project.script?.scenes?.length);
    case 'production':
      return Boolean(project.production?.generatedAt);
    case 'edit':
      return Boolean(project.edit?.previewUrl);
    case 'export':
      return Boolean(project.exports?.some((item) => item.status === 'ready'));
    default:
      return false;
  }
};

export const stepUnlocked = (project: Project, step: string): boolean => {
  switch (step) {
    case 'reference':
      return true;
    case 'dna':
      return Boolean(project.dna);
    case 'ideas':
      return Boolean(project.dna);
    case 'character':
      return Boolean(project.selectedIdeaId);
    case 'script':
      return Boolean(project.character?.name);
    case 'production':
      return Boolean(project.script?.scenes?.length);
    case 'edit':
      return Boolean(project.production?.generatedAt);
    case 'export':
      return Boolean(project.edit?.previewUrl);
    default:
      return false;
  }
};

export const nextStepFor = (project: Project): string => {
  if (!project.dna) return 'reference';
  if (!project.selectedIdeaId) return 'ideas';
  if (!project.character?.name) return 'character';
  if (!project.script?.scenes?.length) return 'script';
  if (!project.production?.generatedAt) return 'production';
  if (!project.edit?.previewUrl) return 'edit';
  return 'export';
};

export const resumeStepFor = (project: ProjectSummary): string => {
  if (!project.score) return 'reference';
  if (project.stage === 'dna') return 'ideas';
  if (!project.characterName) return 'character';
  if (!project.sceneCount) return 'script';
  if (!project.hasDraft) return project.stage === 'production' ? 'edit' : 'production';
  return 'export';
};
