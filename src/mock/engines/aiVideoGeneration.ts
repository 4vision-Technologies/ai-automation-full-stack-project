import type { Production, Project } from '../../types';
import type { EngineMeta } from './types';

/**
 * 05 — AI Video Generation Engine
 * Converts scene descriptions into video clips.
 */

const meta: EngineMeta = {
  id: 'ai-video-generation',
  order: 5,
  name: 'AI Video Generation Engine',
  shortName: 'AI Video Generation',
  step: 'production',
  stepLabel: 'Scene Generation',
  tagline: 'Converts scene descriptions into video clips.',
  description:
    'Renders every directed scene into its own clip: the locked character is composited onto the scene background with the requested expression, pose, camera angle and motion.',
  inputs: ['Storyboard scenes', 'Character identity lock'],
  outputs: ['Scene clips', 'Keyframes & thumbnails', 'Per-scene metadata'],
  capabilities: ['Text-to-video scenes', 'Character animation', 'Camera motion', 'Per-scene clips'],
  latencyMs: 1000,
};

export function generateProduction(project: Pick<Project, 'id' | 'script'>): Production {
  const frames = (project.script?.scenes || []).map((scene, i) => ({
    sceneId: scene.id,
    index: i + 1,
    fileName: `scene-${String(i + 1).padStart(2, '0')}.png`,
    url: `mock://frames/${project.id}/${scene.id}`,
    status: 'ready',
  }));
  return {
    status: 'ready',
    frames,
    generatedAt: new Date().toISOString(),
    width: 1080,
    height: 1920,
  };
}

export const aiVideoGenerationEngine = {
  meta,
  run: generateProduction,
};
