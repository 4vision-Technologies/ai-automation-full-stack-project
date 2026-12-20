import type { ExportPreset, ExportRecord, Project } from '../../types';
import { uid } from '../engine';
import { EXPORT_PRESETS } from '../presets';
import type { EngineMeta } from './types';

/**
 * 07 — Platform Optimization Engine
 * Prepares platform-specific export formats and resolutions.
 */

const meta: EngineMeta = {
  id: 'platform-optimization',
  order: 7,
  name: 'Platform Optimization Engine',
  shortName: 'Platform Optimization',
  step: 'export',
  stepLabel: 'Multi-Platform Export',
  tagline: 'Prepares platform-specific export formats and resolutions.',
  description:
    'Reframes the finished edit for each destination: 9:16 for TikTok and Reels, 16:9 for YouTube, and 1:1 for feed posts. Exports support 720p, 1080p or 4K.',
  inputs: ['Edited draft', 'Target platform preset'],
  outputs: ['Platform-ready MP4', 'Aspect & resolution variant', 'Export metadata'],
  capabilities: ['Aspect reframing', 'Resolution scaling', 'Platform presets', 'Packaging & metadata'],
  latencyMs: 4400,
};

const ASPECTS = ['9:16', '16:9', '1:1'];
const RESOLUTIONS = ['720p', '1080p', '4K'];

export interface ExportTarget {
  preset: ExportPreset;
  aspect: string;
  resolution: string;
}

export function resolveTarget(
  payload: { presetId?: string; aspect?: string; resolution?: string } = {}
): ExportTarget {
  const preset = EXPORT_PRESETS.find((item) => item.id === payload?.presetId) || EXPORT_PRESETS[1];
  const aspect = ASPECTS.includes(String(payload?.aspect)) ? String(payload.aspect) : preset.aspect;
  const resolution = RESOLUTIONS.includes(String(payload?.resolution))
    ? String(payload.resolution)
    : preset.resolution;
  return { preset, aspect, resolution };
}

function aspectDims(aspect: string, resolution: string) {
  const base =
    aspect === '16:9' ? { w: 1920, h: 1080 } : aspect === '1:1' ? { w: 1080, h: 1080 } : { w: 1080, h: 1920 };
  const factor = resolution === '4K' ? 2 : resolution === '720p' ? 2 / 3 : 1;
  const even = (value: number) => Math.round((value * factor) / 2) * 2;
  return { width: even(base.w), height: even(base.h) };
}

function estimateExportSize(duration: number, resolution: string) {
  const factor = resolution === '4K' ? 3.4 : resolution === '720p' ? 0.55 : 1;
  return Math.round(Math.max(1, duration) * 820_000 * factor);
}

export function createExportRecord(
  project: Pick<Project, 'id' | 'edit' | 'script'>,
  presetId: string,
  aspect: string,
  resolution: string,
  createdAt: string,
  status: ExportRecord['status'] = 'rendering'
): ExportRecord {
  const preset = EXPORT_PRESETS.find((item) => item.id === presetId) || EXPORT_PRESETS[1];
  const dims = aspectDims(aspect, resolution);
  const duration = project.edit?.duration || project.script?.totalDuration || 0;
  const ready = status === 'ready';
  return {
    id: uid('exp_'),
    presetId: preset.id,
    platform: preset.platform,
    format: preset.format,
    label: preset.platform,
    aspect,
    resolution,
    width: dims.width,
    height: dims.height,
    status,
    url: ready ? `mock://export/${project.id}/${preset.id}-${aspect}-${resolution}` : null,
    fileName: ready
      ? `4vision-technologies-${project.id}-${preset.id}-${aspect.replace(':', 'x')}-${resolution}.mp4`
      : null,
    size: ready ? estimateExportSize(duration, resolution) : 0,
    duration: ready ? duration : 0,
    createdAt,
    completedAt: ready ? createdAt : undefined,
  };
}

export function completeExportRecord(
  project: Pick<Project, 'id' | 'edit' | 'script'>,
  record: ExportRecord
): ExportRecord {
  const duration = project.edit?.duration || project.script?.totalDuration || 0;
  return {
    ...record,
    status: 'ready',
    url: `mock://export/${project.id}/${record.id}`,
    fileName: `4vision-technologies-${project.id}-${record.presetId}-${record.aspect.replace(':', 'x')}-${record.resolution}.mp4`,
    size: estimateExportSize(duration, record.resolution),
    duration,
    completedAt: new Date().toISOString(),
  };
}

export const platformOptimizationEngine = {
  meta,
  resolve: resolveTarget,
  createRecord: createExportRecord,
  complete: completeExportRecord,
};
