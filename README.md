# Origyn Studio

An AI-powered, multi-platform content automation studio that runs entirely on your machine.

Paste a public YouTube / TikTok / Instagram / Facebook link → review the **Content DNA** → pick an original idea or enter your own topic → cast an **AI character** (preset or your own uploaded portrait) → approve an editable **script & storyboard** → generate **scene frames** → let the **auto-editor** add voiceover, score, motion, captions, transitions and colour → **export** platform-ready MP4s for YouTube, Shorts, Reels, Facebook Reels, TikTok and square feeds.

```
Reference → DNA → Ideas → Character → Script → Scenes → Auto-edit → Export
```

## Quick start

Requirements

- Node.js 20+ (tested on Node 24)
- `ffmpeg` and `ffprobe` on your `PATH` (`brew install ffmpeg`)
- macOS `/usr/bin/say` for voiceover synthesis (the TTS step is macOS-only; everything else is cross-platform)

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

Restart `npm run dev`; the sidebar pill flips to **Live AI engine**. The LLM enhances DNA analysis, idea generation and script writing. Every response is validated and silently falls back to the local engine if the request fails. Restart the API server after changing `.env`.

## The eight steps

1. **Reference** — paste a public channel/video URL or click a sample channel. Analysis runs automatically.
2. **Content DNA** — niche, audience, virality score, hook strength, pacing, retention architecture, emotional pull, visual polish, signature palette, format signature, virality drivers and live content opportunities.
3. **Ideas** — several original concepts scored by potential, each with an opening hook, “why now” signal and story beats. Pick one or type a custom topic.
4. **Character** — ask Live AI to match a preset to the story, or get an original character profile and Google Flow image prompt for a custom/animal cast. Generate custom images in Flow and upload the portrait (PNG/JPG/WebP up to 14 MB; resized locally). Edit name, role, description, style, wardrobe, expression, framing, pose, voice, accent and traits, with a live character card preview. The same face, wardrobe and palette are composited into every generated frame.
5. **Script** — edit the title, hook, CTA, and every scene’s headline, narration, visual direction, action, camera, background, duration, transition, motion, expression, pose and SFX. Scenes can be added, reordered or removed; edits autosave and previews/timings update live. “Regenerate” / “Rewrite with direction” produces a fresh draft.
6. **Scenes** — every scene is rendered at full resolution (1080×1920 logical) with the character card, graded background, editorial typography, progress rail, brand lockup, captions and expression pill. Step through the filmstrip or rebuild frames.
7. **Auto-edit** — tune voice, music bed, music level, captions, caption style, pacing, motion and colour grade, then render a draft MP4: narrated voiceover per scene, procedurally composed score mixed under narration, motion zooms/pans, xfade transitions, captions and H.264/AAC encoding. The finished draft plays inline. (The storyboard’s per-scene SFX field is stored for direction reference but is not yet mixed into the render.)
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
  renderer.js         FFmpeg pipeline: TTS, music, zoompan/xfade, audio mix, encode
  music.js            Procedural WAV score synthesis
  store.js / seed.js  JSON persistence in data/projects/<id>/ + demo seeding
  env.js / utils.js   .env loader (no dotenv dependency) and helpers

public/assets/        Character portraits and cinematic backgrounds
data/                 Runtime data (git-ignored): projects, frames, drafts, exports
```

### Rendering pipeline

- **Frames**: `sharp` composites a background image (per-grade modulation), a masked character card with accent plate, and an SVG layout (brand lockup, progress rail, kicker, fitted serif headline, meta, expression pill, caption box, footer). Output is generated at the requested aspect ratio and resolution.
- **Voiceover**: `say` synthesizes each scene’s narration to a WAV at the configured voice and rate; `ffprobe` measures real durations so scenes are retimed to the narration.
- **Motion & transitions**: FFmpeg `zoompan` applies per-scene push-in / pull-out / drift, and `xfade` joins scenes using the chosen transitions, adjusted for pacing.
- **Score & mix**: a procedural music bed is synthesized as WAV, mixed under narration at the configured music level, peak-limited (`alimiter`) and faded out at the end.
- **Encoding**: H.264 video (`yuv420p`, fast-start) + AAC stereo 44.1 kHz audio in an MP4.

Renders run as background jobs; the UI polls `/api/jobs/:jobId`. A per-project lock rejects concurrent renders with HTTP 409. All files live under `data/projects/<id>/` (`project.json`, `assets/`, `frames/`, `draft/`, `exports/`).

### API surface

| Method & path | Purpose |
| --- | --- |
| `GET /api/config` | Client config: characters, backgrounds, voices, samples, export presets, health |
| `GET /api/health` | Reasoning mode and local media tool availability |
| `GET/POST /api/projects` | List / create projects |
| `GET/DELETE /api/projects/:id` | Fetch / delete a project and its artifacts |
| `POST /api/projects/:id/analyze` | Run reference analysis → DNA + ideas |
| `POST /api/projects/:id/ideas/select` | Select an idea or submit a custom topic |
| `POST /api/projects/:id/character/image` | Upload a custom portrait (multipart, 14 MB max) |
| `POST /api/projects/:id/character` | Save character profile (invalidates downstream work) |
| `POST /api/projects/:id/script/generate` | Generate or regenerate the script (optional direction) |
| `PATCH /api/projects/:id/script` | Save script / storyboard edits |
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

- **Rendered video is composited motion graphics, not generative video.** Character and background imagery come from the studio presets or your uploaded portrait; the “scene generation” step composes each approved storyboard beat into a finished framed artwork (character card, background, typography, captions) and the editor animates those frames with motion, transitions, voice, score and grade. It does not call a text-to-video model.
- **AI casting does not generate images.** The Character step uses one request to the configured text model to select a preset or prepare a custom profile and Flow prompt. Google Flow is not connected to the Studio, so custom/animal portraits must be generated there and uploaded manually.
- **Google Flow clips are imported, not generated by the Studio.** Generate and export MP4 clips in Flow, then upload up to six in the Edit step to join them locally. The merger keeps their audio, crops them to vertical 9:16 and outputs 720×1280 MP4; merging does not call an AI API or spend Flow credits.
- **Reference analysis in demo mode is curated.** Without an LLM key, arbitrary public URLs are matched to the closest built-in sample profile; no scraping or private content access is performed. With `OPENAI_API_KEY` set, the DNA, ideas and scripts are enhanced by your configured model. `YOUTUBE_API_KEY` is reserved for future metadata enrichment.
- **Voiceover requires macOS** (`/usr/bin/say`). On other systems the pipeline still renders with music only; the System page reports TTS as unavailable.
- **4K exports** are supported but slow and large; 720p/1080p are the practical defaults.
- All project data, uploads, frames, drafts and exports stay on this machine. Delete a project from the Projects page to remove its folder.
