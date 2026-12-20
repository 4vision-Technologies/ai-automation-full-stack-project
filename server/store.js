import fs from 'node:fs/promises';
import path from 'node:path';
import { uid } from './utils.js';

const DATA_DIR = path.resolve(process.env.DATA_DIR || './data');
const PROJECTS_DIR = path.join(DATA_DIR, 'projects');

export function dataDir(...parts) {
  return path.join(DATA_DIR, ...parts);
}

export function projectDir(id) {
  return path.join(PROJECTS_DIR, id);
}

export function projectFile(id, ...parts) {
  return path.join(projectDir(id), ...parts);
}

export function projectUrl(id, ...parts) {
  return `/files/projects/${id}/${parts.join('/')}`;
}

export async function initStore() {
  await fs.mkdir(PROJECTS_DIR, { recursive: true });
}

async function readJson(file) {
  try {
    const raw = await fs.readFile(file, 'utf8');
    return JSON.parse(raw);
  } catch {
    return null;
  }
}

async function writeJsonAtomic(file, data) {
  const tmp = `${file}.${process.pid}.tmp`;
  await fs.writeFile(tmp, JSON.stringify(data, null, 2), 'utf8');
  await fs.rename(tmp, file);
}

export async function getProject(id) {
  if (!/^[a-zA-Z0-9_-]+$/.test(id || '')) return null;
  return readJson(projectFile(id, 'project.json'));
}

export async function saveProject(project) {
  project.updatedAt = new Date().toISOString();
  project.rev = (project.rev || 0) + 1;
  await fs.mkdir(projectDir(project.id), { recursive: true });
  await writeJsonAtomic(projectFile(project.id, 'project.json'), project);
  return project;
}

export async function listProjects() {
  await initStore();
  let entries = [];
  try {
    entries = await fs.readdir(PROJECTS_DIR, { withFileTypes: true });
  } catch {
    return [];
  }
  const projects = [];
  for (const entry of entries) {
    if (!entry.isDirectory()) continue;
    const project = await getProject(entry.name);
    if (project) projects.push(project);
  }
  return projects.sort((a, b) => String(b.updatedAt).localeCompare(String(a.updatedAt)));
}

export async function createProject({ url = '', title = '' } = {}) {
  const id = uid('prj_');
  const now = new Date().toISOString();
  const project = {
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
    flowMerge: null,
    exports: [],
    meta: { engines: {} },
  };
  await fs.mkdir(projectDir(id), { recursive: true });
  return saveProject(project);
}

export async function deleteProject(id) {
  const project = await getProject(id);
  if (!project) return false;
  await fs.rm(projectDir(id), { recursive: true, force: true });
  return true;
}

export async function removeArtifacts(id, names = []) {
  for (const name of names) {
    await fs.rm(projectFile(id, name), { recursive: true, force: true });
  }
}

export function summarizeProject(project) {
  const nextStep = nextRouteFor(project);
  return {
    id: project.id,
    title: project.title,
    stage: project.stage,
    nextStep,
    updatedAt: project.updatedAt,
    createdAt: project.createdAt,
    rev: project.rev,
    reference: {
      creator: project.reference?.creator,
      platform: project.reference?.platform,
      url: project.reference?.url,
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

export function nextRouteFor(project) {
  if (!project.dna) return 'reference';
  if (!project.selectedIdeaId) return 'ideas';
  if (!project.character?.name) return 'character';
  if (!project.script?.scenes?.length) return 'script';
  if (!project.production?.generatedAt) return 'production';
  if (!project.edit?.previewUrl) return 'edit';
  return 'export';
}

export async function projectStats() {
  const projects = await listProjects();
  const allScenes = projects.reduce((sum, p) => sum + (p.script?.scenes?.length || 0), 0);
  const exportsReady = projects.reduce((sum, p) => sum + (p.exports?.filter((e) => e.status === 'ready').length || 0), 0);
  const scored = projects.filter((p) => p.dna?.score);
  const avgScore = scored.length ? Math.round(scored.reduce((sum, p) => sum + p.dna.score, 0) / scored.length) : 0;
  const totalSeconds = projects.reduce((sum, p) => sum + (p.edit?.duration || 0), 0);
  return {
    projects: projects.length,
    scenes: allScenes,
    exports: exportsReady,
    avgScore,
    totalSeconds: Math.round(totalSeconds),
  };
}
