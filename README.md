# Origyn Studio

An AI-powered, multi-platform content automation studio that runs entirely on your machine.

Paste a public YouTube / TikTok / Instagram / Facebook link → review the **Content DNA** → pick an original idea or enter your own topic → cast an **AI character** (preset or your own uploaded portrait) → approve an editable **script & storyboard** → review still-frame previews → generate moving scene clips with Kling or Muse Video → let the **auto-editor** add voiceover, score, captions, transitions and colour → **export** platform-ready MP4s.

```
Reference → DNA → Ideas → Character → Script → Scenes → Auto-edit → Export
```

## Quick start

Requirements

- Node.js 20+ (tested on Node 24)
- `ffmpeg` and `ffprobe` on your `PATH` (`brew install ffmpeg`)
- Optional macOS `/usr/bin/say` for local-development TTS fallback. Production voiceover uses ElevenLabs.
- A server-side video-provider key (Kling or Meta Model API) and ElevenLabs credentials for real AI video and hosted voiceover.

```bash
npm install
npm run dev
```

- Web app: <http://localhost:5173>
- API server: <http://localhost:8787> (Vite proxies `/api` and `/files` to it)

Other scripts

| Script | What it does |
| --- | --- |
| `npm run dev` | API + Vite dev server together |
| `npm run dev:api` | API only (with `node --watch`) |
| `npm run dev:web` | Vite only |
| `npm run build` | TypeScript check + production bundle into `dist/` |
| `npm test` | Focused provider-contract tests using mocked HTTP responses |
| `npm start` | Production server on port 8787 serving `dist/` + the API |

## Flutter app (`mobile/`)

A Flutter client for phones, tablets and desktop lives in [`mobile/`](mobile/README.md). It mirrors the same eight-step pipeline with Provider state management, a reusable widget kit under `lib/core/widgets`, and an in-app mock engine that works offline out of the box.

```bash
cd mobile
flutter pub get
flutter run
```

Switch between **Mockup · sample data** and **Live API** (pointing at this repo's API server on port 8787) inside the app's **System** tab. See [`mobile/README.md`](mobile/README.md) for architecture details.

## Demo mode vs. live AI mode

Origyn works out of the box with **zero configuration**.

- **Demo intelligence (default)** — a curated local engine generates the DNA report, content ideas, character-aware scripts and storyboards, with sample references for The Stoic Edge, Mindful Money, Future Food Lab and Quiet Frame. No external requests are made.
- **Live AI (optional)** — copy `.env.example` to `.env` and add any OpenAI-compatible chat model:

```env
OPENAI_API_KEY=sk-...
OPENAI_BASE_URL=https://api.openai.com/v1
OPENAI_MODEL=gpt-4o-mini
```

Restart `npm run dev`; the sidebar pill flips to **Live AI engine**. The LLM enhances DNA analysis, idea generation and script writing. Where a local fallback is allowed, failures are logged and the chosen engine is reported in project metadata. Restart the API server after changing `.env`.

## The eight steps

1. **Reference** — paste a public channel/video URL or click a sample channel. Analysis runs automatically.
2. **Content DNA** — niche, audience, virality score, hook strength, pacing, retention architecture, emotional pull, visual polish, signature palette, format signature, virality drivers and live content opportunities.
3. **Ideas** — several original concepts scored by potential, each with an opening hook, “why now” signal and story beats. Pick one or type a custom topic.
4. **Character** — ask Live AI to match a preset to the story, or get an original character profile and Google Flow image prompt for a custom/animal cast. Generate custom images in Flow and upload the portrait (PNG/JPG/WebP up to 14 MB; resized locally). Edit name, role, description, style, wardrobe, expression, framing, pose, voice, accent and traits, with a live character card preview.
5. **Script** — edit the title, hook, CTA, and every scene’s headline, narration, optional on-camera dialogue and dialogue voice, visual direction, action, camera, background, duration, transition, expression, pose and SFX. Scenes can be added, reordered or removed; edits autosave and previews/timings update live. “Regenerate” / “Rewrite with direction” produces a fresh draft.
6. **Scenes** — review still preview frames rendered at full resolution with the character card, graded background, typography and captions. This is a storyboard preview, not the final animated video.
7. **Auto-edit** — tune voice, music bed, music level, captions, pacing and colour grade, then render a draft MP4. The selected provider creates one moving video clip per storyboard scene; FFmpeg adds captions, transitions, narration, score and H.264/AAC encoding. Scene clips and generated voice assets are saved and reused on a retry when their inputs have not changed. The finished draft plays inline.
8. **Export** — pick a destination preset and/or aspect ratio (9:16, 16:9, 1:1) and resolution (720p, 1080p, 4K), preview safe zones, render, then preview in a modal and download.

## How it works

```
src/                  React 19 + Vite + TypeScript front end
  pages/              Dashboard, NewProject, Studio, CharacterLibrary, Settings
  pages/studio/       One component per step (Reference … Export)
  components/         Layout (sidebar shell), Logo, ReferenceForm
  styles.css          Complete design system (dark editorial studio) + responsive rules
  api.ts / context.tsx / types.ts

server/               Express 5 API (ES modules, no build step)
  index.js            Routes, job queue, per-project render lock, static serving
  demo-engine.js      Curated local DNA / ideas / script intelligence
  llm.js              Optional OpenAI-compatible enhancement with fallbacks
  presets.js          Characters, voices, backgrounds, samples, export presets
  frames.js           Sharp + SVG frame compositing (character card, typography, captions)
  renderer.js         Video scene orchestration, TTS, lip-sync, FFmpeg edit/mix/encode
  ai-media.js         Server-side Kling, Meta Model API and ElevenLabs clients
  music.js            Procedural WAV score synthesis
  store.js / seed.js  JSON persistence in data/projects/<id>/ + demo seeding
  env.js / utils.js   .env loader (no dotenv dependency) and helpers

public/assets/        Character portraits and cinematic backgrounds
data/                 Runtime data (git-ignored): projects, frames, drafts, exports
```

### Real AI media configuration

Set provider credentials only in the server environment (for local development, `.env`; in production, the server's secret environment). Keep `VIDEO_PROVIDER=kling` to use the existing provider, or set it to `meta` to use Muse Video 2.0:

```env
VIDEO_PROVIDER=meta
META_MODEL_API_KEY=...
META_VIDEO_POLL_INTERVAL_MS=12000
META_VIDEO_POLL_TIMEOUT_MS=900000
# Or use Kling by setting VIDEO_PROVIDER=kling and providing KLING_API_KEY.
KLING_API_KEY=...
ELEVENLABS_API_KEY=...
ELEVENLABS_VOICE_ID=...
# Or map Studio voice options to distinct ElevenLabs voice IDs:
ELEVENLABS_VOICE_MAP={"Samantha":"...","Daniel":"...","Karen":"..."}
ELEVENLABS_LIPSYNC_ENABLED=false
```

Never use `VITE_` variables for provider credentials; Vite exposes those values to browser code. Kling 4.0 Flash accepts 3–20 second integer scene durations and outputs 720p. Muse Video 2.0 accepts 4–30 second clips at 720p; scenes shorter than 4 seconds are generated at 4 seconds and trimmed by the editor. Its published rate is $0.08 per generated second (and $0.08 per second for input video), so a 10-second generated scene costs $0.80 before currency conversion/tax. Exports above 720p are upscaled by FFmpeg.

The final-render route fails explicitly when the selected video provider is not configured; it does not label zoom-pan still images as AI video. The storyboard's **Scenes** step remains a still-frame preview. Real motion is generated at **Auto-edit**. Muse Video's generated audio is replaced in the final edit by the Studio voiceover and soundtrack. Character dialogue requires ElevenLabs speech and `ELEVENLABS_LIPSYNC_ENABLED=true`; those scene video/audio files are uploaded to ElevenLabs for synchronization. Provider usage can consume account credits. Automated tests do not make live provider requests.

Successful clips and audio are cached under each project's `generated-media/` directory. A failed render can be retried from the editor; unchanged successful scenes and speech are reused, while failed/missing scenes are generated again. Render job state is in memory and is lost on server restart; the persistent media cache remains available for a new render.

### Rendering pipeline

- **AI scenes**: each storyboard action and selected character portrait are sent to the configured provider (Kling 4.0 Flash or Muse Video 2.0); the returned moving MP4 is downloaded, validated and cached.
- **Voiceover**: ElevenLabs synthesizes scene narration using the selected Studio voice's mapped provider voice ID; `ffprobe` measures durations so scenes are timed to speech. macOS `say` is a development-only fallback.
- **Dialogue sync**: when enabled, the generated scene MP4 and matching WAV dialogue are sent to ElevenLabs; a failed lip-sync fails the render rather than marking that scene complete.
- **Motion & transitions**: the model generates character and camera movement. FFmpeg adds the headline/subtitle overlay and joins generated clips using the selected `xfade` transitions.
- **Score & mix**: a procedural music bed is synthesized as WAV, mixed under narration at the configured music level, peak-limited (`alimiter`) and faded out at the end.
- **Encoding**: H.264 video (`yuv420p`, fast-start) + AAC stereo 44.1 kHz audio in an MP4.

Renders run as background jobs; the UI polls `/api/jobs/:jobId`. A per-project lock rejects concurrent renders with HTTP 409. Project files live under `data/projects/<id>/` (`project.json`, `assets/`, `generated-media/`, `frames/`, `draft/`, `exports/`).

### API surface

| Method & path | Purpose |
| --- | --- |
| `GET /api/config` | Client config: characters, backgrounds, voices, samples, export presets, health |
| `GET /api/health` | Reasoning, FFmpeg, selected video provider, ElevenLabs and lip-sync configuration status |
| `GET/POST /api/projects` | List / create projects |
| `GET/DELETE /api/projects/:id` | Fetch / delete a project and its artifacts |
| `POST /api/projects/:id/analyze` | Run reference analysis → DNA + ideas |
| `POST /api/projects/:id/ideas/select` | Select an idea or submit a custom topic |
| `POST /api/projects/:id/character/image` | Upload a custom portrait (multipart, 14 MB max) |
| `POST /api/projects/:id/character` | Save character profile (invalidates downstream work) |
| `POST /api/projects/:id/script/generate` | Generate or regenerate the script (optional direction) |
| `PATCH /api/projects/:id/script` | Save script / storyboard edits, including character dialogue |
| `GET /api/projects/:id/scenes/:sceneId/frame.png` | Live frame preview (`aspect`, `w`, `h`, `captions`) |
| `GET /api/projects/:id/cover.png` | Project cover image |
| `POST /api/projects/:id/production/start` | Generate production frames |
| `POST /api/projects/:id/edit/render` | Start a draft render job |
| `POST /api/projects/:id/exports` | Start an export render (`presetId`, `aspect`, `resolution`) |
| `GET /api/jobs/:jobId` | Poll render / export job progress |

## Export presets

| Preset | Aspect | Default resolution |
| --- | --- | --- |
| YouTube (Long-form) | 16:9 | 1080p |
| YouTube Shorts | 9:16 | 1080p |
| Instagram Reels | 9:16 | 1080p |
| Facebook Reels | 9:16 | 1080p |
| TikTok | 9:16 | 1080p |
| Square Post | 1:1 | 1080p |

Any preset can be combined with 9:16, 16:9 or 1:1 at 720p, 1080p or 4K. Output dimensions are derived from the aspect and resolution tier.

## Notes & current limits

- **Reference analysis does not fetch or watch the source video.** The current analyzer uses URL metadata, built-in samples and any description/caption the user supplies. It does not inspect source footage, extract dialogue or copy a creator's script. Full audiovisual reference analysis remains unimplemented.
- **AI casting does not generate images.** The Character step uses one request to the configured text model to select a preset or prepare a custom profile and Flow prompt. Google Flow is not connected to the Studio, so custom/animal portraits must be generated there and uploaded manually.
- **Google Flow clips are imported, not generated by the Studio.** Generate and export MP4 clips in Flow, then upload up to six in the Edit step to join them locally. The merger keeps their audio, crops them to vertical 9:16 and outputs 720×1280 MP4; merging does not call an AI API or spend Flow credits.
- **Authentication is provided by the production reverse proxy, not Express.** Keep the application behind the existing Basic Auth or an equivalent access-control layer; exposing the API port directly is unsupported. Project data is a single shared JSON-file workspace, not a multi-tenant SaaS database.
- **Jobs are not durable.** Progress state lives in process memory; if the Node process restarts, a user must start the render again. Generated media caches persist on disk.
- **Per-scene SFX are not yet mixed.** The SFX field remains direction metadata.
- **4K exports** are supported but slow and large; 720p/1080p are the practical defaults.
- Local project copies, uploads, generated clips, frames, drafts and exports stay in the project folder. When a provider is enabled, character images/prompts are sent to the selected video provider and speech plus dialogue video are sent to ElevenLabs when lip-sync is enabled; review each provider's data terms. Delete a project from the Projects page to remove its local folder.
