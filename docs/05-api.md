# 05 — API Architecture & Endpoint Specification

Related: [02 Workflows](./02-workflows.md) · [03 Architecture](./03-architecture.md) · [04 Data Model](./04-data-model.md) · [06 AI Engines](./06-ai-engines.md) · [07 Jobs & Rendering](./07-jobs-rendering-exports.md)

Base URL: `https://api.origyn.studio` — versioned prefix **`/api/v1`**. OpenAPI 3.1 spec is generated from NestJS DTOs (`@nestjs/swagger`) backed by `packages/contracts` zod schemas and published at `/api/v1/openapi.json`.

---

## 1. Conventions

| Topic | Rule |
|---|---|
| Format | JSON UTF-8 (`application/json`), timestamps ISO-8601 UTC, IDs ULID strings with type prefix (`prj_`, `job_`, `exp_`, …) |
| Auth | `Authorization: Bearer <access JWT>` (browser uses httpOnly cookies; API keys allowed P2). All routes require auth except `/health`, `/config`, `/meta/*`, `/auth/*`, `/webhooks/*`, and signed asset URLs |
| Workspace scope | Path-scoped for workspace resources (`/workspaces/:workspaceId/...`) or implicit via `X-Workspace-Id` header for project routes; membership + role checked per request |
| Idempotency | Write endpoints accept `Idempotency-Key` header; jobs dedupe on `jobs.idempotency_key`; credit movements dedupe on ledger key |
| Concurrency | Project mutations accept `expectedRev` in body; mismatch → `409 CONFLICT` with latest `project` |
| Pagination | Cursor-based `?limit=20&cursor=<opaque>` → `{ data: [...], nextCursor: string \| null }` for lists; project list also returns `stats` |
| Rate limits | Per user + workspace + IP; headers `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `X-RateLimit-Reset`; `429` includes `Retry-After` |
| Request tracing | Response header `X-Request-Id`; logs/traces correlate via `requestId`, `workspaceId`, `projectId`, `jobId` |
| CORS | Allow configured web origins only; credentials allowed for cookie session mode |
| Uploads | JSON endpoints never accept multi-MB binaries except character image upload (kept for parity). New flows use presigned direct-to-R2 upload (`POST /assets/uploads`) |

### 1.1 Response envelope

Single resources are returned wrapped by key (`{ project }`, `{ job }`, `{ export }`), matching the existing `src/api.ts` contract. Lists use `{ data, nextCursor }` (projects list keeps `{ projects, stats }` for UI parity).

### 1.2 Error envelope

```json
{
  "error": {
    "code": "INSUFFICIENT_CREDITS",
    "message": "Not enough credits for this render (needs 340, balance 120).",
    "details": { "required": 340, "balance": 120 },
    "requestId": "req_01JB...",
    "retryable": false
  }
}
```

Error codes and HTTP mapping: see [02 §8](./02-workflows.md). Validation errors use `422 VALIDATION_ERROR` with `details.fields[]`.

### 1.3 Current → v1 compatibility

| Current frontend call (`src/api.ts`) | v1 endpoint | Notes |
|---|---|---|
| `getConfig()` → `/api/config` | `GET /api/v1/config` | Same `AppConfig` shape + `engines[]`, `limits` |
| `listProjects()` → `/api/projects` | `GET /api/v1/projects` | `{ projects, stats }` preserved |
| `getProject(id)` | `GET /api/v1/projects/:id` | Aggregated `Project` JSON |
| `createProject(url,title)` | `POST /api/v1/projects` | Body `{ url?, title? }` |
| `deleteProject(id)` | `DELETE /api/v1/projects/:id` | Soft delete |
| `analyzeProject(id,url)` | `POST /api/v1/projects/:id/analyze` | Now returns `202 { project, jobId }`; UI polls/streams job then refetches project |
| `selectIdea(id,payload)` | `POST /api/v1/projects/:id/ideas/select` | Body `{ ideaId?, customTopic? }` |
| `uploadCharacterImage(id,file)` | `POST /api/v1/projects/:id/character/image` | multipart `image`; server resizes/strips EXIF |
| `saveCharacter(id,character)` | `POST /api/v1/projects/:id/character` | Returns `{ project }`; character gets identity lock |
| `generateScript(id,instruction)` | `POST /api/v1/projects/:id/script/generate` | `202 { project, jobId }` (sync-compatible in mock) |
| `updateScript(id,script)` | `PATCH /api/v1/projects/:id/script` | Creates draft version; clears approval if fields changed |
| `startProduction(id)` | `POST /api/v1/projects/:id/production/start` | `202 { project, jobId }`; requires approved script |
| `renderDraft(id,settings)` | `POST /api/v1/projects/:id/edit/render` | `202 { job, renderId }` |
| `createExport(id,payload)` | `POST /api/v1/projects/:id/exports` | `202 { job, exportId }` |
| `getJob(jobId)` | `GET /api/v1/jobs/:jobId` | Same `Job` shape extended with `phase`, `attempts` |
| `frameUrl(...)`, `coverUrl(...)` | `GET /api/v1/projects/:id/scenes/:sceneId/frame.png`, `GET /api/v1/projects/:id/cover.png` | Support `ETag`/`If-None-Match`; redirect to CDN signed URL when available |

Prototype endpoints in `server/index.js` map directly to this table and remain the reference for request/response bodies during migration.

---

## 2. Authentication & session

| Method | Path | Auth | Description |
|---|---|---|---|
| POST | `/api/v1/auth/register` | — | `{ email, password?, name }` → creates user + personal workspace; sends verification email |
| POST | `/api/v1/auth/login` | — | `{ email, password }` → sets refresh cookie, returns `{ user, accessToken, expiresAt }` |
| POST | `/api/v1/auth/magic-link` | — | `{ email }` → emails one-time link (15 min) |
| POST | `/api/v1/auth/magic-link/verify` | — | `{ token }` → session |
| GET | `/api/v1/auth/oauth/:provider` | — | `google` (Apple later) → redirect flow |
| GET | `/api/v1/auth/oauth/:provider/callback` | — | Exchanges code, creates/links user |
| POST | `/api/v1/auth/refresh` | refresh cookie | Rotates refresh token, returns new access token |
| POST | `/api/v1/auth/logout` | session | Revokes refresh token family |
| GET | `/api/v1/auth/me` | session | `{ user, workspaces: [{ id, name, slug, role, plan }] }` |
| POST | `/api/v1/auth/password/forgot` | — | Always `202` (no account enumeration) |
| POST | `/api/v1/auth/password/reset` | — | `{ token, password }` |
| POST | `/api/v1/auth/email/verify` | — | `{ token }` |
| POST | `/api/v1/auth/mfa/enable`, `/verify` | session | TOTP (P1, required for admin roles) |

Session model: 15 min access JWT (in memory or httpOnly cookie `origyn_at`), 30-day rotating refresh token (`origyn_rt`, httpOnly, Secure, SameSite=Lax, path `/api/v1/auth`), hashed refresh tokens stored in Redis/Postgres with reuse detection (reuse revokes family).

---

## 3. Workspaces, members & billing

| Method | Path | Role | Description |
|---|---|---|---|
| GET | `/api/v1/workspaces` | member | List user's workspaces |
| POST | `/api/v1/workspaces` | user | Create workspace (owned by caller) |
| GET | `/api/v1/workspaces/:wid` | member | Workspace detail + plan + usage summary |
| PATCH | `/api/v1/workspaces/:wid` | admin | Rename, settings (`cogsCapRatio`, defaults for voice/grade, retention) |
| DELETE | `/api/v1/workspaces/:wid` | owner | Soft delete (30-day restore) |
| GET | `/api/v1/workspaces/:wid/members` | member | List members & pending invites |
| POST | `/api/v1/workspaces/:wid/members/invite` | admin | `{ email, role }` → email invite (7-day token) |
| POST | `/api/v1/invites/:token/accept` | user | Join workspace |
| PATCH | `/api/v1/workspaces/:wid/members/:userId` | admin | Change role (`owner` transfer rules apply) |
| DELETE | `/api/v1/workspaces/:wid/members/:userId` | admin | Remove member (reassign or archive owned projects rule) |
| GET | `/api/v1/billing/plans` | public | Plan catalogue (limits, credits, features) |
| GET | `/api/v1/billing/subscription` | member | Current subscription + credit balance + period |
| POST | `/api/v1/billing/checkout` | admin | `{ planId, interval }` → `{ url }` Stripe Checkout |
| POST | `/api/v1/billing/portal` | admin | → `{ url }` Stripe Billing Portal |
| POST | `/api/v1/billing/topup` | admin | `{ credits }` one-time credit pack (Stripe PaymentIntent) |
| GET | `/api/v1/billing/credits` | member | Ledger page `{ data: CreditEntry[], nextCursor }` (`?from&to&reason`) |
| GET | `/api/v1/usage` | member | Usage summary `?from&to&groupBy=engine\|project\|day` → credits, cost, runs, videos |
| GET | `/api/v1/usage/projects/:id` | member | Per-video cost breakdown (engine runs + cache hits + retries) |
| POST | `/api/v1/webhooks/stripe` | signature | Stripe events (`invoice.paid`, `customer.subscription.*`, `payment_intent.*`) — raw body verification, idempotent |

**Credit flow contract:** job-enqueue endpoints estimate cost → return `402 INSUFFICIENT_CREDITS` with `details.estimate` if balance insufficient. On success, a `reserve` debit is written; on job completion, settlement writes `settle_refund` for unused estimate (or additional debit only if the estimate had `maxOverrunPct` allowance, default 0 for LLM, 15% for video retries). Actuals are always visible in `GET /usage/projects/:id`.

---

## 4. Projects & research

### 4.1 Project CRUD

| Method | Path | Description |
|---|---|---|
| GET | `/api/v1/projects` | List summaries: `?stage&status&q&cursor&limit` → `{ projects: ProjectSummary[], stats: ProjectStats, nextCursor }` |
| POST | `/api/v1/projects` | `{ url?, title? }` → creates project in `draft` stage; if `url` provided, enqueues analysis and returns `202 { project, jobId }` |
| GET | `/api/v1/projects/:id` | Aggregated `Project` (shape of `src/types.ts Project`) + `{ permissions: { canEdit }, activeJobs: Job[] }` |
| PATCH | `/api/v1/projects/:id` | `{ title?, expectedRev? }` |
| DELETE | `/api/v1/projects/:id` | Soft delete; `?hard=false` default |
| POST | `/api/v1/projects/:id/restore` | Restore within 30 days (P1) |

### 4.2 Phase 1 — research

| Method | Path | Body | Response |
|---|---|---|---|
| POST | `/api/v1/projects/:id/analyze` | `{ url, refresh?: boolean }` | `202 { project, jobId }` — job `analysis.dna` then `analysis.trends` chain. Clears downstream per invalidation matrix |
| GET | `/api/v1/projects/:id/dna` | — | `{ dna: Dna, reportId, confidence, sources: ReferenceSource[], engineRun }` |
| POST | `/api/v1/projects/:id/ideas/generate` | `{ count?: 3..6, refresh?: boolean, focus?: string }` | `202 { job }` → `analysis.trends` (regenerate ideas without re-analyzing DNA) |
| GET | `/api/v1/projects/:id/ideas` | — | `{ ideas: Idea[], selectedIdeaId }` |
| POST | `/api/v1/projects/:id/ideas/select` | `{ ideaId }` or `{ customTopic }` | `200 { project }` (custom topic runs trend engine synchronously up to 8s or returns `202 { job }` if slow — implementation returns `202` with `jobId` when provider latency > 5s) |

### 4.3 Phase 2 — characters (project-scoped + library)

| Method | Path | Body | Response |
|---|---|---|---|
| POST | `/api/v1/projects/:id/character/image` | multipart `image` (PNG/JPG/WebP ≤14 MB) `?kind=front\|...` | `200 { project, character, asset }` |
| POST | `/api/v1/projects/:id/character/assets` | `{ assetId, kind, angle?, expression? }` | Attach an already-uploaded asset (presigned flow) to reference pack |
| DELETE | `/api/v1/projects/:id/character/assets/:assetId` | — | Remove ref (rejects if it is the only anchor) |
| POST | `/api/v1/projects/:id/character/assets/generate` | `{ missingKinds: string[] }` | `202 { job }` — `character.turnaround` generates missing angles for approval (P1, billed) |
| POST | `/api/v1/projects/:id/character` | `Character` fields + `assets?: {assetId, kind}[]` + `voiceConsent?: boolean` | `200 { project, character, lock: { token, fingerprint, seed, attributes, rules } }` |
| GET | `/api/v1/characters` | `?q&cursor` | Workspace character library list |
| POST | `/api/v1/characters` | `Character` (library create) | `201 { character }` |
| PATCH | `/api/v1/characters/:cid` | profile fields | New version; projects using it are flagged `character_outdated` |
| DELETE | `/api/v1/characters/:cid` | — | Soft delete if not referenced by active projects |
| POST | `/api/v1/projects/:id/character/use` | `{ characterId }` | Cast an existing library character onto the project (`200 { project }`) |

### 4.4 Phase 2 — script & storyboard

| Method | Path | Body | Response |
|---|---|---|---|
| POST | `/api/v1/projects/:id/script/generate` | `{ instruction?: string, sceneCount?: 4..10 }` | `202 { job }` — `script.generate`; returns `project` when completed via job result |
| GET | `/api/v1/projects/:id/script` | `?version=` | `{ script: Script, versions: ScriptVersionSummary[], lock }` |
| PATCH | `/api/v1/projects/:id/script` | `{ script: ScriptPatch, expectedRev? }` | Saves a new draft version (edits to scenes or metadata). If approved script edited → approval cleared |
| POST | `/api/v1/projects/:id/script/regenerate-scene` | `{ sceneId, instruction? }` | `202 { job }` — `script.scene` regenerates a single scene, preserves order |
| POST | `/api/v1/projects/:id/script/approve` | `{ version, expectedRev? }` | `200 { project, script }` — records approver; fails `409` if draft changed since review (`contentHash` mismatch) |
| POST | `/api/v1/projects/:id/script/restore` | `{ version }` | Restores a previous version as new draft |

### 4.5 Phase 2/3 — scene generation (production)

| Method | Path | Body | Response |
|---|---|---|---|
| POST | `/api/v1/projects/:id/production/start` | `{ sceneIds?: string[], modeOverrides?: Record<sceneId, SceneMode>, quality?: 'draft'\|'standard'\|'premium' }` | `202 { project, jobId }` — parent flow `production.build`. `409 SCRIPT_NOT_APPROVED` if not approved |
| GET | `/api/v1/projects/:id/production` | — | `{ production: { status, scenes: SceneRenderSummary[], frames: [...] } }` |
| POST | `/api/v1/scenes/:sceneId/render` | `{ kind: 'keyframe'\|'clip', mode?, providerHint?, regenerate?: boolean }` | `202 { job, render }` — retake; supersedes prior ready render on completion |
| PATCH | `/api/v1/scenes/:sceneId` | scene field patches + `expectedRev` | Edits a single scene (post-approval edits re-open approval for that scene) |
| GET | `/api/v1/projects/:id/scenes/:sceneId/frame.png` | `?aspect&w&h&captions&v` | PNG bytes (ETag); redirects to CDN where available |

### 4.6 Phase 3 — editing

| Method | Path | Body | Response |
|---|---|---|---|
| GET | `/api/v1/projects/:id/edit` | — | `{ edit: EditState, timeline, renders: EditRenderSummary[] }` |
| PUT | `/api/v1/projects/:id/edit/settings` | `EditSettings` | `200 { project }` — persists settings without rendering |
| POST | `/api/v1/projects/:id/edit/render` | `{ settings?: EditSettings, kind?: 'draft', sceneOverrides?: [...] }` | `202 { job, renderId }` — `edit.render` |
| POST | `/api/v1/projects/:id/edit/preview-timeline` | `{ settings, sceneOverrides? }` | `200 { timeline, warnings[] }` — cheap dry-run timeline/storyboard of the cut (no render) |
| POST | `/api/v1/edit-renders/:rid/cancel` | — | Cancels if queued/running |

### 4.7 Phase 4 — exports

| Method | Path | Body | Response |
|---|---|---|---|
| GET | `/api/v1/meta/export-presets` | — | Platform preset catalogue `{ id, platform, format, aspect, resolution, width, height, fps, note }[]` |
| POST | `/api/v1/projects/:id/exports` | `{ presetId, aspect, resolution, editRenderId?, count?: 1..10 }` | `202 { job, export }` — validates preset & plan limits (`4K` plan-gated; 4K from non-4K source flagged `upscaled`) |
| GET | `/api/v1/projects/:id/exports` | — | `{ exports: ExportRecord[] }` |
| GET | `/api/v1/exports/:eid` | — | `{ export }` incl. `platformMeta` suggestions |
| POST | `/api/v1/exports/:eid/retry` | — | `202 { job, export }` |
| DELETE | `/api/v1/exports/:eid` | — | Delete export + asset (admin/editor) |
| GET | `/api/v1/exports/:eid/download` | — | `302` to short-lived signed URL (`Content-Disposition: attachment`) — expires ≤ 15 min |
| POST | `/api/v1/projects/:id/exports/bundle` | `{ exportIds?: string[] }` | `202 { job }` — `export.bundle` ZIP; result has signed URL |
| GET | `/api/v1/projects/:id/exports/bundle/:bundleId/download` | — | Signed ZIP download |

---

## 5. Jobs, events & realtime

| Method | Path | Description |
|---|---|---|
| GET | `/api/v1/jobs/:jobId` | Job status `{ job: Job }`; `Job` = `{ id, kind, queue, projectId, parentJobId, status, progress, phase, message, attempts, maxAttempts, result, error: { code, message, retryable } \| null, errorCode, errorMessage, createdAt, startedAt, finishedAt }` |
| GET | `/api/v1/jobs/:jobId/events` | **SSE stream** (`text/event-stream`). Events: `progress`, `phase`, `log`, `done`, `error`, heartbeat every 15s. Supports `Last-Event-ID` replay from `job_events` |
| POST | `/api/v1/jobs/:jobId/cancel` | Sets `cancel_requested`; worker aborts at next checkpoint. Idempotent |
| POST | `/api/v1/jobs/:jobId/retry` | Re-enqueues from checkpoint (resumes completed scenes) |
| GET | `/api/v1/projects/:id/jobs` | `?status&kind&cursor` job history for a project |
| GET | `/api/v1/admin/jobs` | Admin: queue depth, failed/DLQ list, filters |
| POST | `/api/v1/admin/jobs/:jobId/requeue` | Admin: requeue DLQ job |
| GET | `/api/v1/notifications` / `POST /api/v1/notifications/read` | Bell feed / mark read |

SSE example:

```
event: progress
id: 01JB8Z...
data: {"jobId":"job_01JB...","status":"running","progress":62,"phase":"Burning captions and titles","message":"Burning captions and titles"}

event: done
data: {"jobId":"job_01JB...","status":"done","result":{"previewUrl":"...","duration":53.2,"width":1080,"height":1920}}
```

`Job.result` shapes by kind:

| Kind | Result |
|---|---|
| `analysis.dna` | `{ reportId, dnaVersion, confidence }` |
| `analysis.trends` | `{ ideas: number }` |
| `character.lock` / `character.turnaround` | `{ characterId, lock: CharacterLock, assets?: AssetRef[] }` |
| `script.generate` | `{ scriptId, version, sceneCount }` |
| `script.scene` | `{ sceneId }` |
| `production.build` | `{ productionStatus, scenesTotal, scenesReady, failedSceneIds: [] }` |
| `production.frames` / `production.clip` | `{ sceneId, assetId, width, height, durationSec, provider, model }` |
| `edit.render` | `{ renderId, previewUrl, posterUrl, srtUrl, duration, width, height, settings }` |
| `export.render` | `{ exportId, url, fileName, size, duration, width, height, aspect, resolution, platform, upscaled }` |
| `export.bundle` | `{ bundleId, url, bytes, exportIds }` |

---

## 6. Engine metadata, config & health

| Method | Path | Description |
|---|---|---|
| GET | `/api/v1/config` | Public app config: `characters` presets, `voices`, `backgrounds`, `samples`, `exportPresets`, `platforms`, `health { ok, mode, llm, media }`, `engines: EngineMeta[]`, `limits` (plan-aware when authenticated) |
| GET | `/api/v1/meta/engines` | Registry of the seven engines: `{ id, order, name, shortName, step, stepLabel, tagline, description, inputs, outputs, capabilities, mode: 'mock'\|'live', providers: [{ category, primary, fallback, configured }] }` — mirrors `ENGINE_META` from `src/mock/engines` |
| GET | `/api/v1/meta/backgrounds` / `/meta/voices` / `/meta/music` | Catalogues (music includes licence metadata) |
| GET | `/api/v1/health` | `200 { ok, version, commit }` |
| GET | `/api/v1/health/ready` | Checks Postgres, Redis, storage, provider circuit states |

---

## 7. Assets, uploads & downloads

| Method | Path | Description |
|---|---|---|
| POST | `/api/v1/assets/uploads` | `{ kind, fileName, mime, bytes, projectId?, characterId? }` → validates type/size → `{ asset: { id, uploadUrl, method: 'PUT', headers, storageKey, expiresAt } }` (presigned direct upload to R2) |
| POST | `/api/v1/assets/uploads/:assetId/complete` | `{ checksum }` → server HEADs object, validates magic bytes/size, runs image virus/format scan (libvips/sharp), strips EXIF on conversion, marks asset ready |
| GET | `/api/v1/assets/:assetId/download` | Signed URL redirect (short TTL); access checked via workspace ownership or export permission |
| DELETE | `/api/v1/assets/:assetId` | Delete if unreferenced (or via project delete cascade) |
| GET | `/api/v1/projects/:id/cover.png` | Project cover image bytes (kept for UI parity with `coverUrl`) |

Upload constraints: images `image/png|jpeg|webp` ≤ 14 MB (resized server-side to ≤ 2048 px longest edge, WebP/JPEG recompute); audio (music upload P2) `audio/mpeg|wav` ≤ 50 MB; no video uploads from users in v1.

---

## 8. Admin & ops endpoints (internal)

| Method | Path | Description |
|---|---|---|
| GET | `/api/v1/admin/metrics/summary` | Jobs by status, failure rate 24h, p95 latencies, provider spend today vs cap |
| GET | `/api/v1/admin/providers` | Circuit breaker states, rate-limit headroom, config overrides |
| PATCH | `/api/v1/admin/plans/:planId` | Update plan limits/credits (audited) |
| PATCH | `/api/v1/admin/workspaces/:wid/limits` | Set `cogsCapRatio`, concurrent jobs override |
| GET | `/api/v1/admin/audit-logs` | Filter by workspace/action/actor/date |
| POST | `/api/v1/admin/feature-flags` | Toggle `ai_video`, `upscale_4k`, etc. per workspace |

---

## 9. Rate limits, concurrency & quotas

| Scope | Limit (default) | Behaviour |
|---|---|---|
| Auth endpoints | 10 req/min per IP+email | `429` with `Retry-After`; progressive delay after 5 failures |
| API reads | 300 req/min per user | — |
| API writes | 120 req/min per user | — |
| Job enqueue | Plan concurrency: Free 1, Starter 2, Creator 4, Studio 8 concurrent jobs per workspace; queue length cap 20 | `429 QUOTA_EXCEEDED` or queued per plan |
| Export creates | Plan max resolutions (Free ≤ 720p, Starter ≤ 1080p, Creator ≤ 1080p + watermark-free, Studio 4K) | `402 PLAN_LIMIT` |
| Uploads | 60/min per workspace; max 14 MB/image | `413`/`422` |
| Signed downloads | 30/min per user | — |

---

## 10. Contract examples

### 10.1 Project aggregate (response of `GET /api/v1/projects/:id`) — compatible with `src/types.ts`

```json
{
  "project": {
    "id": "prj_01JB2...",
    "title": "The 2,000-year-old cure for overthinking",
    "createdAt": "2026-12-19T09:10:00.000Z",
    "updatedAt": "2026-12-19T09:42:11.000Z",
    "rev": 9,
    "stage": "export",
    "reference": { "url": "https://www.youtube.com/@TheStoicEdge", "platform": "youtube", "platformLabel": "YouTube", "creator": "The Stoic Edge", "title": "The Stoic Edge", "analyzedAt": "..." },
    "dna": { "theme": "stoic", "niche": "Stoic philosophy for modern focus", "score": 92, "metrics": [], "...": "..." },
    "ideas": [ { "id": "idea_...", "title": "...", "hook": "...", "potential": 94, "source": "ai" } ],
    "selectedIdeaId": "idea_...",
    "character": { "id": "chr_...", "name": "Atlas", "role": "On-camera AI host", "voiceId": "Daniel", "accent": "#D8FF5F", "traits": ["calm","precise"] },
    "script": { "id": "scr_...", "version": 2, "title": "...", "totalDuration": 53, "scenes": [ { "id": "sc_...", "index": 1, "label": "Cold open", "vo": "...", "duration": 5.8, "...": "..." } ], "engine": "live", "generatedAt": "..." },
    "production": { "status": "ready", "frames": [ { "sceneId": "sc_...", "index": 1, "fileName": "scene-01.png", "url": "/api/v1/assets/ast_.../download", "status": "ready" } ], "generatedAt": "...", "width": 1080, "height": 1920 },
    "edit": { "status": "ready", "settings": { "voiceId": "Daniel", "music": "cinematic", "musicVolume": 0.34, "captions": true, "captionStyle": "bold", "pacing": "balanced", "colorGrade": "warm", "motion": "dynamic" }, "previewUrl": "/api/v1/assets/ast_.../download", "renderedAt": "...", "duration": 53, "width": 1080, "height": 1920 },
    "exports": [ { "id": "exp_...", "presetId": "tiktok", "platform": "TikTok", "format": "MP4 · H.264", "label": "TikTok", "aspect": "9:16", "resolution": "1080p", "width": 1080, "height": 1920, "status": "ready", "url": "/api/v1/exports/exp_.../download", "fileName": "origyn-prj_...-tiktok-9x16-1080p.mp4", "size": 41200000, "duration": 53, "createdAt": "...", "completedAt": "..." } ],
    "meta": { "engines": { "dna": "live", "ideas": "live", "character": "live", "script": "live", "video": "live", "edit": "live", "export": "live" } }
  },
  "permissions": { "canEdit": true },
  "activeJobs": []
}
```

### 10.2 Job shape

```json
{
  "job": {
    "id": "job_01JB2Z...",
    "kind": "edit.render",
    "queue": "render",
    "projectId": "prj_01JB2...",
    "parentJobId": null,
    "status": "running",
    "progress": 44,
    "phase": "Applying motion, zooms and transitions",
    "message": "Applying motion, zooms and transitions",
    "attempts": 1,
    "maxAttempts": 3,
    "result": null,
    "error": null,
    "errorCode": null,
    "errorMessage": null,
    "createdAt": "2026-12-19T09:44:01.000Z",
    "startedAt": "2026-12-19T09:44:03.000Z",
    "finishedAt": null
  }
}
```

### 10.3 Async flow contract for the existing frontend

For endpoints that become async in v1 (`analyze`, `script/generate`, `production/start`), the response is `202 { project, jobId }`. The SPA's helper `runAndAwaitProject(jobId)` polls/streams the job and then refetches `GET /projects/:id` when status is `done`; in mock mode (`src/mock/store.ts`) these calls remain awaited promises resolving to `{ project }`, so no component changes are required at the call site beyond accepting the optional `jobId`.
