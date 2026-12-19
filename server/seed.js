import { CHARACTER_PRESETS, SAMPLES } from './presets.js';
import { describeReference, generateDNA, generateIdeas, generateScript } from './demo-engine.js';
import { createProject, listProjects, saveProject } from './store.js';
import { deepClone } from './utils.js';

export async function seedIfEmpty() {
  const existing = await listProjects();
  if (existing.length > 0) return;

  const dnaProject = await createProject({ url: SAMPLES[0].url, title: 'The Stoic Edge — DNA study' });
  dnaProject.reference = describeReference(SAMPLES[0].url);
  dnaProject.dna = generateDNA(dnaProject.reference);
  dnaProject.ideas = generateIdeas(dnaProject.dna);
  dnaProject.stage = 'dna';
  dnaProject.meta = { engines: { dna: 'demo', ideas: 'demo' } };
  await saveProject(dnaProject);

  const financeSample = SAMPLES[1];
  const scriptProject = await createProject({ url: financeSample.url, title: 'Your first paycheck has a 72-hour window' });
  scriptProject.reference = describeReference(financeSample.url);
  scriptProject.dna = generateDNA(scriptProject.reference);
  scriptProject.ideas = generateIdeas(scriptProject.dna);
  scriptProject.selectedIdeaId = scriptProject.ideas[0].id;
  scriptProject.character = deepClone(CHARACTER_PRESETS[1]);
  scriptProject.character.updatedAt = new Date().toISOString();
  scriptProject.edit.settings.voiceId = scriptProject.character.voiceId;
  scriptProject.script = generateScript(scriptProject, { instruction: '' });
  scriptProject.title = scriptProject.script.title;
  scriptProject.stage = 'script';
  scriptProject.meta = { engines: { dna: 'demo', ideas: 'demo', script: 'demo' } };
  await saveProject(scriptProject);
}
