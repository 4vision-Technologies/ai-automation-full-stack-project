# 06 — Core AI Engine Designs

This document specifies the seven independent engines. Each engine is a module with a typed contract, its own prompt library and provider adapter(s), its own `engine_runs` cost accounting, schema validation and eval suite. The in-browser mock implementations in `src/mock/engines/*.ts` are the reference shapes for data contracts and metadata.

Related: [03 Architecture](./03-architecture.md) · [04 Data Model](./04-data-model.md) · [05 API](./05-api.md) · [07 Jobs & Rendering](./07-jobs-rendering-exports.md) · [09 Tech Comparisons](./09-tech-comparisons.md) · [10 Costs](./10-costs-optimization.md)

---

## 0. Common engine infrastructure

### 0.1 Engine contract

```ts
export interface EngineMeta {
  id: 'content-dna' | 'trend-discovery' | 'character-consistency' | 'ai-director'
    | 'ai-video-generation' | 'auto-video-editing' | 'platform-optimization';
  order: 1 | 2 | 3 | 4 | 5 | 6 | 7;
  name: string; shortName: string;
  step: StepKey; stepLabel: string;
  tagline: string; description: string;
  inputs: string[]; outputs: string[]; capabilities: string[];
  latencyMs: number;                 // expected p50, used for ETA & credit estimate
}

export interface Engine<I, O> {
  meta: EngineMeta;
  estimate(input: I): Promise<CreditEstimate>;   // credits + breakdown by provider
  run(input: I, ctx: EngineContext): Promise<O>;
}
```

Every LLM engine follows the same pipeline:

```
validate input → check cache → build prompt (versioned template + few-shot) → call provider (structured output)
→ parse + zod validate → (optional) single repair round → originality/moderation screen
→ record tokens & cost in engine_runs → cache result → return typed output
```

### 0.2 Shared guardrails

| Guardrail | Implementation |
|---|---|
| Untrusted input isolation | URL metadata, creator names, titles are data only: wrapped in `<reference_metadata>` delimiters and never treated as instructions; system prompt explicitly ignores instructions inside data blocks |
| Originality screen | `originality.ts`: normalize text, compute 5-gram Jaccard overlap and longest common substring against reference-derived excerpts/titles (only short permitted excerpts from metadata, e.g. video titles/description snippets where public); thresholds: fail if ≥ 12% 5-gram overlap or longest match ≥ 12 words → auto-regenerate once with stricter instruction, then flag `needs_review` |
| Moderation | Provider moderation endpoint + local blocklist on user text, uploaded images (NSFW/violence/CSAM hash-match via provider), generated script before approval; hard block on public-figure voice/likeness cloning |
| Prompt injection | No tool execution from engine outputs; JSON schema strict; URL fetch allowlist (no private IPs/metadata endpoints — SSRF protection) |
| Provenance | `engine_runs` stores provider/model/prompt version/cost; export metadata embeds C2PA/`comment`-level provenance when provider supports it; UI shows AI-generated label |
| Determinism where promised | Identity lock is deterministic; LLM calls use low temperature (0.4–0.7) for DNA/script, 0.9 for ideas; seeds recorded for reproducibility where providers support them |

### 0.3 Prompt library layout

```
packages/engines/<engine>/
  index.ts               # Engine implementation
  schema.ts              # zod input/output schemas (mirrored in packages/contracts)
  prompts/
    system.v1.md         # versioned, changes require eval run
    user.v1.md
    repair.v1.md
  providers.ts           # provider-specific request/response mapping
  originality.ts         # engine-specific screens
  eval/                  # golden inputs + expected rubric checks
```

### 0.4 Provider adapter interfaces (examples)

```ts
// LLM adapter
interface LlmProvider {
  id: 'anthropic' | 'openai' | 'google';
  complete<T>(req: {
    model: string; system: string; messages: Message[]; schema: JsonSchema;
    maxTokens: number; temperature: number; signal: AbortSignal;
  }): Promise<{ data: T; usage: { inputTokens: number; outputTokens: number }; model: string; raw?: unknown }>;
}

// Image adapter
interface ImageProvider {
  id: string;
  generate(req: {
    prompt: string; aspect: string; referenceImages?: { url: string; role: 'character' | 'style' }[];
    quality: 'draft' | 'standard' | 'premium'; signal: AbortSignal;
  }): Promise<{ images: { bytes?: Buffer; url?: string; width: number; height: number }[]; usage: { images: number }; model: string }>;
}

// Video adapter (image-to-video / text-to-video)
interface VideoProvider {
  id: string;
  maxClipSeconds: number;          // provider limit (e.g. 5, 8, 10)
  supportsCharacterRef: boolean;
  generate(req: {
    prompt: string; imageUrl?: string; referenceImages?: string[];
    durationSeconds: number; aspect: string; resolution: '720p' | '1080p';
    cameraMove?: string; signal: AbortSignal;
  }): Promise<{ videoUrl: string; width: number; height: number; durationSeconds: number; usage: { seconds: number }; model: string }>;
}
```

---

## 1. Engine 01 — Content DNA Engine

**Purpose:** Understand viral content patterns, storytelling, audience and creative strategies from a reference URL — without copying content.

| Aspect | Specification |
|---|---|
| Inputs | `ReferenceSource` (url, platform, source_method, metadata) + optional `refresh` flag |
| Outputs | `DnaReport` (validated, matches `Dna` in `src/types.ts`) + `confidence` + `sourceSummary` |
| Providers | LLM (primary Anthropic Claude, fallback OpenAI/Gemini); metadata fetchers per platform |
| Queue / job | `research` / `analysis.dna` |
| Cache | `sha256('content-dna' + normalizedUrl + metadataHash)` TTL 24h |
| Latency target | p50 ≤ 25s (including metadata fetch), p95 ≤ 45s |

### 1.1 Allowed reference data acquisition

| Platform | Allowed methods | Notes |
|---|---|---|
| YouTube | oEmbed endpoint, public page metadata via YouTube Data API v3 (when API key configured) for channel/video title, description, tags, stats; user-pasted public URL | **No** video/audio download, no transcript scraping of third-party content |
| TikTok | Official oEmbed resolves a public video ID; when clip content is unavailable, the app requires a user-pasted caption or short description and analyzes that text only | No automatic TikTok audio, video or transcript ingestion; never claim the clip was watched |
| Instagram / Facebook | Meta oEmbed (where app review permits) / public page OpenGraph metadata | Graph API requires app review + user token; degrade gracefully |
| Other | Public page metadata only; never fetch private/intranet hosts (SSRF allowlist) | Show `REFERENCE_NOT_PERMITTED` if platform blocks metadata |

`reference_sources.compliance = { media_downloaded: false, robots_respected: true, methods: [...] }`.

### 1.2 Analysis pipeline

```mermaid
flowchart LR
    A[Resolve & validate URL] --> B[Fetch permitted metadata]
    B --> C[Normalize signals<br/>title, creator, platform, description, public metrics]
    C --> D{Demo/Mock mode?}
    D -->|yes| E[mock contentDnaEngine.run]
    D -->|no| F[LLM: DNA structured extraction]
    F --> G[zod validate + schema repair]
    G --> H[Scoring rubric normalize]
    H --> I[Persist dna_reports + engine_run]
    E --> I
```

**Confidence rules:** `high` when channel/video metadata with description + public metrics available; `medium` when title/creator + platform only for a known sample-like profile; `low` when only URL-derived signals (creator handle, platform) are available. Confidence is shown in UI and modulates the DNA `score` caveat.

### 1.3 Output schema (JSON — mirrors existing `Dna` contract)

```jsonc
{
  "theme": "stoic|finance|food|creative|custom-key",
  "niche": "string", "subNiche": "string",
  "summary": "string (2-4 sentences, patterns only)",
  "audience": { "primary": "string", "ageRange": "string", "motivators": ["..."], "watchingFor": "string" },
  "score": 0, // 0..100 virality pattern-fit score (not a guarantee)
  "metrics": [ { "label": "Hook strength", "value": 0, "note": "string" } ],
  "toneWords": ["..."], "palette": ["#hex"], 
  "pillars": [ { "title": "string", "share": 0, "description": "string" } ],
  "hooks": [ { "name": "string", "pattern": "string", "example": "string (original example written by AI)", "why": "string" } ],
  "structure": [ { "label": "string", "range": "0-3s", "purpose": "string" } ],
  "editing": { "pace": "...", "visuals": "...", "typography": "...", "transitions": "...", "color": "...", "sound": "...", "thumbnail": "..." },
  "viralFactors": [ { "title": "...", "detail": "..." } ],
  "opportunities": [ { "title": "...", "detail": "...", "signal": "..." } ],
  "recommendedBgKeys": ["..."],
  "engine": "live"
}
```

**Scoring rubric (deterministic normalization after LLM):** weighted average of hook strength (25%), pacing (20%), retention architecture (20%), emotional pull (20%), visual polish (15%) — each 0–100 with one-line evidence; total = rounded weighted sum. UI must label it "Virality pattern fit — heuristic, not a guarantee".

**Prompt requirements:** system prompt instructs: analyze *patterns* only; never quote more than 6 consecutive words from reference; write **original** hook examples; do not infer private personal data; if metadata is insufficient, lower confidence and say so in `summary`.

**Cost controls:** single LLM call with structured output (~8–15k input, 2–4k output); no multi-pass unless schema repair needed; metadata fetch cached 24h.

---

## 2. Engine 02 — Trend Discovery Engine

**Purpose:** Identify trending topics and original content opportunities.

| Aspect | Specification |
|---|---|
| Inputs | `DnaReport`, optional `focus` keywords, region, platform, `count` (3–6), or `customTopic` |
| Outputs | `Idea[]` (matches `Idea` in `src/types.ts`), each with originality check |
| Providers | LLM (primary), optional trend-signal providers (search interest API, platform trend endpoints where authorized, licensed trend data) |
| Queue / job | `research` / `analysis.trends` (batch) or inline custom path |
| Cache | Trend snapshot per `(niche, region, platform)` 24h; idea generation cached per `(dnaHash, focus, count)` 6h |
| Latency target | p50 ≤ 15s, p95 ≤ 30s |

### 2.1 Pipeline

1. Load or build `trend_snapshots` for the niche: LLM-synthesized themes + any licensed/authorized trend signals (each with source + `asOf`). If no external trend API is configured, the snapshot is marked `source: "llm-synthesis"` and UI displays "AI-inferred trends — validate with platform tools".
2. Generate `count` ideas conditioned on DNA (audience, tone, pillars, hooks, structure, editing style, recommended backgrounds).
3. Score each idea: `potential` 0–100 = originality (25%) + hook strength (25%) + audience fit (20%) + trend-timing signal (15%) + production feasibility (15%); keep rationale in `whyNow`.
4. Originality screen; reject duplicates against existing project ideas (cosine similarity on title/angle > 0.9).
5. Persist `ideas` with `selected=false`.

### 2.2 Idea schema (mirrors existing `Idea`)

`id, title, angle, hook, tension, insight, proof, shift, cta, onScreen[6], bgs[6], format, duration, potential, whyNow, tags[], source: 'ai'|'custom'`.

**Custom topic path:** `customIdea(topic, dna)` — deterministic template expansion + LLM refinement; requires topic ≥ 4 chars; returns one idea with `source='custom'`, `potential` from the same rubric.

### 2.3 Guardrails
- No claim of guaranteed virality; `whyNow` must distinguish observed signals vs AI inference.
- No fabricated statistics: prompts forbid inventing specific metrics; trend signals must come from the snapshot with source attribution.
- Content ideas must be original: no "make a video like X's video" outputs; reference influence is limited to abstract structure.

---

## 3. Engine 03 — Character Consistency Engine

**Purpose:** Maintain the same character appearance across generated scenes.

| Aspect | Specification |
|---|---|
| Inputs | `CharacterDraft` (name, role, description, style, wardrobe, expression, pose, framing, accent, traits, voice) + reference pack `character_assets[]` (multi-angle) |
| Outputs | Persisted `characters` row with `identity_token`, `identity_seed`, `identity_fingerprint`, `consistency_rules`; optional generated turnaround assets |
| Providers | Deterministic core (no external call) + optional image provider for turnaround generation and reference cleanup |
| Queue / job | `content` / `character.lock` (fast, in-request allowed ≤ 2s) and `character.turnaround` (async, billed) |
| Latency target | Lock ≤ 500 ms (sync); turnaround ≤ 60s per angle |

### 3.1 Reference pack guidance (the "single image is not enough" rule)

| Kind | Recommended | Purpose |
|---|---|---|
| `front` (primary) | Required (preset or upload) | Anchor identity |
| `three_quarter` | Recommended | Depth cue for 3/4 shots |
| `side` | Recommended | Profile shots, turning motions |
| `back` | Optional | Walk-away/over-shoulder shots |
| `full_body` | Optional | Wide shots & wardrobe continuity |
| `expression` | Optional (2–4) | Smile/serious emphasis anchoring |

- Completeness score shown in UI: `1/3 recommended angles` badge, with explanation that a single image may drift on profile/over-shoulder shots (FR-CHR-02/03).
- Upload checks: single dominant face, min 512 px face region, sharp (Laplacian variance threshold), no heavy occlusion/sunglasses; warning (not hard block) with reason.
- **AI turnaround generation (P1):** generate missing `three_quarter`, `side`, `back` from the primary; mark `ai_generated=true, approved=false`; user must approve each before it joins the reference pack (FR-CHR-03).

### 3.2 Identity lock algorithm (deterministic)

```ts
identityPayload = [name, role, style, wardrobe, expression, pose, framing, accent, traits.join(','), anchor]
seed = FNV1a(identityPayload) % 1_000_000            // same approach as src/mock/engines/characterConsistency.ts
fingerprint = seed.toString(16).toUpperCase().padStart(5, '0')
token = `${slug(name)}-${fingerprint}`               // e.g. atlas-8F3A1
attributes = { role, framing, expression, wardrobe, palette: accent, anchor }
rules = [
  'Same facial identity in every scene',
  `Wardrobe and palette stay locked to ${accent}`,
  `Framing defaults to ${framing.toLowerCase()}`,
  'Reference anchor is composited into every generated frame'
]
```

The token + seed are stamped into every keyframe/clip generation request and `scene_renders.prompt_hash`, so identity changes invalidate dependent caches.

### 3.3 Scene prompt template (used by Engine 05)

```
[IDENTITY LOCK {token}]
Subject: {name}, {role}. {description}
Appearance & style: {style}. Wardrobe: {wardrobe}. Signature accent: {accent}.
Reference images: {primary ref role=facial identity; three_quarter/side/back refs role=appearance anchors}
Consistency rules: {rules.join('; ')}
Scene: {scene.visual}
Action: {scene.action} Expression: {scene.expression}. Pose: {scene.pose}. Framing: {scene.framing}.
Camera: {scene.camera}. Background: {background.name} — {background.description}.
Aspect {aspect}; keep subject inside platform safe area; no text, no logos, no watermarks.
Negative: face drift, extra fingers, duplicate person, deformed hands, brand logos, text artifacts.
```

### 3.4 Consistency verification (P1/P2)

- **P1 deterministic checks:** every `scene_render` records `identity_token`; all scenes in a production run must share the token (assertion in `production.build`).
- **P2 visual QA (async, non-blocking):** face-embedding cosine similarity between each generated keyframe and primary reference; score stored in `scene_renders.params.identityScore`; below threshold (e.g. 0.72) → UI "Identity check: low — consider retake" and excluded from auto-approval. No biometric identity database is built; embeddings live only in the asset's metadata and are purged with it.

### 3.5 Voice binding & consent
- Voices from catalogue (licensed TTS voices) need no consent; cloned voices require `voice_clone_consent=true` attestation recorded with timestamp, plus a blocklist/moderation screen prohibiting public figures and third parties (FR-CHR-08).

---

## 4. Engine 04 — AI Director Engine

**Purpose:** Create scripts, storyboards, scenes, camera angles and visual directions.

| Aspect | Specification |
|---|---|
| Inputs | `DnaReport`, selected `Idea`, `Character` + identity lock, `instruction` (≤ 500 chars), `sceneCount` (default 6, range 4–10) |
| Outputs | `Script` with `Scene[]` (matches `src/types.ts`), versioned; status `draft` until approved |
| Providers | LLM (primary), no image/video calls |
| Queue / job | `content` / `script.generate`; `script.scene` for single-scene regeneration |
| Cache | Not cached (creative); per-request usage recorded |
| Latency target | p50 ≤ 20s, p95 ≤ 45s for 6 scenes |

### 4.1 Structured output

```jsonc
{
  "title": "string ≤ 80 chars",
  "hook": "string", "cta": "string", "angle": "string",
  "scenes": [{
    "label": "Cold open | The tension | The reframe | The proof | The shift | The close",
    "onScreenText": "string ≤ 60 chars",
    "vo": "string (15-45 words, spoken)",
    "visual": "string (art-direction + background intent)",
    "action": "string (character action + expression + pose + framing)",
    "camera": "one of camera vocabulary",
    "bgKey": "catalog background id",
    "duration": 0.0,                  // 2.5–20; server recomputes estimate from VO
    "transition": "soft cut | whip pan | flash cut | match cut | fade | zoom punch",
    "expression": "string", "pose": "string",
    "sfx": "sub drop | riser | tape stop | soft impact | sparkle | chime",
    "motion": "in | out | pan-left | pan-right"
  }]
}
```

Server-side normalization (as in `sanitizeScript` in `src/mock/store.ts`): clamp durations, validate `bgKey` against catalogue, compute `totalDuration`, assign indexes, generate IDs. `estimateDuration(vo)` = `clamp(words / 2.45 + 1.55, 3.8, 9.5)` rounded to 0.1s; validated against target platform max (shorts ≤ 90s).

### 4.2 Story architecture prompt (default 6-beat short)

| Beat | Purpose | Typical duration |
|---|---|---|
| Cold open (hook) | Pattern interrupt + promise | 3–6s |
| The tension | Name the audience's pain/misconception | 6–9s |
| The reframe | Central insight | 6–9s |
| The proof | Evidence/story/example | 6–9s |
| The shift | Practical takeaway | 6–9s |
| The close (CTA) | Invitation to save/share/follow | 4–7s |

System prompt rules: write original copy; never reuse reference wording; voice matches `character` persona; clear spoken rhythm (short sentences); one idea per scene; on-screen text is a headline, not a transcript; no fabricated quotes/statistics unless user instruction supplies them; no copyrighted lyrics/slogans; no medical/financial guarantees; respect platform ad policies; safe-area friendly.

### 4.3 Regeneration modes

| Mode | Behavior |
|---|---|
| Whole script with instruction | Full regeneration with instruction appended; previous script archived (restorable) |
| Single scene (`script.scene`) | Regenerates one scene given neighbors' summaries + instruction; preserves IDs of other scenes; recomputes `content_hash` for that scene only |
| Deterministic "variation" | Optional `temperature` bump and a variation nudge derived from a hash (mirrors mock's offset behavior) |

**Approval gate:** `approve` stores `approved_by`, `approved_at`, and a `contentHash` over all scenes; `production.start` asserts `status='approved'` and matching hash.

---

## 5. Engine 05 — AI Video Generation Engine

**Purpose:** Convert scene descriptions into video clips (and the keyframes that anchor them).

| Aspect | Specification |
|---|---|
| Inputs | `Scene` (approved), `Character` + identity lock + reference assets, background assets, `mode` (`still_motion` default, `image_to_video`, `stock`), quality tier, aspect |
| Outputs | Per scene: keyframe `asset` (`keyframe`) and either a clip `asset` (`clip`) or a keyframe + motion params (`still_motion`); `scene_renders` row with provider/model/cost |
| Providers | Image provider (keyframes), video provider (image-to-video), optional licensed stock provider |
| Queues / jobs | `content` / `production.frames` (keyframes, fan-out per scene); `render` / `production.clip` (video clips); parent flow `production.build` |
| Cache | Key by `scene.content_hash + mode + quality + provider/model + refsHash`; reused across retakes and exports |
| Latency targets | Keyframe p50 ≤ 20s/scene; clip p50 ≤ 90s per 5s clip (provider dependent); still_motion clip = instant |

### 5.1 Mode strategy (cost & quality tiers)

| Mode | What it produces | Relative cost | When used |
|---|---|---|---|
| `still_motion` (default) | AI keyframe + FFmpeg zoompan/pan motion (5–10s) | Low (image only) | Free/Starter plans, all scenes unless overridden |
| `image_to_video` | 4–10s generated clip anchored on keyframe/character refs | High | Creator/Studio, hero scenes, or user-selected scenes |
| `stock` | Licensed stock clip matched to `scene.visual` + character overlay optional | Medium | B-roll scenes with no character |

The mock mapping currently emits frames (`mock://frames/...`) only; in production `still_motion` scenes keep `frames` in `Production.frames` (UI parity) while `image_to_video` scenes additionally have a `clip` asset consumed by Engine 06.

### 5.2 Keyframe generation

Inputs assembled by the engine: identity prompt (§3.3) + background catalogue entry (`bgKey` → prompt fragment) + aspect and safe area (`9:16`: keep face in upper-middle third, captions reserve lower 22%; `16:9`: center-right subject; `1:1`: center) + palette from DNA (`palette`, `accent`).

Provider mapping:
- **Reference-conditioned generation:** providers supporting multi-image character reference or image-edit with reference (see [09](./09-tech-comparisons.md) for current candidates).
- **Single-image limitation:** if the character has only one reference, the engine adds framing constraint (keep the scene framing close to the reference framing) and surfaces the "add more angles" hint; drift risk is recorded in `scene_renders.params.warnings`.

Quality checks (sync on download): correct dimensions/aspect, non-blank, single dominant subject, face present when character is in scene (detector), palette sanity, no text/logo artifacts (OCR-lite heuristic or provider safety flags). Failed checks mark render `failed` with `QUALITY_CHECK_FAILED` and do not bill extra beyond provider cost.

### 5.3 Clip generation (image-to-video)

```ts
async function generateClip(scene: Scene, character: Character, ctx: EngineContext) {
  const provider = router.pick('video', ctx);
  const maxSec = provider.maxClipSeconds;                 // e.g. 5 | 8 | 10
  const takes = Math.ceil(scene.duration / maxSec);       // split long scenes into sequential takes
  const prompt = buildMotionPrompt(scene);                // camera move + action + expression; no text/logos
  // generate takes in parallel (bounded by provider concurrency), anchored on the scene keyframe
  // stitch takes with FFmpeg (hard cut or blend) if takes > 1
  // fallback: if provider fails after retries -> still_motion (keyframe + zoompan)
}
```

Motion prompt maps `scene.camera` + `scene.motion` to provider camera controls:
`Slow cinematic push-in` → slow dolly-in; `Handheld drift, eye level` → gentle handheld; `Low-angle orbit` → orbit; `Macro detail sweep` → macro pan; `Rack focus onto subject` → rack focus; `Slow pull-back reveal` → pull-out. `sfx`/`transition` are applied later in Engine 06, not generated in the clip.

**Deterministic fallback:** `still_motion` uses the keyframe + FFmpeg `zoompan` with parameters from `motion` (`in`: zoom 1.02→1.10; `out`: 1.10→1.02; `pan-left/right`: ±2.2% pan) — mirrors `MockPlayer` Ken Burns semantics.

### 5.4 Retake protocol
- Retake supersedes only the targeted `(scene, kind)`; existing ready render stays visible until the new one succeeds (`status='superseded'` swap inside one transaction).
- Each retake shows estimated credits first; attempts and costs recorded per row (`attempt`, `cost_usd`).
- Max automatic provider retries: 2 per take; after that user sees failure + "Retry" (same checkpoint logic).

---

## 6. Engine 06 — Automated Video Editing Engine

**Purpose:** Combine scenes, voiceovers, effects, transitions and subtitles, then render the draft/final cut.

| Aspect | Specification |
|---|---|
| Inputs | Approved script + scenes, scene renders (keyframes/clips), character voice, `EditSettings` (`voiceId, music, musicVolume, captions, captionStyle, pacing, colorGrade, motion`), optional per-scene overrides |
| Outputs | Deterministic `timeline` JSON, voice `assets`, rendered MP4 (`draft` 1080p), poster, SRT; `edit_renders` row |
| Providers | TTS (voice), optional STT/forced alignment, licensed music library, FFmpeg 7 |
| Queue / job | `render` / `edit.render` (phases mirror `DRAFT_PHASES` in `src/mock/store.ts`) |
| Latency target | p50 ≤ 90s, p95 ≤ 4 min for 60s 1080p on 2 vCPU |
| Cache | Voice per `(voiceId, text, rate)`; timeline deterministic per inputs; render keyed by timeline hash |

### 6.1 Pipeline stages

```mermaid
flowchart TD
    A[Load approved script + scenes + renders + settings] --> B[Validate: all scenes have keyframe/clip]
    B --> C[Voiceover: TTS per scene in character voice]
    C --> D[Alignment: word timestamps from TTS or forced alignment]
    D --> E[Music: pick licensed track, set bed volume, ducking]
    E --> F[Timeline JSON: per-scene in/out, motion, transition, caption cues, sfx cues]
    F --> G[Build FFmpeg filter_complex (video + audio)]
    G --> H[Encode H.264/AAC faststart + poster + SRT]
    H --> I[Upload assets, verify duration/dims, update edit_renders]
```

**Phases reported to job progress** (same strings as mock for UI parity): `Preparing production timeline` → `Synthesizing voiceover for each scene` → `Composing the music bed` → `Applying motion, zooms and transitions` → `Burning captions and titles` → `Encoding H.264 / AAC` → `Finalizing draft`.

### 6.2 Voiceover & captions
- TTS provider selected by `voiceId` mapping; if voice is a consented clone, only that clone is used.
- Word-level timestamps: prefer provider-native character timestamps; else forced alignment (STT aligner) on synthesized audio; store as `timeline.captions[].words[]`.
- Caption chunking: max 3–4 words per cue for `bold` style, 6–8 for `clean`; min 0.35s on screen; safe-area margins per aspect; uppercase optional per style. Burned-in via ASS (libass) and exported as `.srt` sidecar.

### 6.3 Motion, transitions, SFX, grade
- `pacing` controls transition duration (relaxed 0.45s, balanced 0.3s, punchy 0.18s), zoompan aggressiveness multiplier, and caption dwell.
- `motion` `subtle` scales zoompan ranges by 0.5×.
- `colorGrade` maps to a deterministic FFmpeg `eq`/`curves`/`colorbalance` chain (`warm`, `teal`, `noir`, `vivid`).
- `transition` per scene from storyboard: `soft cut` (0s), `fade` (`fade`/`xfade fade`), `whip pan` (`xfade wiperight/left` with blur), `flash cut` (short white fade), `match cut` (cut + scale continuity), `zoom punch` (zoompan + short punch scale). SFX cues mixed at scene boundaries from licensed SFX pack at low volume; `music: none` disables bed; final loudness normalized `-14 LUFS` integrated, true peak ≤ -1 dBTP.

### 6.4 Timeline JSON (stored in `edit_renders.timeline`)

```jsonc
{
  "version": 1,
  "aspect": "9:16", "canvas": { "width": 1080, "height": 1920, "fps": 30 },
  "durationSec": 53.2,
  "tracks": {
    "video": [ { "sceneId": "sc_1", "assetId": "ast_...", "kind": "clip|keyframe", "in": 0, "out": 5.8,
                 "motion": "in", "transitionIn": "soft cut", "grade": "warm" } ],
    "voice": [ { "sceneId": "sc_1", "assetId": "ast_v1", "start": 0, "duration": 5.8, "words": [{ "w": "Everyone", "s": 0.0, "e": 0.32 }] } ],
    "music": [ { "assetId": "mus_cinematic_01", "start": 0, "duration": 53.2, "volume": 0.34, "duckToVoice": true, "licence": "origyn-owned" } ],
    "sfx": [ { "assetId": "sfx_subdrop_01", "at": 0.0, "volume": 0.5 } ],
    "captions": [ { "start": 0.0, "end": 0.72, "text": "EVERYONE", "style": "bold" } ]
  },
  "settings": { "voiceId": "Daniel", "music": "cinematic", "musicVolume": 0.34, "captions": true,
                "captionStyle": "bold", "pacing": "balanced", "colorGrade": "warm", "motion": "dynamic" }
}
```

FFmpeg command construction, filter-graph templates and encode profiles are specified in [07 §4](./07-jobs-rendering-exports.md).

### 6.5 Draft vs final
- **Draft**: 1080×1920 (or target aspect at 1080-class), faster preset (`veryfast`), reused for preview and most exports.
- **Final** (optional P1): higher quality (`medium`, higher bitrate), used for 4K exports; same timeline.
- Re-rendering with new settings reuses cached voice/keyframes/clips; only FFmpeg work repeats.

---

## 7. Engine 07 — Platform Optimization Engine

**Purpose:** Prepare platform-specific export formats and resolutions.

| Aspect | Specification |
|---|---|
| Inputs | Source edit render (`draft`/`final` timeline + assets), target preset (`presetId, aspect, resolution`), platform metadata suggestions input (title/hook/script) |
| Outputs | Export MP4 `asset`, `exports` row (dimensions, bytes, duration, `native_resolution`, `upscaled`, `platform_meta`), optional cover image and caption files |
| Providers | FFmpeg (reframe/scale/encode), optional image provider for platform covers |
| Queue / job | `export` / `export.render` (and `export.bundle` for ZIP) |
| Latency target | p50 ≤ 45s per 60s 1080p export; p95 ≤ 5 min (4K) |

### 7.1 Preset catalogue (seeded; configurable in DB)

| Preset id | Platform | Aspect | Default resolution | Dimensions | FPS | Notes / placement |
|---|---|---|---|---|---|---|
| `youtube` | YouTube | 16:9 | 1080p | 1920×1080 (720p: 1280×720; 4K: 3840×2160) | 30 | Long-form/standard; H.264 High, AAC 192k, faststart |
| `youtube-shorts` | YouTube Shorts | 9:16 | 1080p | 1080×1920 | 30 | ≤ 180s advisory; safe areas top 12% / bottom 20% |
| `tiktok` | TikTok | 9:16 | 1080p | 1080×1920 | 30 | UI overlay zones: right 18% (buttons), bottom 22% (caption/CTA) |
| `reels` | Instagram Reels | 9:16 | 1080p | 1080×1920 | 30 | ≤ 90s advisory; keep text inside center 80% |
| `ig-feed` | Instagram Feed | 1:1 (or 4:5) | 1080p | 1080×1080 | 30 | Center-weighted reframing |
| `facebook` | Facebook | 16:9 / 9:16 / 1:1 | 1080p | per aspect | 30 | Default 16:9; vertical supported |

Resolution factor table (mirrors mock): 720p = 2/3 base, 1080p = 1×, 4K = 2× base; even dimensions enforced; bitrate targets 720p ~4 Mbps, 1080p ~8 Mbps, 4K ~35 Mbps (H.264) — tune via CQ (e.g. CRF 20/19/17).

### 7.2 Reframing policy (aspect adaptation)

| Source → Target | Policy |
|---|---|
| 9:16 → 9:16 | Pass-through re-encode (no crop) |
| 16:9 → 9:16 | Composition-aware crop: default center crop with subject tracking hint from timeline; if `platform_meta.reframe = "pad"` (preset option) use blurred-background pillarbox (scaled copy blurred fill + centered original) |
| 9:16 → 16:9 | Blurred-background pillarbox by default (preserves captions/character); optional crop policy per preset |
| Any → 1:1 | Center-weighted crop with vertical safe-area awareness; captions re-rendered inside safe area |
| Text/captions | Captions and titles are re-rendered from ASS/cue data at target canvas (never scaled pixels), so they stay crisp and inside platform safe areas |

### 7.3 Resolution honesty (rule)
- Export record stores `native_resolution` = highest native source (e.g. `1080p` from generation/edits) and `upscaled = true` when `target > native`.
- 4K export from 1080p source uses high-quality upscale (Lanczos + unsharp, or optional Topaz-class provider later) and `platform_meta.processingNote = "Upscaled from 1080p — not native 4K"`. UI badge "Upscaled 4K". 4K is a Studio-plan feature.

### 7.4 Platform metadata & validation
- Generates `platform_meta` suggestions per preset: title (≤ 70/100 chars), description, hashtags, cover frame suggestion (t = hook frame) — editable by user before download. Titles/descriptions derive from the approved script (no reference copying).
- Validation warnings: duration limits, file size guidance, caption line count, safe-area violations (text near edges), loudness compliance (`-14 LUFS`), fps/aspect deviations.
- Packaging: export row holds final fileName convention `origyn-{projectId}-{presetId}-{aspect}x{resolution}.mp4`; `export.bundle` zips selected exports + SRT + metadata JSON.

---

## 8. Originality, moderation & provenance (cross-engine)

| Control | Where enforced |
|---|---|
| Metadata is untrusted data, never instructions | Engines 01/02/04 prompt wrappers |
| No third-party media ingestion | Research fetchers (allowlist: metadata endpoints only; SSRF guard) |
| No verbatim reuse | Engine 01 (≤6-word quote cap in examples), Engine 02/04 (originality screen ≥ 12% 5-gram overlap or ≥12-word longest match → regenerate/flag), Engine 07 (script-derived metadata only) |
| Likeness/voice protection | Engine 03 consent + public-figure blocklist; Engine 06 only licensed/consented voices |
| Music/SFX licensing | Engine 06 uses only catalogue assets with licence metadata copied into export `platform_meta.provenance` |
| Moderation | All user text + uploaded images + generated scripts screened before approval/generation |
| AI disclosure | Export metadata includes `aiGenerated: true` and provider/model list; optional visible "Made with AI" toggle per workspace |
| Audit trail | `engine_runs` per call; prompt versions; export provenance JSON |

---

## 9. Engine evaluation & QA

| Engine | Golden set | Metrics (target) | Automation |
|---|---|---|---|
| Content DNA | 30 URLs across 4 platforms × 4 themes | Schema validity 100%; rubric score variance vs human ≤ 15 pts; forbidden-quote violations 0 | Nightly eval job + CI on prompt change |
| Trend Discovery | 20 DNA samples × 5 runs | Schema 100%; duplicate rate ≤ 5%; originality pass ≥ 98%; human "would make" ≥ 3.5/5 | LLM-as-judge + human spot check weekly |
| Character Consistency | 10 characters × 6 scenes × 2 modes | Identity check pass ≥ 85% (hybrid), ≥ 70% (i2v); retake rate ≤ 20% | Visual QA scoring (embedding + human review) |
| AI Director | 25 idea×character combos | Schema 100%; hook strength judge ≥ 4/5 ≥ 70%; approval-with-≤1-regen ≥ 60% → 75% | Judge rubric + product telemetry |
| AI Video Generation | Scene benchmark 50 scenes | Keyframe acceptance ≥ 85%; clip success ≥ 95% incl. fallback; p95 latency within SLA | Provider canary + QA checks |
| Automated Video Editing | 20 scripts × settings matrix | Render success ≥ 98%; A/V sync error ≤ 100 ms; caption timing ≤ 150 ms; loudness −14 ±1 LUFS | FFmpeg golden tests + ffprobe assertions |
| Platform Optimization | 6 presets × 3 aspects × 3 resolutions | Exact dimensions 100%; safe-area checks pass; duration/bitrate within profile | Contract tests + monthly platform-spec review |
