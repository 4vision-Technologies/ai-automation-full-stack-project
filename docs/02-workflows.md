# 02 — User Journeys, Application Workflows & State Machines

This document defines how users move through Origyn Studio and how work flows through the system. It is the behavioral contract for frontend, backend and workers.

Related: [01 PRD](./01-prd.md) · [03 Architecture](./03-architecture.md) · [05 API](./05-api.md) · [07 Jobs & Rendering](./07-jobs-rendering-exports.md)

---

## 1. End-to-end journey map

```mermaid
journey
    title Creator journey — reference to multi-platform export
    section Research
      Sign up and open workspace: 4: Creator
      Paste reference URL: 5: Creator
      Review Content DNA report: 4: Creator
      Pick or type a content idea: 4: Creator
    section Content Studio
      Cast or upload AI character: 4: Creator
      Review and edit storyboard: 4: Creator
      Approve storyboard: 5: Creator
      Generate scene keyframes/clips: 3: Creator
    section Production
      Tune edit settings and render draft: 4: Creator
      Preview simulated draft player: 4: Creator
    section Export
      Choose platform presets and resolutions: 4: Creator
      Download ready MP4s: 5: Creator
```

---

## 2. Personas & primary journeys

### J1 — Maya (solo creator): first video in under 25 minutes

1. **Landing → Sign up** (magic link or Google). Workspace auto-created with Free credits.
2. **Dashboard** → "New project".
3. **Step 01 Reference URL**: pastes `https://www.youtube.com/@TheStoicEdge`. System detects `youtube`, validates, shows compliance chip ("Public metadata · no media downloaded").
4. Analysis runs in browser (job progress with phases: `resolve_source → fetch_metadata → content_dna → trend_discovery`).
5. **Step 02 Content DNA**: reads report (niche, audience, hooks, structure, editing language, score 92/100, viral factors, opportunities). Confidence/source note shown.
6. **Step 03 Trend Discovery**: reviews 4 original ideas; selects one; optionally opens "Custom topic".
7. **Step 04 AI Character**: picks preset *Atlas* (or uploads 1–4 portraits). Completeness chip suggests adding 3/4 and side views. Saves → identity lock token created (e.g. `atlas-8F3A1`).
8. **Step 05 Script & Storyboard**: AI Director returns 6 scenes (~53 s) with VO, on-screen text, camera/motion/transition/SFX. Maya edits scene 2 text and regenerates only scene 5 with instruction "shorter, more urgent". Taps **Approve storyboard**.
9. **Step 06 Scene Generation**: keyframes for 6 scenes generate in parallel; default hybrid mode (`still_motion`). Maya retakes scene 3 background. Optionally switches scene 1 & 6 to `image_to_video`.
10. **Step 07 Auto Video Edit**: picks voice, music `cinematic`, captions `bold`, pacing `balanced`, grade `warm`. Render draft → progress phases → preview player (simulated motion preview of final cut).
11. **Step 08 Multi-Platform Export**: selects TikTok 9:16 1080p + YouTube Shorts 9:16 + YouTube 16:9. Each export is a job; rows show status/dims/size; download becomes available; toast confirms. Credit usage summary shown.

### J2 — Daniel (agency editor): reuse a branded character across clients

1. Signs in to workspace **Acme Agency**; role `admin`; invites 2 editors.
2. Client A project: creates character **"Nova"** with 4 angle refs + uploaded logo accent → saved to **Character Library**.
3. For Client A's second video: New project → after idea selection, picks Nova from library (no re-upload) → identity lock identical → consistent look.
4. Uses **instruction-driven script regeneration** to match client tone; approves; generates clips; exports 4 platform variants.
5. Opens **Usage** dashboard: sees per-project cost, credits consumed, provider mix; checks remaining workspace credits before batching 10 exports.
6. Viewer role (client) is invited to review storyboard read-only and download exports.

### J3 — Priya (growth marketer): custom topic with approval gate

1. Starts from a blog topic ("hydration at work") → enters custom topic in Step 03; engine builds idea card.
2. Her manager (role `editor`) opens the same project: edits scene 4 VO and CTA; comments are not part of MVP (P2).
3. Manager approves storyboard (recorded: user + time + version).
4. Export for Instagram Reels + Facebook Feed (1:1). Review link/zip downloaded.

### J4 — Sam (workspace admin / ops): control spend and failures

1. Admin dashboards: job health (running/queued/failed), provider latency/error rates, spend vs cap.
2. A failed scene clip appears in **Jobs → Failed** with error code `PROVIDER_RATE_LIMITED` (retries exhausted) and partial assets intact. Sam clicks **Retry**; job resumes from checkpoint, charging only the missing scene.
3. Configures workspace COGS cap and retention policy; reviews audit log for member role changes.

---

## 3. Studio step flow (frontend routes)

Routes mirror the existing app (`/studio/:projectId/:step`) so the current UI can be reused:

| Step | Route key | Entry condition (unlocked) | Artifact produced | Engine |
|---|---|---|---|---|
| 01 Reference URL | `reference` | Always | `reference_sources` row + analysis job | Content DNA (triggered) |
| 02 Content DNA | `dna` | DNA report exists | `dna_reports` | 01 Content DNA Engine |
| 03 Trend Discovery | `ideas` | DNA exists | `ideas` + `selectedIdeaId` | 02 Trend Discovery Engine |
| 04 AI Character | `character` | Idea selected | `characters` + `character_assets` + identity lock | 03 Character Consistency Engine |
| 05 Script & Storyboard | `script` | Character saved | `scripts` + `scenes` (status `draft` → `approved`) | 04 AI Director Engine |
| 06 Scene Generation | `production` | Storyboard approved | `scene_renders` (keyframe / clip / voice) | 05 AI Video Generation Engine |
| 07 Auto Video Edit | `edit` | All scenes have at least a keyframe | `edit_renders` (draft) | 06 Automated Video Editing Engine |
| 08 Multi-Platform Export | `export` | Draft render ready | `exports` | 07 Platform Optimization Engine |

> Deviation note: the current mockup unlocks step 06 once the script exists and allows draft render once production is ready. In production, **approval** is the explicit gate: `script.status = approved` before `production` unlocks (FR-SCR-03).

---

## 4. Project state machine

A project has a persisted `stage` (for UI continuity) plus a derived `status`. Stages are monotonic for the happy path, but any upstream change invalidates downstream artifacts explicitly (with confirmation).

```mermaid
stateDiagram-v2
    [*] --> draft
    draft --> analyzing : submit reference URL
    analyzing --> analysis_failed : job error
    analysis_failed --> analyzing : retry
    analyzing --> dna_ready : DNA + ideas ready

    dna_ready --> idea_selected : choose idea / custom topic
    idea_selected --> character_ready : save character (lock created)

    character_ready --> script_ready : generate storyboard
    script_ready --> script_ready : edit / regenerate
    script_ready --> script_approved : approve storyboard

    script_approved --> generating_scenes : start production
    generating_scenes --> scenes_ready : all keyframes (and clips) ready
    generating_scenes --> generating_scenes : retake single scene
    scenes_ready --> rendering_draft : render draft

    rendering_draft --> draft_ready : edit render done
    draft_ready --> draft_ready : re-render with new settings

    draft_ready --> exporting : create export
    exporting --> exported : all requested exports ready
    exported --> exporting : additional exports

    idea_selected --> dna_ready : change reference (invalidates downstream)
    character_ready --> idea_selected : change idea (invalidates script+)
    script_ready --> character_ready : change character (invalidates script+)
    generating_scenes --> script_approved : edit storyboard (invalidates scenes+)
    draft_ready --> scenes_ready : retake scene (invalidates draft+)
```

### 4.1 Invalidation matrix (upstream change → what is cleared)

| Change at | Cleared (soft-deleted, restorable via version where noted) | Kept |
|---|---|---|
| Re-analyze reference | ideas (replaced), character binding kept, script, scenes, scene renders, edit renders, exports | reference, character |
| Select different idea / custom topic | script, scenes, scene renders, edit renders, exports | DNA, character |
| Save changed character | scripts/scenes versions cleared (except archived), scene renders, edit renders, exports | DNA, idea |
| Edit storyboard after approval | approval flag, scene renders for changed scenes (content hash changed), edit renders, exports | unaffected scene renders |
| Retake scene clip/keyframe | edit renders, exports | all other scene renders |
| Change edit settings | edit renders (draft), exports | scene renders |
| Change export preset/aspect | only that export | draft, other exports |

**Rule:** downstream artifacts are never silently destroyed — they are soft-deleted (`deleted_at`) for 30 days unless storage retention says otherwise, and the UI asks for confirmation with a clear summary of what will be regenerated.

---

## 5. Detailed workflows

### 5.1 Phase 1 — Reference analysis workflow

```mermaid
sequenceDiagram
    actor U as Creator
    participant W as Web App
    participant A as API (NestJS)
    participant Q as Queue (BullMQ)
    participant R as Research Worker
    participant E1 as Content DNA Engine
    participant E2 as Trend Discovery Engine
    participant DB as Postgres
    participant LLM as LLM Provider

    U->>W: Submit URL
    W->>A: POST /api/v1/projects { referenceUrl }
    A->>A: validate URL + platform + compliance check
    A->>DB: create project (stage=analyzing)
    A->>Q: enqueue analysis.dna {projectId}
    A-->>W: 202 { project, jobId }
    W->>A: GET /api/v1/jobs/:id/events (SSE)
    R->>DB: fetch source metadata (oEmbed / permitted public metadata)
    R->>E1: run(contentDnaEngine)
    E1->>LLM: structured prompt (patterns only)
    LLM-->>E1: JSON -> zod validate
    E1-->>R: Dna + confidence + rationale
    R->>DB: save dna_report, engine_run(cost)
    R->>Q: enqueue analysis.trends {projectId}
    R-->>W: progress 55% -> done
    E2->>LLM: trend scan + idea generation from DNA
    E2-->>R: ideas[] (validated, originality screened)
    R->>DB: save ideas, update project stage=dna_ready
    R->>A: emit job event done
    W->>U: DNA report + idea cards
```

**Failure paths:**
- Metadata fetch fails (private/deleted/blocked): analysis proceeds with URL-derived signals only; `dna_report.confidence = "low"` and UI banner explains. No retry storm.
- LLM schema validation fails: one repair retry with schema feedback; then a second generation attempt; then job fails with `ENGINE_INVALID_OUTPUT` and user-visible "Retry analysis".
- Provider 429/5xx: retry per policy (see [07 §5](./07-jobs-rendering-exports.md)).

### 5.2 Phase 2 — Character workflow

```mermaid
flowchart TD
    A[Open AI Character step] --> B{Preset or upload?}
    B -->|Preset| C[Load preset profile + art]
    B -->|Upload| D[Validate file: image/*, <=14MB]
    D --> E[Strip EXIF, resize <=2048px, store asset]
    E --> F[Suggest missing angles: 3/4, side, back]
    C --> G[Save character]
    F --> G
    G --> H[Character Consistency Engine lock]
    H --> I[Return identity token + attributes + rules]
    I --> J[Persist character + assets]
    J --> K{Scripts exist?}
    K -->|Yes| L[Warn: downstream script/scenes/exports will be cleared]
    L --> G
    K -->|No| M[Unlock Script & Storyboard]
```

**Character data rules:** a character must have `name` (≥2 chars), one anchor source (preset or primary upload), voice (from catalogue or consented clone), accent colour, up to 6 traits. Optional multi-angle assets with kinds `front | three_quarter | side | back | full_body | expression`.

### 5.3 Phase 2 — Script & storyboard approval workflow

```mermaid
flowchart LR
    A[Generate storyboard] --> B[AI Director: 6 scenes JSON]
    B --> C[Schema validation + originality screen]
    C --> D{Auto-checks pass?}
    D -->|No| B
    D -->|Yes| E[Storyboard editor]
    E --> F[Edit scene text / camera / duration]
    E --> G[Regenerate scene or script with instruction]
    G --> B
    F --> H[Approve storyboard]
    H --> I[script.status = approved, approved_by, approved_at]
    I --> J[Unlock Scene Generation]
```

**Auto-checks before showing draft:** scene count 4–10, no empty VO with duration > 0, durations 2.5–20 s, total ≤ 90 s for shorts, on-screen text ≤ 60 chars, banned-content moderation pass, originality overlap screen.

### 5.4 Phase 2/3 — Scene generation workflow (hybrid)

```mermaid
flowchart TD
    A[Start production] --> B{All scenes approved?}
    B -->|No| X[Block: approve storyboard first]
    B -->|Yes| C[Create production job flow]
    C --> D[For each scene: compute content hash]
    D --> E{Keyframe cached?}
    E -->|Yes| F[Reuse asset]
    E -->|No| G[Keyframe job: image provider + character refs]
    F --> H{Scene mode}
    G --> H
    H -->|still_motion| I[Mark clip = keyframe + motion params]
    H -->|image_to_video| J[Clip job: video provider, duration = scene.duration]
    H -->|stock| K[Stock job: licensed provider query]
    I --> L[Scene ready]
    J --> M{Clip provider success?}
    K --> L
    M -->|Yes| L
    M -->|No after retries| N[Fallback to still_motion] --> L
    L --> O{All scenes ready?}
    O -->|No| D
    O -->|Yes| P[project.stage = scenes_ready; unlock Auto Video Edit]
```

**Per-scene controls:** "Retake keyframe", "Retake clip", "Switch mode", "Use this time range" (trim). Each retake costs credits and is shown before confirmation.

### 5.5 Phase 3 — Draft render workflow

```mermaid
sequenceDiagram
    actor U as Creator
    participant W as Web App
    participant A as API
    participant Q as Queue
    participant ER as Edit/Render Worker
    participant TTS as Voice Provider
    participant OR as Object Storage
    participant DB as Postgres

    U->>W: Render draft (settings)
    W->>A: POST /projects/:id/edit/render {settings}
    A->>DB: estimate credits, check balance
    A->>Q: enqueue edit.render {projectId, settings, kind=draft}
    A-->>W: 202 { job, draftId }
    ER->>DB: load approved script + scene renders + character
    ER->>TTS: synthesize VO per scene (cached by voice+text hash)
    TTS-->>ER: audio files + word timestamps
    ER->>ER: build timeline JSON (transitions, motion, captions, music mix)
    ER->>ER: FFmpeg filter graph -> 1080x1920 H.264/AAC faststart
    ER->>OR: upload draft MP4 + poster + SRT
    ER->>DB: update edit_renders + assets + engine_runs (cost)
    ER-->>W: SSE progress phases -> done
    W->>U: MockPlayer/draft player ready
```

### 5.6 Phase 4 — Multi-platform export workflow

```mermaid
flowchart LR
    A[Draft ready] --> B[Pick presets: platform, aspect, resolution]
    B --> C[Platform Optimization Engine resolves target profile]
    C --> D[Credit estimate per export shown]
    D --> E[Create export records status=queued]
    E --> F[export.render jobs - parallel up to plan limit]
    F --> G{Export done?}
    G -->|Yes| H[Status ready: signed URL + metadata]
    G -->|Error retryable| F
    G -->|Fatal| I[status=error + reason + retry button]
    H --> J[Download single MP4 or all as ZIP]
    I --> K[User retries or changes preset]
```

**Export variants:** aspect adaptation follows the preset policy — 9:16 uses composition-aware crop with safe areas, 16:9 uses blurred-background pillarbox for vertical sources (or crop, per preset config), 1:1 center-weighted. Outputs record `nativeResolution` vs `outputResolution` to flag upscaled 4K.

---

## 6. Cross-cutting user experience states

| State | UI treatment | Backend behavior |
|---|---|---|
| **Optimistic lock / stale edit** | Banner "This project changed elsewhere — reload" | `PATCH` includes `expectedRev`; mismatch → `409 CONFLICT` with latest project |
| **Insufficient credits** | Modal with plan upgrade + cost breakdown | `402 PAYMENT_REQUIRED` error code `INSUFFICIENT_CREDITS` |
| **Job in progress** | Stepper progress + phase label + cancel button + live ETA | SSE events; cancel sets `cancel_requested` and worker aborts at safe checkpoint |
| **Job failed** | Inline error card with code + human message + retry | Error taxonomy with retryability; failed attempt stored |
| **Degraded provider** | Non-blocking banner "Video provider slow — using still-motion fallback" | Circuit breaker opened; fallback pipeline |
| **Workspace read-only (viewer)** | Edit controls hidden/disabled | `403 FORBIDDEN` on mutations |
| **Subscription past due** | Read-only workspace after grace period (7 days) | `402`/`403` gating on new jobs; downloads still allowed |
| **Project deleted** | Removed from lists; 30-day restore via support/admin | Soft delete cascade; GC job purges assets after retention |

---

## 7. Notifications & real-time events

| Event | Channel | Payload highlights |
|---|---|---|
| `job.progress` | SSE + job polling fallback | `jobId, kind, status, progress, phase, message` |
| `job.done` | In-app bell + email (opt-in) | `kind, projectId, artifactId, link` |
| `job.failed` | In-app bell + email (opt-in) | `kind, errorCode, message, retryable` |
| `credits.low` (≤ 10%) | In-app banner | `remaining, plan, resetAt` |
| `export.ready` | In-app toast + bell | `exportId, platform, fileName, bytes` |
| `subscription.*` | Banner + email | Status from Stripe webhook |

Polling contract remains supported (`GET /api/v1/jobs/:id`) for clients without SSE; both share the same job event stream.

---

## 8. Error taxonomy (user-facing)

| Code | HTTP | Retryable | User message | Operator action |
|---|---|---|---|---|
| `AUTH_REQUIRED` | 401 | no | Session expired, sign in again | — |
| `FORBIDDEN` | 403 | no | You don't have access to this action | — |
| `VALIDATION_ERROR` | 422 | no | Inline field errors | — |
| `NOT_FOUND` | 404 | no | Project not found | — |
| `CONFLICT` | 409 | no | Project changed elsewhere; reload | — |
| `INSUFFICIENT_CREDITS` | 402 | no | Not enough credits — upgrade or wait for reset | Billing support |
| `PLAN_LIMIT` | 402 | no | Upgrade required for this feature/resolution | Sales |
| `REFERENCE_UNREACHABLE` | 422 | yes (user retries) | Could not read that URL — check it is public | Support checks source |
| `REFERENCE_NOT_PERMITTED` | 422 | no | This source cannot be analyzed under platform terms | Compliance |
| `ENGINE_INVALID_OUTPUT` | 502 | yes | AI returned an unexpected result — retry | Check eval logs |
| `PROVIDER_RATE_LIMITED` | 503 | yes | AI service busy — retrying automatically | Monitor provider quotas |
| `PROVIDER_UNAVAILABLE` | 503 | yes | AI service temporarily unavailable | Circuit breaker/fallback |
| `RENDER_FAILED` | 500 | yes | Video render failed — retry from checkpoint | Inspect worker logs/FFmpeg stderr |
| `JOB_TIMEOUT` | 504 | yes | Took too long; retry | Check queue autoscaling |
| `QUOTA_EXCEEDED` | 429 | yes (after delay) | Too many jobs at once (plan concurrency) | Upgrade/plan matrix |
