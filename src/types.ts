export type StepKey =
  | 'reference'
  | 'dna'
  | 'ideas'
  | 'character'
  | 'script'
  | 'production'
  | 'edit'
  | 'export';

export interface PlatformInfo {
  label: string;
  color: string;
}

export interface Background {
  id: string;
  name: string;
  file: string;
  keywords: string[];
  palette: string[];
}

export interface Voice {
  id: string;
  name: string;
  locale: string;
  tone: string;
  rate: number;
}

export interface CharacterPreset {
  id: string;
  name: string;
  role: string;
  description: string;
  imageUrl: string;
  presetId: string;
  voiceId: string;
  style: string;
  wardrobe: string;
  expression: string;
  pose: string;
  framing: string;
  traits: string[];
  accent: string;
  palette: string[];
}

export interface Sample {
  id: string;
  url: string;
  platform: string;
  creator: string;
  label: string;
  theme: string;
  meta: string;
}

export interface ExportPreset {
  id: string;
  platform: string;
  format: string;
  aspect: string;
  resolution: string;
  width: number;
  height: number;
  note: string;
}

export interface AppConfig {
  characters: CharacterPreset[];
  voices: Voice[];
  backgrounds: Background[];
  samples: Sample[];
  exportPresets: ExportPreset[];
  platforms: Record<string, PlatformInfo>;
  health: {
    ok: boolean;
    mode: 'ai' | 'demo' | 'mock';
    llm: { configured: boolean; model: string; baseUrl: string };
    media: {
      ffmpeg: boolean;
      ffprobe: boolean;
      tts: boolean;
      aiVideo: boolean;
      videoProvider: 'kling' | 'meta';
      videoModel: string;
      elevenLabs: boolean;
      voiceMap: boolean;
      lipsync: boolean;
    };
  };
}

export interface Reference {
  url: string;
  platform: string;
  platformLabel?: string;
  creator: string;
  title?: string;
  context?: string;
  sampleId?: string | null;
  meta?: string;
  analyzedAt?: string;
}

export interface DnaMetric {
  label: string;
  value: number;
  note: string;
}

export interface Dna {
  theme: string;
  niche: string;
  subNiche: string;
  summary: string;
  audience: {
    primary: string;
    ageRange: string;
    motivators: string[];
    watchingFor: string;
  };
  score: number;
  metrics: DnaMetric[];
  toneWords: string[];
  palette: string[];
  pillars: { title: string; share: number; description: string }[];
  hooks: { name: string; pattern: string; example: string; why: string }[];
  structure: { label: string; range: string; purpose: string }[];
  editing: {
    pace: string;
    visuals: string;
    typography: string;
    transitions: string;
    color: string;
    sound: string;
    thumbnail: string;
  };
  viralFactors: { title: string; detail: string }[];
  opportunities: { title: string; detail: string; signal: string }[];
  recommendedBgKeys: string[];
  engine: 'demo' | 'ai' | string;
}

export interface Idea {
  id: string;
  title: string;
  angle: string;
  hook: string;
  tension: string;
  insight: string;
  proof: string;
  shift: string;
  cta: string;
  onScreen: string[];
  bgs: string[];
  format: string;
  duration: string;
  potential: number;
  whyNow: string;
  tags: string[];
  source?: string;
}

export interface Character {
  id?: string;
  name: string;
  role?: string;
  description?: string;
  style?: string;
  wardrobe?: string;
  expression?: string;
  pose?: string;
  framing?: string;
  voiceId?: string;
  traits?: string[];
  accent?: string;
  palette?: string[];
  presetId?: string | null;
  imageFile?: string | null;
  imageUrl?: string;
  updatedAt?: string;
}

export interface CharacterSuggestion {
  kind: 'human' | 'animal';
  species: string;
  presetId: string | null;
  name: string;
  role: string;
  description: string;
  style: string;
  wardrobe: string;
  expression: string;
  pose: string;
  framing: string;
  voiceId: string;
  traits: string[];
  accent: string;
  reason: string;
  imagePrompt: string;
}

export interface Scene {
  id: string;
  index: number;
  label: string;
  title: string;
  onScreenText: string;
  vo: string;
  dialogue?: string;
  dialogueVoiceId?: string;
  visual: string;
  action: string;
  camera: string;
  bgKey: string;
  duration: number;
  transition: string;
  expression: string;
  pose: string;
  sfx: string;
  motion: 'in' | 'out' | 'pan-left' | 'pan-right';
}

export interface Script {
  id: string;
  title: string;
  hook: string;
  cta: string;
  angle?: string;
  totalDuration: number;
  scenes: Scene[];
  engine: string;
  generatedAt: string;
  editedAt?: string;
  instruction?: string;
}

export interface ProductionFrame {
  sceneId: string;
  index: number;
  fileName: string;
  url: string;
  status: string;
}

export interface GeneratedMediaAsset {
  sceneId: string;
  url: string;
  duration: number;
  provider?: string;
  lipSynced?: boolean;
  voiceId?: string;
}

export interface Production {
  status: string;
  frames: ProductionFrame[];
  generatedAt: string | null;
  videoScenes?: GeneratedMediaAsset[];
  audioScenes?: GeneratedMediaAsset[];
  width?: number;
  height?: number;
}

export interface EditSettings {
  voiceId: string;
  music: 'cinematic' | 'lofi' | 'uplift' | 'ambient' | 'none' | string;
  musicVolume: number;
  captions: boolean;
  captionStyle: 'bold' | 'clean' | string;
  pacing: 'relaxed' | 'balanced' | 'punchy' | string;
  colorGrade: 'warm' | 'teal' | 'noir' | 'vivid' | string;
  motion: 'dynamic' | 'subtle' | string;
}

export interface EditState {
  status: string;
  settings: EditSettings;
  previewUrl: string | null;
  renderedAt: string | null;
  duration: number;
  width: number;
  height: number;
}

export interface FlowMerge {
  previewUrl: string;
  duration: number;
  width: number;
  height: number;
  clipCount: number;
  createdAt: string;
}

export interface ExportRecord {
  id: string;
  presetId: string;
  platform: string;
  format: string;
  label: string;
  aspect: string;
  resolution: string;
  width: number;
  height: number;
  status: 'rendering' | 'ready' | 'error' | string;
  url: string | null;
  fileName: string | null;
  size: number;
  duration: number;
  error?: string;
  createdAt: string;
  completedAt?: string;
}

export interface Project {
  id: string;
  title: string;
  createdAt: string;
  updatedAt: string;
  rev: number;
  stage: StepKey;
  reference: Reference;
  dna: Dna | null;
  ideas: Idea[];
  selectedIdeaId: string | null;
  character: Character | null;
  script: Script | null;
  production: Production;
  edit: EditState;
  flowMerge?: FlowMerge | null;
  exports: ExportRecord[];
  meta: { engines: Record<string, string | null> };
}

export interface ProjectSummary {
  id: string;
  title: string;
  stage: StepKey;
  nextStep: StepKey;
  updatedAt: string;
  createdAt: string;
  rev: number;
  reference: { creator: string; platform: string; url: string };
  niche: string | null;
  theme: string | null;
  palette: string[] | null;
  score: number | null;
  characterName: string | null;
  characterImage: string | null;
  sceneCount: number;
  duration: number;
  hasDraft: boolean;
  draftUrl: string | null;
  exportCount: number;
  latestExport: ExportRecord | null;
  engines: Record<string, string | null>;
  titleIdea: string | null;
}

export interface ProjectStats {
  projects: number;
  scenes: number;
  exports: number;
  avgScore: number;
  totalSeconds: number;
}

export interface Job {
  id: string;
  kind: 'draft' | 'export' | string;
  projectId: string;
  status: 'running' | 'done' | 'error';
  progress: number;
  message: string;
  result: Record<string, unknown> | null;
  error: string | null;
  createdAt: string;
}
