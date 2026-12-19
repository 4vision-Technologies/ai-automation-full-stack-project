import type { StepKey } from '../../types';

/**
 * Contract shared by the seven core AI engines.
 *
 * Each engine is an independent module with its own metadata and entry point.
 * In mockup mode every engine runs in-browser; in production each one maps to
 * its own model provider / service without touching the others.
 */

export type EngineId =
  | 'content-dna'
  | 'trend-discovery'
  | 'character-consistency'
  | 'ai-director'
  | 'ai-video-generation'
  | 'auto-video-editing'
  | 'platform-optimization';

export interface EngineMeta {
  id: EngineId;
  order: number;
  name: string;
  shortName: string;
  /** Primary studio step this engine powers. */
  step: StepKey;
  stepLabel: string;
  tagline: string;
  description: string;
  inputs: string[];
  outputs: string[];
  capabilities: string[];
  /** Simulated run time used by the mock layer. */
  latencyMs: number;
}

export type EngineSlot = 'dna' | 'ideas' | 'character' | 'script' | 'video' | 'edit' | 'export';

export const ENGINE_SLOTS: EngineSlot[] = ['dna', 'ideas', 'character', 'script', 'video', 'edit', 'export'];
