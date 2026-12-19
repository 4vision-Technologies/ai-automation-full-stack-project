import type { StepKey } from '../../types';
import { aiDirectorEngine } from './aiDirector';
import { aiVideoGenerationEngine } from './aiVideoGeneration';
import { autoVideoEditingEngine } from './autoVideoEditing';
import { characterConsistencyEngine } from './characterConsistency';
import { contentDnaEngine } from './contentDna';
import { platformOptimizationEngine } from './platformOptimization';
import { trendDiscoveryEngine } from './trendDiscovery';
import type { EngineMeta } from './types';

export * from './types';
export { contentDnaEngine, generateDNA } from './contentDna';
export { trendDiscoveryEngine, generateIdeas, customIdea } from './trendDiscovery';
export { characterConsistencyEngine, lockCharacter } from './characterConsistency';
export type { CharacterLock } from './characterConsistency';
export { aiDirectorEngine, generateScript } from './aiDirector';
export { aiVideoGenerationEngine, generateProduction } from './aiVideoGeneration';
export { autoVideoEditingEngine, renderDraftEdit } from './autoVideoEditing';
export { platformOptimizationEngine, createExportRecord, completeExportRecord, resolveTarget } from './platformOptimization';
export type { ExportTarget } from './platformOptimization';

/** The seven core engines, in pipeline order. */
export const ENGINE_LIST = [
  contentDnaEngine,
  trendDiscoveryEngine,
  characterConsistencyEngine,
  aiDirectorEngine,
  aiVideoGenerationEngine,
  autoVideoEditingEngine,
  platformOptimizationEngine,
] as const;

export const ENGINE_META: EngineMeta[] = ENGINE_LIST.map((engine) => engine.meta);

const ENGINE_FOR_STEP: Record<StepKey, EngineMeta> = {
  reference: contentDnaEngine.meta,
  dna: contentDnaEngine.meta,
  ideas: trendDiscoveryEngine.meta,
  character: characterConsistencyEngine.meta,
  script: aiDirectorEngine.meta,
  production: aiVideoGenerationEngine.meta,
  edit: autoVideoEditingEngine.meta,
  export: platformOptimizationEngine.meta,
};

/** The engine that powers a studio step (reference intake chains into Content DNA). */
export function engineForStep(step: string): EngineMeta | null {
  return ENGINE_FOR_STEP[step as StepKey] || null;
}

/** Engines involved when a reference URL is analyzed. */
export const ANALYSIS_CHAIN: EngineMeta[] = [contentDnaEngine.meta, trendDiscoveryEngine.meta];
