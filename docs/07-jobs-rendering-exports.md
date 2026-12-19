# 07 — Background Jobs, FFmpeg Editing Pipeline, Exports & Media Management

Related: [02 Workflows](./02-workflows.md) · [03 Architecture](./03-architecture.md) · [04 Data Model](./04-data-model.md) · [05 API](./05-api.md) · [06 AI Engines](./06-ai-engines.md) · [10 Costs](./10-costs-optimization.md)

This document specifies how asynchronous work executes end to end: queue and job catalogue (§1), flow orchestration and progress (§2), checkpointing, recovery and cancellation (§3), the FFmpeg editing pipeline and timeline specification (§4), retry and fallback policy (§5), multi-platform export profiles (§6), and cloud storage / media lifecycle (§7).

---

## 1. Queue & job catalogue

Five BullMQ queues, one job catalogue. Every async operation in the product maps to exactly one job `kind`, has a DB row in `jobs` (created in the same transaction as the triggering state change via the outbox pattern), and a deterministic result shape (see [05 §5](./05-api.md)).

| Queue | Kind | Triggered by | Payload (key fields) | Result (key fields) | Timeout | Max attempts | Rate/concurrency notes |
|---|---|---|---|---|---|---|---|
| `research` | `analysis.dna` | `POST /projects`, `POST /projects/:id/analyze` | `projectId, referenceSourceId, refresh` | `reportId, dnaVersion, confidence` | 120 s | 3 | IO-bound; 10–20 per pod; cache key per (normalized URL + metadata hash) |
| `research` | `analysis.trends` | Chain after DNA; `POST /ideas/generate` | `projectId, dnaReportId, count, focus` | `{ ideas: n }` | 90 s | 3 | Trend snapshot cache 24 h shared across workspaces |
| `content` | `character.lock` | `POST /projects/:id/character`, library create | `characterId, projectId` | `{ characterId, lock }` | 10 s | 1 | Deterministic, no provider call — normally inline; job exists for uniform audit trail |
| `content` | `character.turnaround` | `POST /character/assets/generate` | `characterId, missingKinds[], quality` | `{ assets: AssetRef[] }` | 180 s | 2 | Image provider; 1–4 images per call |
| `content` | `script.generate` | `POST /projects/:id/script/generate` | `projectId, dnaReportId, ideaId, characterId, instruction, sceneCount` | `{ scriptId, version, sceneCount }` | 150 s | 2 | Originality screen + one regenerate included inside attempt |
| `content` | `script.scene` | `POST /script/regenerate-scene` | `projectId, scriptId, sceneId, instruction` | `{ sceneId }` | 90 s | 2 | Keeps scene index/order |
| `content` | `production.frames` | `production.build` flow (per scene) | `projectId, scriptId, sceneId, mode, quality, regenerate` | `{ sceneId, assetId, width, height }` | 120 s | 3 | Keyframe provider; skipped on content-hash cache hit |
| `content` | `production.build` | `POST /projects/:id/production/start` (Flow parent) | `projectId, scriptId, sceneIds[], quality, modeOverrides` | `{ productionStatus, scenesTotal, scenesReady, failedSceneIds }` | 30 min | 1 | Parent only aggregates children; never calls providers |
| `render` | `production.clip` | Flow child of `production.frames` (only `mode = image_to_video`) | `projectId, sceneId, keyframeAssetId, durationSec, aspect` | `{ sceneId, assetId, durationSec, provider, model, degraded? }` | 12 min | 3 | Video provider; CPU-light, IO-heavy; falls back to `still_motion` on final failure |
| `render` | `edit.render` | `POST /projects/:id/edit/render` | `projectId, scriptId, settings, kind, renderId` | `{ renderId, previewUrl, posterUrl, srtUrl, duration, width, height }` | 15 min | 2 | TTS + FFmpeg; 2–4 per 2 vCPU pod |
| `export` | `export.render` | `POST /projects/:id/exports` | `projectId, exportId, editRenderId, presetId, aspect, resolution` | `{ exportId, url, fileName, size, duration, width, height, upscaled }` | 10 min | 2 | FFmpeg; 2–4 per pod; plan concurrency enforced at enqueue |
| `export` | `export.bundle` | `POST /projects/:id/exports/bundle` | `projectId, exportIds[]` | `{ bundleId, url, bytes, exportIds }` | 5 min | 2 | ZIP of MP4s + SRT + metadata |
| `maintenance` | `outbox.dispatch` | Repeatable every 2 s | — | — | 30 s | — | Claims `outbox_events` with `FOR UPDATE SKIP LOCKED`, enqueues jobs/sends email/marks processed |
| `maintenance` | `job.reaper` | Repeatable every 60 s | — | — | 30 s | — | Detects orphaned `running` rows without a live BullMQ lock → requeue or fail (`JOB_TIMEOUT`) |
| `maintenance` | `asset.gc` | Repeatable hourly | — | — | 5 min | — | Deletes objects with `purge_after < now()` in batches of 500, then soft-deletes rows |
| `maintenance` | `ledger.rollup` | Cron nightly 02:15 UTC | — | — | 5 min | — | Refreshes `usage_daily`, settles expired reservations, renews monthly plan credits |
| `maintenance` | `trend.refresh` | Repeatable every 6 h | — | — | 5 min | — | Refreshes snapshots for active niches only |

**Job template defaults (BullMQ):**

```ts
const DEFAULTS = {
  removeOnComplete: { age: 7 * 24 * 3600, count: 5000 },   // DB `jobs` rows are the durable record
  removeOnFail: false,                                     // kept for DLQ inspection
  lockDuration: 60_000,                                    // renewed by worker heartbeat every 20 s
  stalledInterval: 30_000,
  maxStalledCount: 1,
  backoff: { type: 'custom' },                             // see §5
};
```

Long-running processors (`edit.render`, `export.render`, `production.clip`) start a heartbeat that updates `jobs.progress/phase/updated_at` and calls `job.extendLock(...)` at least every 20 s, so BullMQ never treats a healthy encode as stalled.

---

## 2. Orchestration, flows & progress

### 2.1 Enqueue transaction

```mermaid
sequenceDiagram
    participant H as HTTP handler
    participant DB as Postgres (tx)
    participant OB as outbox_events
    participant D as outbox.dispatch
    participant Q as BullMQ
    participant W as Worker

    H->>DB: BEGIN; check plan limits + credits; reserve credits (ledger); create jobs row(status=queued, idempotency_key); update project.rev; INSERT outbox_events('job.enqueue'); COMMIT
    H-->>H: 202 { project, jobId }
    D->>OB: claim pending (SKIP LOCKED)
    D->>Q: queue.add(kind, payload, { jobId: job.id, ... })
    D->>OB: mark processed
    W->>Q: process job
    W->>DB: load job; if status=done → return cached result (idempotent)
    W->>DB: status=running, attempts+1, job_attempts insert
    W->>W: run engine phases, report progress
    W->>DB: tx: write results (scene_renders/engine_runs/assets) + jobs.status=done + settle credits + outbox('job.done')
    W-->>W: SSE via Redis pub/sub channel job:{id}
```

If the dispatcher is down, outbox rows accumulate and are replayed; if the API crashes after commit, nothing is lost. Duplicate dispatch is harmless because `jobId = job.id` deduplicates in BullMQ and processors check `jobs.status`.

### 2.2 Production build flow (`production.build`)

`POST /projects/:id/production/start` creates one parent job in `content` using BullMQ **Flows**:

```mermaid
flowchart TD
    P["production.build (parent, content)"] --> F1["production.frames · scene 1 (content)"]
    P --> F2["production.frames · scene 2 (content)"]
    P --> F3["production.frames · scene n (content)"]
    F2 --> C2["production.clip · scene 2 (render)<br/>only when mode=image_to_video"]
    P -. "on children complete" .-> FIN["finalize (inside parent processor)"]
    FIN --> U1["verify scene_renders + assets (ffprobe/size/hash)"]
    U1 --> U2["update scenes.status, project stage=scenes_ready"]
    U2 --> U3["settle credits, emit production.done"]
```

Rules:

- **Skip-if-cached:** before creating a child, the API compares `scenes.content_hash + quality + params` with existing `ready` renders. Cached scenes get a completed placeholder (no provider call, zero credits).
- **Keyframe → clip dependency:** the clip job is a child of its scene's `production.frames` job, so BullMQ only runs it after the keyframe succeeds. `still_motion` scenes have no clip job.
- **Parallelism:** all scene children are enqueued at once; per-workspace job concurrency (plans: 1 / 2 / 4 / 8) is enforced with a Redis token bucket at the worker level via BullMQ `groupKey`/limiter per workspace (`limiter: { groupKey: workspaceId }`, or a custom Redis semaphore for multi-queue plans). Excess children wait in `waiting`.
- **Clip fallback:** if `production.clip` exhausts its attempts, the processor does **not** throw; it records the failure, marks the scene as `still_motion` (the keyframe already exists), returns `{ degraded: true, reason: 'clip_fallback' }`, and the parent reports `degradedSceneIds`. The user sees "2 scenes used still-motion fallback" on the production step. This keeps the pipeline shippable instead of all-or-nothing.
- **Per-scene retake:** `POST /scenes/:sceneId/render` enqueues a single `production.frames` (or `production.clip`) job; on success the new render supersedes the old `ready` row in the same transaction; downstream `edit_renders` are flagged stale by `content_hash` mismatch.
- **Parent finalize:** computes `productionStatus = ready` when every approved scene has a ready keyframe (clips optional), sets `project.stage = scenes_ready`, and emits the outbox event. Partial failures (some scenes `keyframe_failed`) set `productionStatus = partial` and expose `failedSceneIds` with per-scene retry in UI.

### 2.3 Progress semantics

Progress is 0–100 per job and monotonic. Each processor declares phase → percent ranges; the worker writes at most one `job_events` row per 500 ms (coalesced) and publishes to Redis channel `job:{id}` for SSE.

| Job | Phases (percent ranges) |
|---|---|
| `analysis.dna` | Fetching permitted metadata (0–15) → Analyzing storytelling patterns (15–60) → Scoring & validating (60–85) → Saving report (85–100) |
| `analysis.trends` | Loading trend signals (0–20) → Generating ideas (20–70) → Scoring & originality screen (70–95) → Saving (95–100) |
| `production.frames` | Building identity prompt (0–10) → Generating keyframe (10–75) → Post-processing (75–90) → Storing asset (90–100) |
| `production.clip` | Submitting to video provider (0–10) → Generating clip — polling provider (10–85) → Downloading & verifying (85–100) |
| `edit.render` | Preparing production timeline (0–8) → Synthesizing voiceover for each scene (8–30) → Composing the music bed (30–38) → Applying motion, zooms and transitions (38–58) → Burning captions and titles (58–72) → Encoding H.264 / AAC (72–95) → Finalizing draft (95–100) |
| `export.render` | Resolving target profile (0–5) → Reframing & scaling (5–35) → Encoding (35–90) → Verifying & uploading (90–100) |

The `edit.render` phase strings are identical to `DRAFT_PHASES` in `src/mock/store.ts`, so the existing Studio progress UI needs no changes. Parent `production.build` progress = weighted mean of children progress by scene duration. The API computes `etaSeconds` from phase medians (`engine_runs.latency_ms` + job history) and returns it in job events best-effort.

---

## 3. Checkpointing, recovery & cancellation

### 3.1 Checkpoints

Every multi-step processor persists a checkpoint in `jobs.result.checkpoint` (JSONB) at each phase boundary inside the same transaction as that phase's artifacts. A retry or manual `POST /jobs/:jobId/retry` resumes from the checkpoint:

| Job | Checkpoint contents | On resume |
|---|---|---|
| `edit.render` | `{ timelineHash, voiceAssets: { sceneId: assetId }, musicAssetId, sfxAssetIds, renderStartedAt }` | Skips TTS for scenes with an existing voice asset (cache key `voice:{voiceId}:{sha1(text)}:{rate}`), rebuilds timeline only if hash changed, restarts FFmpeg from scratch (FFmpeg itself is not resumable) |
| `export.render` | `{ profile, sourceHash }` | Always restarts encode; if uploaded asset exists with matching checksum, finalizes instead of re-uploading |
| `production.frames` | — (single provider call) | If a `ready` `scene_renders` row with same `prompt_hash` exists → return it |
| `production.clip` | `{ providerJobId }` | Polls the existing provider job (`providerJobId`) instead of submitting a new one — avoids double provider billing |
| `script.generate` / `analysis.*` | — | Re-runs unless result recorded; LLM response cache keyed by full input hash prevents double spend |
| `export.bundle` | — | Rebuilds ZIP from current export URLs |

### 3.2 Failure-recovery layers

| Layer | Mechanism | Behaviour |
|---|---|---|
| Provider rejection (429/5xx/timeout) | In-attempt retry + fallback candidate (see §5) | Usually resolved before the job attempt fails |
| Job attempt failure | BullMQ attempts with custom backoff | Re-runs processor; checkpoint skips completed provider work |
| Worker crash / OOM / deploy kill | BullMQ stalled-job detection (`maxStalledCount: 1`) + `job.reaper` | Job moves back to `waiting`/`delayed`; if it stalls twice → `error` with `JOB_TIMEOUT`/`WORKER_LOST`, user can retry from checkpoint |
| Zombie DB row | `job.reaper` checks `jobs.status='running'` and `updated_at < now() - interval '10 minutes'` with no active BullMQ lock | Marks `error` (`JOB_TIMEOUT`), releases any unsettled credit reservation, notifies workspace |
| Redis loss | Postgres is source of truth; on startup workers reconcile queued/running `jobs` rows against BullMQ (`job.reaper` pass + re-enqueue missing `queued`/`outbox` rows) | At-least-once execution; idempotent processors |
| Terminal failure | Job → `error` with code from taxonomy; `job_attempts` retains history; parent flows surface failed children | UI shows code, human message, retry button; DLQ view in admin |
| Credit consistency | On terminal failure `ledger.rollup` / error handler settles reservation: refund `reserve` minus actual `engine_runs.cost` converted to credits | User never pays for work that never produced an artifact (provider-incurred cost is absorbed; per-video retry buffer is priced in) |

### 3.3 Cancellation

`POST /jobs/:jobId/cancel` sets `jobs.cancel_requested = true`. Workers check the flag and the `AbortSignal`:

- Before starting each phase and before each provider submit.
- During provider polling: abort HTTP request; for providers that support cancel API, call it; otherwise stop polling (provider may still bill — `engine_runs` records if billed).
- During FFmpeg: send `SIGTERM` to the child process (it finishes the current frame and exits), then `SIGKILL` after 5 s; temp files removed.
- Final state `canceled`; downstream artifacts untouched; reservation settled (refund for non-started work).

### 3.4 Timeouts & resource guards

| Resource | Guard |
|---|---|
| Provider calls | Per-call `AbortSignal.timeout` (LLM 45–90 s, image 60 s, video 6–12 min job-level, TTS 60 s) |
| Job wall clock | Per-kind timeout in §1; BullMQ `job.discard` not used — timeout enforced in processor via timer + abort |
| FFmpeg | `-threads` capped (2 per render on 2 vCPU pods); temp dir quota 5 GB per job; output file size cap 1.5 GB (4K) / 500 MB (1080p) |
| Disk | Worker pods run with ephemeral storage ≥ 20 GB; GC of `/tmp/jobs/*` on start and finish |
| Provider spend | Global Redis counter per provider per day; when 80% consumed → alert, 100% → video/image candidate paused and fallback used or job delayed (`PROVIDER_RATE_LIMITED`) |

---

## 4. FFmpeg editing pipeline

The Automated Video Editing Engine ([06 §6](./06-ai-engines.md)) produces a deterministic **timeline JSON**, then renders it with FFmpeg 7. Nothing in this pipeline is generated by string concatenation into a shell — arguments are passed as an `argv` array to `spawn('ffmpeg', args)`.

### 4.1 Worker image

Base image `origyn/ffmpeg-worker:7.x` (Debian slim) containing: `ffmpeg`/`ffprobe` 7.x built with `libx264`, `libx265` (optional), `aac`, `libfreetype`, `libass`, `libfribidi`, `harfbuzz`, `zimg` (zscale), `loudnorm`, `sidechaincompress`, `xfade`; Node 22; fonts directory `/app/fonts` with licensed display fonts (Inter, Poppins, Anton, Montserrat, Bebas Neue, Noto Sans family) referenced by ASS `Fontname`.

### 4.2 Timeline document

Stored in `edit_renders.timeline` (shape already shown in [06 §6.4](./06-ai-engines.md)). Construction algorithm:

1. **Load inputs:** approved `script.scenes` in index order; latest `ready` keyframe/clip per scene; `character.voice_id`; `EditSettings`.
2. **Duration resolution:** video track duration per scene = voice duration + `0.35 s` tail padding (min `scene.duration_sec`, max `20 s`). If `pacing = relaxed` add `0.15 s`, `punchy` subtract `0.10 s` (floor 2.5 s). Timeline `durationSec = Σ scene durations − Σ transition overlaps + endCard`.
3. **Voice track:** one clip per scene, `start = scene.start + 0.05`, duration from TTS/alignment. Audio is generated at 48 kHz mono then padded to stereo in the mix.
4. **Music track:** track chosen from `music` setting (`none` disables), `volume = musicVolume`, `duckToVoice = true`, `fadeIn = 0.8 s`, `fadeOut = 1.2 s` (capped at 40% of duration), `licence` copied from the music catalogue row.
5. **SFX track:** mapped from `scene.sfx` names to licensed SFX assets, placed at scene boundaries, volume 0.5.
6. **Captions:** from word timestamps — greedy line breaking to ≤ 3 words (bold) or ≤ 7 words (clean), max 2 lines, min cue `0.35 s`, hold last word 0.12 s, uppercase for bold/impact styles; per-cue safe-area padding by aspect preset.
7. **Timeline hash:** `sha256(canonical(tracks) + canvas + fps + captionStyle + grade + motion + encoderProfile)` → cache key and `edit_renders.settings.renderHash`.

### 4.3 Caption (ASS) generation

`captions.ass` is written per render into the job temp dir with `PlayResX = canvas.width`, `PlayResY = canvas.height`, `ScaledBorderAndShadow: yes`.

| Style | Font | Size (1080-class, scaled by canvas height / 1920) | Outline / Shadow | Position |
|---|---|---|---|---|
| `bold` | Anton (fallback Poppins ExtraBold) | 92 px | 6 px black outline, 3 px shadow, box `BackColour=&H80000000` | Bottom-center, MarginV = safe-bottom (25% for 9:16 TikTok, 12% other) |
| `clean` | Inter SemiBold | 64 px | 4 px outline, subtle shadow | Bottom-center, MarginV per safe area |
| `impact` | Bebas Neue | 108 px | 8 px outline, yellow/white highlight per current word (`\k` karaoke word-by-word) | Center-lower, max 1 line |
| `none` | — | — | — | No burned captions; `.srt` sidecar still produced |

Highlighting uses ASS inline overrides (`{\c&H5FFFD8&}` accent from `character.accent` for emphasis words from the script's `onScreenText`). Captions for exports are **re-generated from cue data at the target canvas** (never scaled pixels), honoring target safe areas.

### 4.4 Filter-graph templates

**Per-scene video segment** (inputs: still keyframe `-loop 1 -t {dur} -i kf.png` or clip `-i clip.mp4`):

```text
# Base normalize
[{i}:v]trim=duration={dur},setpts=PTS-STARTPTS,fps=30,
scale={W}:{H}:force_original_aspect_ratio=increase:flags=lanczos,
crop={W}:{H},setsar=1,format=yuv420p[v{i}n]

# Still keyframe: Ken Burns per motion (shown for motion=in; W=1080,H=1920 example)
[v{i}n]zoompan=z='min(1.0+on*0.0009,1.12)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':
        d=1:s={W}x{H}:fps=30,trim=duration={dur},setpts=PTS-STARTPTS[v{i}m]
# motion=out  : z='max(1.12-on*0.0009,1.0)'   | pan-left : x='(iw-iw/zoom)*(1-on/({dur}*30))', z=1.08
# pan-right   : x='(iw-iw/zoom)*(on/({dur}*30))'  | subtle   : multiply zoom range by 0.5
# Clips: skip zoompan; apply subtle 1.03 punch-in only if motion != subtle
```

**Color grade chain** appended after motion (deterministic presets):

| Grade | Chain |
|---|---|
| `none` | — |
| `warm` | `eq=contrast=1.06:saturation=1.08:gamma=0.98,colorbalance=rs=0.03:gs=0.02:bs=-0.03` |
| `teal` | `eq=contrast=1.08:saturation=1.05:gamma=0.98,colorbalance=rs=-0.03:gs=0.02:bs=0.05` |
| `noir` | `hue=s=0,eq=contrast=1.18:brightness=-0.02:gamma=0.96` |
| `vivid` | `eq=contrast=1.10:saturation=1.22:gamma=0.99` |

**Transitions between consecutive segments** — `T` = transition duration from `pacing` (`relaxed 0.45`, `balanced 0.30`, `punchy 0.18`), `offset_k = Σ_{j≤k} dur_j − k·T`:

| Storyboard transition | Implementation |
|---|---|
| `soft cut` / `match cut` | `concat=n=N:v=1:a=0` (no overlap) |
| `fade` | `xfade=transition=fade:duration=T:offset=offset_k` |
| `whip pan` | `xfade=transition=wiperight` (or `wiperleft` by scene direction):`duration=T:offset=offset_k` |
| `flash cut` | `fade=t=out:st=dur_k−T/2:d=T/2:color=white` on segment k then `fade=t=in:st=0:d=T/2:color=white` on k+1, then `concat` |
| `zoom punch` | `xfade=transition=zoomin:duration=T:offset=offset_k` |

Because `xfade` requires identical pixel formats and time bases, each segment ends with `settb=AVTB,setpts=PTS-STARTPTS` before crossfading. Chain form:

```text
[v0m][v1m]xfade=transition=fade:duration=0.3:offset=5.5[x1];
[x1][v2m]xfade=transition=fade:duration=0.3:offset=10.9[x2]; ...
```

**Burn captions & final canvas:**

```text
[xN]ass=filename=captions.ass:fontsdir=/app/fonts[vfinal]
```

**Audio graph** (inputs: voice clips `{v_i}.mp3`, music `music.mp3`, SFX `sfx_k.wav`):

```text
# Voice per scene, delayed to scene start (ms)
[{v_i}:a]aresample=48000,aformat=channel_layouts=stereo,adelay={start_ms}|{start_ms}[vo{i}];
[vo0][vo1]...[voN]amix=inputs=N:normalize=0,volume=1.0,asplit=2[voMix][voKey];

# Music bed: trim/loop, fade, duck under voice
[mus:a]atrim=duration={total},asetpts=PTS-STARTPTS,aresample=48000,aformat=channel_layouts=stereo,
volume={musicVolume},afade=t=in:st=0:d=0.8,afade=t=out:st={fadeOutStart}:d=1.2[musT];
[musT][voKey]sidechaincompress=threshold=0.045:ratio=8:attack=15:release=350:makeup=1[musDuck];

# SFX hits (optional)
[sfx{k}:a]aresample=48000,aformat=channel_layouts=stereo,volume=0.5,adelay={at_ms}|{at_ms}[s{k}];

# Final mix + loudness normalization
[voMix][musDuck][s0]...amix=inputs=M:normalize=0:dropout_transition=0,
loudnorm=I=-14:TP=-1.0:LRA=11:print_format=json,aresample=48000,alimiter=limit=0.891[aout]
```

`music = none` skips the music branch and `sidechaincompress`. Ducking only when VO exists in the scene; music-only gaps (`vo` empty) are rendered by leaving space in `voMix` timing.

**Complete command (1080p vertical draft, 6 scenes):**

```bash
ffmpeg -y -hide_banner -nostdin -loglevel error -stats -progress pipe:1 \
  -loop 1 -t 5.8 -i /tmp/jobs/job_x/sc_01.png \
  -loop 1 -t 4.9 -i /tmp/jobs/job_x/sc_02.png \
  ... \
  -i /tmp/jobs/job_x/vo_01.mp3 ... -i /tmp/jobs/job_x/vo_06.mp3 \
  -stream_loop -1 -i /tmp/jobs/job_x/music.mp3 \
  -i /tmp/jobs/job_x/sfx_01.wav \
  -filter_complex_script /tmp/jobs/job_x/filter.txt \
  -map "[vfinal]" -map "[aout]" \
  -c:v libx264 -preset veryfast -crf 20 -profile:v high -pix_fmt yuv420p \
  -r 30 -g 60 -keyint_min 30 -sc_threshold 0 \
  -c:a aac -b:a 192k -ar 48000 -ac 2 \
  -t 53.2 -movflags +faststart -max_muxing_queue_size 2048 \
  -threads 2 /tmp/jobs/job_x/draft.mp4
```

Notes: `-filter_complex_script` avoids argv length limits for 10-scene timelines; `-nostdin` prevents FFmpeg from consuming worker stdin; `-t {total}` caps output duration against `-stream_loop -1` music.

### 4.5 Progress parsing & verification

- Parse `-progress pipe:1` key=value lines (`out_time_us`/`out_time_ms`, `frame`, `speed`, `progress=continue|end`). Map encode time to the `Encoding H.264 / AAC (72–95)` range; log `speed` for ETA.
- On exit code ≠ 0: capture last 4 KB of stderr (PII-free), store in `job_attempts.error_message` (truncated) and a log artifact in worker logs keyed by `jobId`; emit `RENDER_FAILED` unless retryable cause (see §5).
- **Verification with ffprobe (mandatory before marking ready):**

```bash
ffprobe -v error -print_format json -show_format -show_streams draft.mp4
```

Assertions: video stream `codec_name=h264`, exact `width`/`height`, `r_frame_rate=30/1`, `pix_fmt=yuv420p`; audio stream `aac`, `sample_rate=48000`, `channels=2`; `format.duration` within ±0.2 s of timeline `durationSec`; file size > 100 KB and < cap. Then extract poster: `ffmpeg -ss {t=1.0 or coverFrame} -i draft.mp4 -frames:v 1 -q:v 3 poster.jpg`.

- Post-processing: write `captions.srt` (UTF-8, CRLF-free), upload `draft.mp4`, `poster.jpg`, `captions.srt` to storage, insert `assets`, compute `sha256` checksum stored in `assets.checksum`.

### 4.6 Encode profiles

| Profile | Used for | Resolution | Preset | CRF / bitrate | Audio | Notes |
|---|---|---|---|---|---|---|
| `draft` | `edit.render kind=draft` | Long edge per aspect at 1080-class (1080×1920, 1920×1080, 1080×1080, 1080×1350) | `veryfast` | CRF 20 | AAC 192k | Default preview + source for most exports |
| `final` (P1) | `edit.render kind=final` | same canvas | `medium` | CRF 18 | AAC 256k | Higher-quality master for 4K exports / Studio plan |
| `export-720p` | Export 720p | 720×1280 / 1280×720 / 720×720 / 720×900 | `veryfast` | CRF 21 | AAC 160k | Free plan maximum |
| `export-1080p` | Export 1080p | 1080×1920 / 1920×1080 / 1080×1080 / 1080×1350 | `faster` | CRF 19 | AAC 192k | Default paid export |
| `export-4k` | Export 4K (upscaled unless source ≥ 2160) | 2160×3840 / 3840×2160 / 2160×2160 / 2160×2700 | `fast` | CRF 17 + `maxrate 45M bufsize 90M` | AAC 192k | `upscaled` flag policy §6.3 |

All profiles: `-pix_fmt yuv420p`, `-r 30`, GOP 2 s (`-g 60`), `-profile:v high -level 4.2` (4K: level 5.1), `+faststart`, audio 48 kHz stereo; even dimensions enforced. Expected bitrates: 720p ≈ 3–5 Mbps, 1080p ≈ 6–10 Mbps, 4K ≈ 25–40 Mbps.

---

## 5. Retry, fallback & failure-classification policy

### 5.1 Error classification

| Class | Codes / signals | Retry? | Handling |
|---|---|---|---|
| Transient provider | HTTP 429, 500–504, timeouts, connection reset, provider "overloaded" | Yes | Same-candidate retry with backoff; after 2 failures switch to fallback candidate |
| Provider content refusal | 400 content_policy / safety block | **No** (same prompt) | One prompt-sanitized retry if the refusal mentions fixable trigger; then `MODERATION_BLOCKED` or `QUALITY_CHECK_FAILED` surfaced to user with guidance |
| Deterministic input error | 400 validation, `REFERENCE_NOT_PERMITTED`, `SCRIPT_NOT_APPROVED`, `PLAN_LIMIT`, `INSUFFICIENT_CREDITS` | No | Fail immediately; no provider retry |
| Output invalid | Schema validation fails after repair round; FFmpeg verification fails | Yes (bounded) | `ENGINE_INVALID_OUTPUT` → one full regeneration attempt, then terminal |
| Render failure | FFmpeg non-zero exit due to OOM/disk/transient fs; provider file download 5xx | Yes (bounded) | `RENDER_FAILED`; retry from checkpoint; if OOM (exit 137) halve FFmpeg `-threads` / lower `x264` preset one step on next attempt |
| Timeout | Job wall clock exceeded | Yes (1 retry for `production.clip` via providerJobId; no blind retry for `edit.render`) | `JOB_TIMEOUT` |
| Client cancel | `cancel_requested` | No | `canceled` |

### 5.2 Backoff

Custom BullMQ backoff `delay = min(cap, base · factor^(attemptsMade − 1)) · (0.5 + random·0.5)`:

| Kind group | Base | Factor | Cap | Notes |
|---|---|---|---|---|
| `analysis.*`, `script.*`, `character.turnaround` | 2 s | 2 | 30 s | Also honors `Retry-After` header: `delay = max(backoff, Retry-After·1000)` |
| `production.frames` | 3 s | 2 | 45 s | |
| `production.clip` | 10 s | 2.5 | 180 s | Video providers can be slow to recover; long poll intervals before retry |
| `edit.render`, `export.*` | 5 s | 2 | 60 s | Most failures are non-retryable format/OOM issues; see §5.1 |
| `maintenance.*` | 5 s | 2 | 60 s | |

### 5.3 Candidate fallback chain

The model router ([03 §5.2](./03-architecture.md)) walks an ordered candidate list per engine. A candidate is skipped for the rest of the job once it fails with a provider error; a circuit-breaker open state skips it immediately. If all candidates fail → `PROVIDER_UNAVAILABLE`. Specific chains:

| Engine | Chain (default config keys) |
|---|---|
| Content DNA / Trend / AI Director (LLM) | `anthropic/claude-sonnet` → `openai/gpt` → `google/gemini` |
| Character turnaround / keyframes (image) | `openai/gpt-image` → `google/imagen` → `bfl/flux` |
| Scene clips (video) | `google/veo-fast` → `kling/standard` → fallback to `still_motion` (always succeeds) |
| Voice (TTS) | `elevenlabs/premium` (Premium voices) → `openai/tts` (Standard voices primary) |
| Alignment (STT) | provider-native timestamps → `deepgram/align` → estimate from character count (degraded timing warning) |

Lookup order is defined in `ENGINE_MODELS` config ([03 §7](./03-architecture.md)); the actual provider shortlist is justified in [09](./09-tech-comparisons.md).

### 5.4 Dead-letter & operator recovery

- BullMQ `removeOnFail: false` keeps failed payloads; the DB `jobs` table is the operable source. Admin endpoints `GET /admin/jobs?status=error`, `POST /admin/jobs/:jobId/requeue` ([05 §8](./05-api.md)) re-enqueue from checkpoint after the root cause (e.g., provider key rotated) is fixed.
- Automatic DLQ alert: > 20 terminal failures per kind per hour, or failure rate > 5% over 15 min → PagerDuty/Slack alert with sample `jobId`s.
- Credit settlement always runs on terminal failure via outbox event `job.failed` consumed by the billing module (idempotent ledger key `settle:{jobId}`).

---

## 6. Multi-platform export system

### 6.1 Export presets

Preset catalogue is seeded in DB and served via `GET /api/v1/meta/export-presets`; ids match [06 §7.1](./06-ai-engines.md).

| Preset | Platform | Aspect | Dimensions (720p / 1080p / 4K) | FPS | Max duration guidance | Safe areas (top / bottom / right) | Notes |
|---|---|---|---|---|---|---|---|
| `youtube` | YouTube | 16:9 | 1280×720 / 1920×1080 / 3840×2160 | 30 | none (advisory ≤ 12 h) | 5% / 5% / 5% | H.264 High, AAC 192k, faststart |
| `youtube-shorts` | YouTube Shorts | 9:16 | 720×1280 / 1080×1920 / 2160×3840 | 30 | ≤ 180 s | 12% / 20% / 8% | Source vertical passes through |
| `tiktok` | TikTok | 9:16 | 720×1280 / 1080×1920 / 2160×3840 | 30 | ≤ 600 s | 10% / 22% / 18% | Captions constrained inside safe area |
| `reels` | Instagram Reels | 9:16 | 720×1280 / 1080×1920 / 2160×3840 | 30 | ≤ 90 s advisory (warn above) | 12% / 24% / 10% | Center 80% for text |
| `ig-feed` | Instagram Feed | 1:1 | 720×720 / 1080×1080 / 2160×2160 | 30 | ≤ 60 s advisory | 8% / 18% / 8% | Center-weighted reframe |
| `facebook` | Facebook | 16:9 (or 9:16 / 1:1) | per aspect | 30 | ≤ 240 min | 8% / 15% / 8% | Default 16:9 |

Aspect adaptation policies are specified in [06 §7.2](./06-ai-engines.md): same-aspect pass-through re-encode; 16:9→9:16 composition-aware crop; 9:16→16:9 blurred-background pillarbox by default; any→1:1 center-weighted crop; captions always re-rendered in target canvas.

### 6.2 Render path selection

`export.render` loads the source `edit_render` (`timeline` + assets) and picks one of two paths:

| Condition | Path |
|---|---|
| Target aspect ≠ source canvas aspect, **or** captions enabled and target canvas differs, **or** source is `kind=final` and target > source | **Re-render from timeline** at target canvas: reframe filter per scene + regenerate ASS at target size + same audio graph (voice/music cached), encode with export profile |
| Same aspect and target resolution ≤ source canvas resolution | **Transcode from draft**: `-i draft.mp4 -vf scale={W}:{H}:flags=lanczos` + audio copy (`-c:a copy`) except 720p (re-encode AAC 160k for size) — fastest path |

Reframe filters for re-render path (target W×H):

```text
# Crop policy (default for 16:9 -> 9:16, any -> 1:1)
scale={W}:{H}:force_original_aspect_ratio=increase:flags=lanczos,crop={W}:{H},setsar=1

# Blurred pillarbox policy (default 9:16 -> 16:9, or platform_meta.reframe="pad")
split=2[a][b];
[b]scale={W}:{H}:force_original_aspect_ratio=increase:flags=bicubic,crop={W}:{H},boxblur=24:8,eq=brightness=-0.06[bg];
[a]scale={W}:{H}:force_original_aspect_ratio=decrease:flags=lanczos[fg];
[bg][fg]overlay=(W-w)/2:(H-h)/2,setsar=1
```

The blur-pad path is applied per scene segment before zoompan/transitions so scene transitions stay consistent. Cover cropping offsets come from `platform_meta.cropFocus` (`center` default, `top`, `left`, `right`, or per-scene `camera` hint mapped from the storyboard).

### 6.3 Resolution honesty (4K policy)

1. `native_resolution` = highest native resolution among the source timeline assets: keyframes are generated at 1080-class (or 2K if provider offers), clips at 720p/1080p per plan. `edit_renders` stores `width/height`; `exports.native_resolution` is set from the source canvas (e.g. `1080p`).
2. `upscaled = targetLongEdge > sourceLongEdge`. When true:
   - FFmpeg path: `scale={W}:{H}:flags=lanczos,unsharp=5:5:0.6:5:5:0.0` (re-render path) or `-vf scale=...(lanczos),unsharp=...` (transcode path), profile `export-4k`.
   - `exports.platform_meta.processingNote = "Upscaled from 1080p — not native 4K"`, `exports.upscaled = true`.
   - API returns `upscaled: true`; `ExportRecord` UI shows an "Upscaled 4K" badge with tooltip. Never label it "Native 4K".
3. 4K requires `plans.max_resolution = '4K'` (Studio) and feature flag `upscale_4k`; 4K clip generation (native) is out of scope for v1 — flagged as limitation in [08 §8](./08-security-billing-compliance.md).
4. Optional P2 upscaler provider (e.g. Topaz-class / diffusion upscaler) plugs into the same policy: quality tier `upscale=ai` still sets `upscaled=true`, with `processingNote` naming the upscaler.

### 6.4 Watermark & branding

- Free/Starter plans: a small semi-transparent brand mark (bottom-right inside safe area, 4% of canvas height, ASS overlay baked in during export only — drafts stay clean except preview watermark) unless `features.watermark_free = true`.
- Creator/Studio: no watermark; workspace brand kit (logo asset, optional end-card) is P2.

### 6.5 Platform metadata, file naming & bundles

- `platform_meta` (stored on `exports`, editable via `PATCH /exports/:eid` — P1): `{ title, description, hashtags[], coverFrameSec, reframe, safeArea, processingNote?, provenance, suggestions: { title, description, hashtags } }`. Suggestions derive only from the approved script (title ≤ 70 chars default / 100 for YouTube, description with hook + CTA, 3–8 hashtags).
- File name: `origyn-{projectId}-{presetId}-{aspectNoColon}x{resolution}.mp4` (e.g. `origyn-prj_01JB2-tiktok-9x16-1080p.mp4`). ZIP bundles: `origyn-{projectId}-bundle-{yyyymmdd}.zip` with structure `exports/*.mp4`, `captions/*.srt`, `metadata.json`, `LICENSES.txt`.
- `export.bundle` runs with a streaming ZIP writer (archiver), uploading via multipart to R2; bundle record stored as `assets.kind = 'archive'` with `purge_after` following plan retention; bundles expire after 24 h regardless of plan (re-creatable).
- Validation warnings returned in `platform_meta.warnings[]`: duration over platform advisory, caption line overflow, text in unsafe zone, loudness deviation > 1 LU, aspect mismatch, 4K upscale notice.
- Downloads: `GET /exports/:eid/download` issues a 302 to a signed R2 GET URL valid ≤ 15 min with `Content-Disposition: attachment`; downloads are audit-logged (`export.download`).

### 6.6 Export lifecycle

```mermaid
stateDiagram-v2
    [*] --> queued: POST /projects/:id/exports (credits reserved)
    queued --> rendering: worker starts
    rendering --> ready: ffprobe verify + upload OK
    rendering --> error: terminal failure (credits settled/refunded)
    error --> queued: POST /exports/:eid/retry
    ready --> [*]: asset purged at purge_after (row retained as expired)
    queued --> canceled: job canceled
    rendering --> canceled: job canceled
```

`exports.status` enum (`queued|rendering|ready|error|canceled`) matches [04 §4.5](./04-data-model.md); the aggregated `Project` JSON maps `rendering → 'rendering'`, `error → 'error'` for `ExportRecord.status` parity with the UI.

---

## 7. Cloud storage & media management

### 7.1 Buckets & key layout

Default provider: **Cloudflare R2** (S3-compatible; zero egress) with a single private bucket per environment (`origyn-prod-media`), plus optional staging. Nothing is publicly readable; previews and downloads use short-lived signed URLs (or CDN signed tokens).

| Prefix | Contents | Lifecycle |
|---|---|---|
| `ws/{workspaceId}/upload/{yyyy}/{mm}/{ulid}.{ext}` | Character reference uploads (post-EXIF strip) | Life of character |
| `ws/{workspaceId}/character/{yyyy}/{mm}/{ulid}.{ext}` | Generated turnaround refs, processed portraits | Life of character |
| `ws/{workspaceId}/keyframe/{yyyy}/{mm}/{ulid}.png` | Scene keyframes + thumbs (`-thumb.webp`) | `purge_after` per plan; GC if no ready render references it after 7 days |
| `ws/{workspaceId}/clip/{yyyy}/{mm}/{ulid}.mp4` | Scene clips | same as keyframes |
| `ws/{workspaceId}/voice/{yyyy}/{mm}/{sha1(voiceId|text|rate)}.mp3` | TTS cache (content-addressed, dedup across projects in same workspace) | GC after 90 days unreferenced |
| `ws/{workspaceId}/music/{yyyy}/{mm}/{ulid}.mp3` | Uploaded music (P2) / cached catalogue copies | Life of workspace |
| `ws/{workspaceId}/draft/{yyyy}/{mm}/{ulid}.mp4` | Draft renders, posters (`-poster.jpg`), `captions.srt` | Superseded drafts kept 7 days then purged; referenced latest kept per plan |
| `ws/{workspaceId}/export/{yyyy}/{mm}/{ulid}.mp4` | Final exports | Plan retention: Free 7 d, Starter 30 d, Creator 90 d, Studio 365 d |
| `ws/{workspaceId}/export/{yyyy}/{mm}/{ulid}.zip` | Bundles | 24 h |
| `ws/{workspaceId}/brand/{yyyy}/{mm}/{ulid}.png` | Logos/brand kit (P2) | Life of workspace |
| `catalog/music/*`, `catalog/sfx/*`, `catalog/fonts/*` | Licensed shared catalogue (owned by Origyn) | Static, versioned |
| `tmp/{jobId}/*` | Multipart staging / partial uploads | Bucket rule: abort incomplete multipart > 1 day, delete prefix > 1 day |

`assets.storage_key` always stores the full key; object metadata carries `assetId`, `workspaceId`, `projectId`, `jobId`, `checksumSha256`, `aiGenerated`, `mime`.

### 7.2 Uploads

1. Client asks `POST /assets/uploads { kind, fileName, mime, bytes }`.
2. Server validates mime ∈ allowlist, size caps ([05 §7](./05-api.md)), workspace quota (plan storage), responds with presigned `PUT` (15 min TTL, `Content-Type` and `Content-Length` conditions, checksum header).
3. Client uploads directly to R2 (CORS allows `PUT` from configured web origins only).
4. `POST /assets/uploads/:assetId/complete { checksum }`: server HEADs the object, verifies size/checksum, sniffs magic bytes, decodes with `sharp` (libvips) to reject polyglots/decompression bombs (`limitInputPixels`), strips EXIF/GPS (re-encode), resizes to ≤ 2048 px longest edge, stores processed object, marks `assets.ready`. Any failure → delete object, `422 VALIDATION_ERROR`.
5. Character image upload endpoint (`POST /projects/:id/character/image`) remains as a server-side multipart convenience path for parity with the current frontend; it performs the same processing pipeline in-process and is capped at 14 MB.

### 7.3 Delivery & security

| Item | Policy |
|---|---|
| Signed URL TTL | Uploads 15 min; asset downloads ≤ 15 min; draft preview ≤ 60 min (signed CDN URL/cookie); SSE none |
| Preview streaming | CDN (Cloudflare) in front of R2 custom domain with signed URL or token; `Range` requests supported for video scrubbing |
| Access check | Every signed-URL issuance first authorizes the caller against workspace membership and resource state; signed URLs are never guessable and not logged in full |
| Encryption | TLS in transit; R2/S3 SSE at rest (provider-managed); Postgres volume encryption at rest; secrets in cloud secret manager |
| Content integrity | `assets.checksum` verified after worker downloads inputs from storage; provider outputs downloaded over HTTPS to temp dir, checked with `ffprobe`/`sharp`, then uploaded |
| CORS | Buckets allow only `PUT/GET/HEAD` from configured web origins; no wildcard; no `DELETE` from browsers |
| Provider terms | Provider-generated files are downloaded to our storage within provider TTL (many providers expire URLs after 24–72 h); provider URLs are never exposed to end users |
| Antivirus | ClamAV scan for uploads > 1 MB or all non-image assets (P1); images validated by full decode at minimum |

### 7.4 Lifecycle, quotas & GC

- **`purge_after`** is set at asset creation from the workspace plan (`features.retention_days`) and updated when a plan changes (extend only; never shorten existing ready exports retroactively except on downgrade at period end — emails notify before purge).
- **`asset.gc` job** (hourly): selects `assets` where `purge_after < now()` and not referenced by an in-flight job; deletes objects in batches of 500 (`DeleteObjects`), soft-deletes rows (`deleted_at`, `storage_key` retained for audit), and deletes unreferenced `tmp/` prefixes.
- **Orphan sweep**: weekly, remove objects under `ws/` with no matching `assets` row older than 24 h (upload failures).
- **Storage quotas** (per workspace, soft-checked at upload; over-quota blocks new uploads/renders but keeps downloads):

| Plan | Included storage | Export retention | Max concurrent jobs |
|---|---|---|---|
| Free | 1 GB | 7 days | 1 |
| Starter | 25 GB | 30 days | 2 |
| Creator | 100 GB | 90 days | 4 |
| Studio | 500 GB | 365 days | 8 |

(Plan pricing and credits in [10 §5](./10-costs-optimization.md).)

### 7.5 Backup & disaster recovery

| Asset class | Backup | RPO / RTO |
|---|---|---|
| Postgres | Managed daily snapshots + PITR (7 days MVP, 30 days prod) | RPO ≤ 5 min / RTO ≤ 1 h |
| R2 media | Versioning disabled (cost); user uploads and exports are best-effort protected by cross-region replication (P2). Generated artifacts (keyframes, clips, voice, drafts) are **reproducible** from Postgres state + prompts within provider/model retention limits | RPO best-effort; RTO ≤ 2 h re-render |
| Redis | Not persisted as source of truth; AOF optional; rebuilt from DB via reaper/outbox | RPO 0 (state in Postgres) |
| Secrets/config | IaC + secret manager versioning | — |

Re-render reproducibility caveat: because third-party image/video models are not deterministic across model versions, regenerated artifacts after a provider-side loss may differ visually from the original. Export files are the durable deliverables and should be backed up (R2 replication) on Studio; documented as a limitation in [08 §8](./08-security-billing-compliance.md).
