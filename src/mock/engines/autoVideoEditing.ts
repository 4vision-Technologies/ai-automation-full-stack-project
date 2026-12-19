import type { EditSettings, EditState, Project } from '../../types';
import type { EngineMeta } from './types';

/**
 * 06 — Automated Video Editing Engine
 * Combines scenes, voiceovers, effects, transitions and subtitles.
 */

const meta: EngineMeta = {
  id: 'auto-video-editing',
  order: 6,
  name: 'Automated Video Editing Engine',
  shortName: 'Automated Video Editing',
  step: 'edit',
  stepLabel: 'Auto Video Edit',
  tagline: 'Combines scenes, voiceovers, effects, transitions and subtitles.',
  description:
    'Assembles the scene clips into a finished cut — voiceover per scene, music bed, transitions, motion, colour grade, captions and titles — then encodes the draft.',
  inputs: ['Scene clips', 'Voice, music & caption settings'],
  outputs: ['Edited draft', 'Simulated preview', 'Encoded timeline'],
  capabilities: ['Voiceover & music mix', 'Transitions & effects', 'Captions & titles', 'Draft encoding'],
  latencyMs: 5200,
};

export function renderDraftEdit(project: Pick<Project, 'id' | 'script'>, settings: EditSettings): EditState {
  const duration = project.script?.totalDuration || 0;
  return {
    settings,
    status: 'ready',
    previewUrl: `mock://draft/${project.id}?v=${Date.now()}`,
    renderedAt: new Date().toISOString(),
    duration,
    width: 1080,
    height: 1920,
  };
}

export const autoVideoEditingEngine = {
  meta,
  render: renderDraftEdit,
};
