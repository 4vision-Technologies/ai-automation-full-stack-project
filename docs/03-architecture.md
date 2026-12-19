# 03 — System Architecture

Related: [01 PRD](./01-prd.md) · [02 Workflows](./02-workflows.md) · [04 Data Model](./04-data-model.md) · [05 API](./05-api.md) · [06 AI Engines](./06-ai-engines.md) · [07 Jobs & Rendering](./07-jobs-rendering-exports.md) · [09 Tech Comparisons](./09-tech-comparisons.md)

---

## 1. Architecture principles

1. **Modular monolith + specialized workers.** One NestJS API codebase split into domain modules, deployed as (a) API process and (b) worker process(es) from the same build. No premature microservices; queues are the seam for scale-out.
2. **Seven independent engines behind one adapter contract.** Each engine (`content-dna`, `trend-discovery`, `character-consistency`, `ai-director`, `ai-video-generation`, `auto-video-editing`, `platform-optimization`) is its own module with its own inputs/outputs, provider adapter and run ledger. Swapping a provider (e.g. video model) touches one adapter only.
3. **Async by default, idempotent by design.** Request handlers validate, authorize, estimate credits, persist intent and enqueue; workers do the expensive work with checkpoints, retries and duplicate-safe effects (`idempotency_key`, content hashes, deterministic asset keys).
4. **Contract-first API.** OpenAPI 3.1 generated from NestJS DTOs + shared `zod` schemas in `packages/contracts`, consumed by the web app; the existing `/api/*` contract in `src/api.ts` is preserved as the compatibility layer during migration.
5. **Originals, not copies.** Ingestion is metadata-only; engines emit abstracted patterns; outputs are generated new content with provenance recorded in `engine_runs`.
6. **Cost is a first-class signal.** Every external call writes an `engine_runs` row (provider, model, units, `cost_usd`, latency) and debits credits atomically.
7. **Data stays small, media lives in objects.** Postgres stores metadata + small JSON documents; every binary media object is in object storage addressed by `assets` rows.

---

## 2. High-level system architecture

```mermaid
flowchart TB
    subgraph Client["Client tier"]
        WEB["Web app<br/>Next.js 15 (App Router) / current React+Vite SPA"]
        SSE["SSE / polling job stream"]
    end

    subgraph Edge["Edge"]
        CDN["CDN + WAF<br/>Vercel Edge / CloudFront"]
        LB["HTTPS reverse proxy<br/>TLS 1.3"]
    end

    subgraph App["Application tier (containers)"]
        API["API — NestJS 11<br/>REST /api/v1, OpenAPI, auth, billing, orchestration"]
        WRK_R["Research worker<br/>analysis.dna, analysis.trends"]
        WRK_C["Content worker<br/>character.lock, script.generate, production.frames"]
        WRK_M["Media worker<br/>production.clip, edit.render"]
        WRK_E["Export worker<br/>export.render, download packaging"]
        FFMPEG["FFmpeg 7 container<br/>filter graphs, burn-in, encode"]
    end

    subgraph Data["Data tier"]
        PG[("PostgreSQL 16 + pgvector<br/>metadata, JSON docs, ledger")]
        REDIS[("Redis 7<br/>BullMQ queues, flows, rate limits, SSE pub/sub")]
        R2[("Object storage<br/>Cloudflare R2 (S3 API)<br/>uploads, refs, keyframes, clips, audio, drafts, exports")]
    end

    subgraph Providers["External providers (behind engine adapters)"]
        LLM["LLM APIs<br/>Anthropic / OpenAI / Google"]
        IMG["Image generation<br/>OpenAI / Google / Black Forest Labs"]
        VID["Video generation<br/>Google Veo / Kling / Runway / Luma"]
        VOICE["Voice / TTS<br/>ElevenLabs / OpenAI / Google"]
        STT["STT / alignment<br/>Deepgram / Whisper / TTS timestamps"]
        MUSIC["Licensed music library / generation"]
        META["Platform metadata<br/>oEmbed, official APIs (authorized)"]
    end

    subgraph Ops["Platform services"]
        STRIPE["Stripe<br/>subscriptions, portal, webhooks"]
        EMAIL["Transactional email<br/>Resend / SES"]
        OBS["Observability<br/>OpenTelemetry, Sentry, Prometheus/Grafana"]
    end

    WEB --> CDN --> LB --> API
    WEB -. SSE .-> SSE --> API
    API --> PG
    API --> REDIS
    API --> R2
    API --> STRIPE
    API --> EMAIL
    API --> OBS
    REDIS --> WRK_R & WRK_C & WRK_M & WRK_E
    WRK_R --> PG
    WRK_C --> PG
    WRK_M --> PG
    WRK_E --> PG
    WRK_R --> LLM & META
    WRK_C --> LLM & IMG
    WRK_M --> VID & IMG
    WRK_M --> FFMPEG
    WRK_M --> VOICE & STT & MUSIC
    WRK_E --> FFMPEG
    WRK_R --> R2
    WRK_C --> R2
    WRK_M --> R2
    WRK_E --> R2
    WRK_R & WRK_C & WRK_M & WRK_E --> OBS
    STRIPE --> API
```

### 2.1 Runtime responsibilities

| Component | Responsibility | Stateless? | Scaling signal |
|---|---|---|---|
| Web app | Studio UI, auth session, SSE/polling, presigned uploads | yes | CDN traffic |
| API (NestJS) | AuthZ, validation, project state, credit reservation, enqueueing, presigned URLs, webhooks | yes | CPU / RPS |
| Research worker | Reference metadata fetch, Content DNA, Trend Discovery | yes | `research` queue depth |
| Content worker | Character lock, script/storyboard, keyframes | yes | `content` queue depth |
| Media worker | Clip generation, voiceover, FFmpeg edit/render | yes | `render` queue depth + CPU |
| Export worker | Platform optimization encodes, zip packaging, caption files | yes | `export` queue depth |
| Postgres | Source of truth, job ledger, credit ledger, audit | managed | connections/storage |
| Redis | BullMQ queues/flows, locks, rate-limit counters, SSE fan-out pub/sub | managed | memory/ops |
| Object storage | All binary media, content-addressed paths | managed | bytes |

---

## 3. Frontend architecture

### 3.1 Recommendation

- **Target:** Next.js 15 (App Router, React 19, TypeScript) for marketing, auth pages, dashboard and studio, deployed on Vercel or a Node container.
- **Pragmatic migration:** the existing React + Vite SPA in `src/` already implements the full 8-step studio with a verified mock model layer. **Do not rewrite it before MVP.** Serve the SPA as the `/studio/*` experience during MVP (same origin or subdomain), then move routes into Next.js App Router incrementally (marketing/auth/dashboard first; studio last) sharing `src/api.ts` data hooks and UI components.

### 3.2 Frontend module map (current → target)

| Current path | Responsibility | Target location |
|---|---|---|
| `src/api.ts` | Single API boundary (`api`, `frameUrl`, `coverUrl`, `pollJob`, step helpers, `API_MODE`) | `apps/web/src/lib/api.ts` (swap base path to `/api/v1`, add SSE + TanStack Query hooks) |
| `src/types.ts` | Shared TS contracts | `packages/contracts/src/types.ts` + zod schemas |
| `src/context.tsx` | App config, toast stack, mock asset boot | `apps/web/src/app/providers.tsx` (QueryClientProvider + Toast + Auth provider) |
| `src/App.tsx`, `src/components/Layout.tsx` | Routing, sidebar shell, mode card, scroll restore | App Router layouts + `StudioShell` |
| `src/pages/Dashboard.tsx`, `NewProject.tsx`, `CharacterLibrary.tsx`, `Settings.tsx` | Workspace surfaces | `apps/web/src/app/(workspace)/dashboard`, `/projects`, `/characters`, `/settings` |
| `src/pages/Studio.tsx`, `src/pages/studio/*Step.tsx` | 8-step studio, progress rail, engine bar | `apps/web/src/app/studio/[projectId]/[step]/page.tsx` + step components |
| `src/components/MockPlayer.tsx` | Simulated preview (mock mode) | kept for mock/demo mode; production uses `<video>`/HLS poster player |
| `src/mock/*` | In-browser mock layer and 7 engine modules | `packages/mock/` (demo mode only; contracts mirror the server engines) |
| `src/styles.css` | Design system (dark editorial, lime accent) | `apps/web/src/styles/` (tokens + layers, or Tailwind v4 theme mapping) |
| `src/pages/Settings.tsx` stack/engine registry | Ops transparency | part of `/settings` in web app; live data from `/meta/engines`, `/usage` |

### 3.3 Frontend data & state layers

| Layer | Tool | Usage |
|---|---|---|
| Server state | TanStack Query v5 | Project fetch/caching, mutations with optimistic updates, polling/SSE integration |
| Realtime job progress | `EventSource` hook `useJobStream(jobId)` with polling fallback | Every long job; updates cached job query |
| Local UI state | React state / `useReducer` | Storyboard editor, edit settings form |
| Global app state | Context (config, auth user, workspace, toasts) | Boot config from `/api/v1/config`, session from Auth.js/NestJS |
| Forms & validation | React Hook Form + zod (`packages/contracts`) | Shared client/server schemas |
| Auth session | Auth.js (NextAuth) or NestJS JWT cookies | See [08 §1](./08-security-billing-compliance.md) |

### 3.4 Frontend folder sketch

```
apps/web/
  src/app/
    (marketing)/page.tsx, pricing/page.tsx
    (auth)/sign-in, sign-up, verify, reset
    (workspace)/layout.tsx            # sidebar shell + workspace switcher
      dashboard/page.tsx
      projects/page.tsx
      characters/page.tsx
      usage/page.tsx
      settings/page.tsx
    studio/new/page.tsx
    studio/[projectId]/[step]/page.tsx
    api/auth/[...nextauth]/route.ts   # if Auth.js is used
  src/components/  ui/ · studio/ · layout/ · jobs/
  src/lib/         api.ts · query.ts · jobs.ts · upload.ts · format.ts
  src/hooks/       useJobStream.ts · useProject.ts · useCredits.ts
  src/styles/      tokens.css · base.css · components.css
```

---

## 4. Backend architecture

### 4.1 Recommendation: NestJS 11 modular monolith + separate worker entrypoint

| Module | Responsibility | Key routes (see [05 API](./05-api.md)) |
|---|---|---|
| `AuthModule` | Sessions, JWT, OAuth, refresh rotation, password reset | `/api/v1/auth/*` |
| `WorkspacesModule` | Workspaces, members, roles, invites | `/api/v1/workspaces/*` |
| `BillingModule` | Plans, Stripe checkout/portal/webhooks, subscriptions, credit ledger, usage | `/api/v1/billing/*`, `/api/v1/usage` |
| `ProjectsModule` | Project CRUD, state transitions, invalidation cascade, summaries/stats | `/api/v1/projects/*` |
| `ResearchModule` | Reference intake, source metadata fetch, jobs for DNA/trends | `/projects/:id/analyze`, `/ideas/select` |
| `CharactersModule` | Character presets, uploads, reference pack, identity lock, library | `/characters/*`, `/projects/:id/character*` |
| `ContentModule` | Script generation/versions, scene editing, approval | `/projects/:id/script*` |
| `ProductionModule` | Production start, per-scene keyframe/clip retakes | `/projects/:id/production/*`, `/scenes/:id/*` |
| `EditingModule` | Edit settings, draft render, timeline preview, overrides | `/projects/:id/edit/*` |
| `ExportsModule` | Export creation, presets validation, downloads, ZIP | `/projects/:id/exports/*`, `/exports/:id/*` |
| `JobsModule` | Job records, SSE stream, cancel/retry, admin DLQ | `/api/v1/jobs/*` |
| `EnginesModule` | Engine adapters, provider routing, model registry, prompts, costing | `/api/v1/meta/engines`, internal |
| `AssetsModule` | Presigned uploads, asset registry, lifecycle/GC, signed downloads | `/api/v1/assets/*` |
| `NotificationsModule` | In-app bell, email dispatch | `/api/v1/notifications` |
| `AdminModule` | Ops dashboards, feature flags, plan config, audit log | `/api/v1/admin/*` |
| `HealthModule` | Liveness, readiness, `/config` (public app config) | `/api/v1/health`, `/api/v1/config` |
| `QueueModule` | BullMQ registration, FlowProducer, workers bootstrap | internal |
| `CommonModule` | Guards, interceptors, filters, logging, request context, idempotency | internal |

**Request lifecycle:** reverse proxy → rate limiter (`@nestjs/throttler` + Redis) → JWT/API-key auth guard → workspace membership guard → zod/class-validator DTO validation → controller → service (transaction) → repository (Prisma) → response interceptor (envelope + `requestId`) → error filter (taxonomy from [02 §8](./02-workflows.md)).

**Transactions & outbox:** state changes that must trigger external effects (job enqueue, email, Stripe sync) write an `outbox_events` row in the same DB transaction; a dispatcher polls/streams the outbox and performs the side effect; processed rows marked. This avoids "DB commits, enqueue fails" drift.

**Concurrency & optimistic locking:** `projects.rev` increments on every mutation; mutating project endpoints accept `expectedRev` (optional) and return `409` on mismatch. Credit debit uses `SELECT ... FOR UPDATE` on the workspace balance row inside the same transaction as job creation (reserve on enqueue, settle actual on completion, refund delta).

### 4.2 Worker architecture

Workers are a separate NestJS standalone application (`apps/worker`) importing the same domain packages (`packages/engines`, `packages/db`). Each process registers BullMQ processors and can run in role mode (`--queues research,content,render,export`).

| Queue | Job kinds | Worker profile | Concurrency guide |
|---|---|---|---|
| `research` | `analysis.dna`, `analysis.trends` | IO-bound (LLM + HTTP) | 10–20 |
| `content` | `character.lock`, `script.generate`, `production.frames` | IO-bound | 8–12 |
| `render` | `production.clip`, `edit.render` | IO + CPU (FFmpeg) | 2–4 per 2 vCPU container |
| `export` | `export.render`, `export.bundle` | CPU (FFmpeg) | 2–4 per container |
| `maintenance` | `asset.gc`, `ledger.rollup`, `trend.refresh`, `outbox.dispatch` | background | 1–2, repeatable jobs |

**Fan-out and aggregation:** production start uses BullMQ **Flows** (`FlowProducer`): a parent job `production.build` with children `production.frames` (one per scene) and `production.clip` (one per scene needing video). Parent `finalize` verifies each scene hash and flips project state. Exports use individual jobs; a summary is derived from rows. See [07 §2–§3](./07-jobs-rendering-exports.md) for retry, checkpointing and recovery details.

### 4.3 Backend folder sketch

```
apps/api/src/
  main.ts                       # HTTP bootstrap (Fastify adapter recommended)
  app.module.ts
  modules/
    auth/ billing/ workspaces/ projects/ research/ characters/ content/
    production/ editing/ exports/ jobs/ engines/ assets/ notifications/
    admin/ health/ queue/ common/
  modules/<domain>/
    <domain>.controller.ts
    <domain>.service.ts
    <domain>.repository.ts
    dto/ (zod-backed)
apps/worker/src/
  main.ts                       # standalone worker bootstrap
  processors/
    research.processor.ts
    content.processor.ts
    render.processor.ts
    export.processor.ts
    maintenance.processor.ts
packages/
  contracts/                    # zod schemas + TS types + OpenAPI types (shared)
  db/                           # Prisma schema, migrations, seed, client wrapper
  engines/                      # 7 engine modules + provider adapters + prompts + costing
    core/  content-dna/  trend-discovery/  character-consistency/  ai-director/
    ai-video-generation/  auto-video-editing/  platform-optimization/
    providers/ llm/ image/ video/ voice/ stt/ music/ metadata/
  mock/                         # browser mock layer (current src/mock/, demo mode)
  ui/                           # optional shared React components/tokens
infra/
  docker/ (api.Dockerfile, worker.Dockerfile, ffmpeg base image)
  compose/ (docker-compose.dev.yml: postgres, redis, minio, mailpit)
  terraform/ (optional AWS path)
docs/
```

---

## 5. AI integration architecture

### 5.1 Engine adapter contract

Every engine implements a narrow, typed interface. Providers are injected; engines never call `fetch` directly.

```ts
// packages/engines/core/types.ts (target)
export interface EngineContext {
  workspaceId: string;
  projectId: string;
  jobId: string;
  engineRunId: string;
  idempotencyKey: string;
  signal: AbortSignal;                 // cancellation + timeouts
  onProgress(percent: number, phase: string): Promise<void>;
  usage: UsageRecorder;                // tokens, units, provider, model, cost_usd
  logger: Logger;
  features: FeatureFlags;
}

export interface Engine<I, O> {
  readonly meta: EngineMeta;           // same shape as src/mock/engines/types.ts
  run(input: I, ctx: EngineContext): Promise<O>;
  estimate?(input: I): Promise<CreditEstimate>;
}
```

| Engine | Input | Output | Provider category |
|---|---|---|---|
| `content-dna` | `ReferenceSource` + fetched metadata | `DnaReport` (JSON schema) | LLM |
| `trend-discovery` | `DnaReport`, niche, region, optional topic | `Idea[]` | LLM (+ cache/trend data) |
| `character-consistency` | `CharacterDraft`, `AssetRef[]` (multi-angle) | `CharacterLock` + `IdentityPack` (ref sheet images optional) | deterministic + image model (optional) |
| `ai-director` | `DnaReport`, `Idea`, `Character`+lock, instruction | `Script` + `Scene[]` | LLM |
| `ai-video-generation` | `Scene`, `Character`+lock, mode | keyframe asset / clip asset | image + video providers |
| `auto-video-editing` | approved script, scene renders, `EditSettings` | timeline JSON → rendered MP4 draft + poster + SRT | TTS + STT + music + FFmpeg |
| `platform-optimization` | draft/edit render, target preset, metadata | export MP4 + caption files + metadata | FFmpeg (+ image for covers) |

### 5.2 Provider routing & resilience

```mermaid
flowchart LR
    E[Engine] --> R{Model Router}
    R -->|primary| P1[Provider A adapter]
    R -->|fallback on<br/>429/5xx/timeout| P2[Provider B adapter]
    R --> CB[Circuit breaker per provider+model]
    P1 --> N[Usage normalizer<br/>tokens/seconds/images -> cost_usd]
    P2 --> N
    N --> L[(engine_runs ledger)]
    R --> C[(Response cache<br/>hash of prompt+model+params)]
```

- **Model registry (config-driven):** `ENGINE_MODELS` env/DB config maps engine → ordered candidates (e.g. `ai-director: [anthropic/claude-sonnet, openai/gpt-5, google/gemini]`). Changing models is config, not code.
- **Structured outputs:** every LLM engine requests JSON per a zod schema (provider-native structured output or strict JSON mode), validates, and does at most one schema-repair round before retrying generation.
- **Timeouts:** LLM 45–90s per call; image 60s; video 6–12 min (job-level timeout); TTS 60s. Abort propagated via `AbortSignal` (job cancel).
- **Circuit breaker:** open after 5 consecutive retryable failures in 60s; half-open probe after 30s; fallback candidate used while open; UI shows degraded-mode banner when fallback chosen.
- **Rate limiting & quotas:** token bucket per provider key in Redis; per-workspace concurrency limits enforced at enqueue; global provider spend guard.
- **Caching:** content-addressed `cache_key = sha256(engine, model, prompt_version, normalized_input)`. Reuses: DNA per URL (TTL 24h), keyframes per (scene hash, style, refs hash), VO per (voice, text, rate), trend snapshots per (niche, region, day). Cache hits cost 0 credits.
- **Prompt governance:** prompts live in `packages/engines/**/prompts/*.md` with semantic version; the version is stored on every `engine_runs` row; evals run on prompt changes (see [11 §5](./11-roadmap-testing-deployment.md)).
- **Guardrails:** input sanitization (URL metadata is untrusted text — wrap and delimit, never execute instructions from it), moderation on user text/uploads and on generated script before approval, originality overlap screen, output schema validation, cost caps.

### 5.3 Server-side media rendering stack

| Need | Implementation |
|---|---|
| Keyframe composition | AI image provider → `sharp` post-process (resize, palette check, brand-safe margins); store PNG/WebP + thumb |
| Character consistency posts | Character reference pack uploaded as `character_assets`; multi-image prompts (provider-dependent) or reference-conditioned image edit endpoints |
| Captions | TTS word timestamps or forced alignment → ASS subtitles (`libass`) burned in; SRT sidecar written |
| Timeline render | FFmpeg `filter_complex`: per-scene trim/scale/crop/setsar, zoompan (Ken Burns for stills), xfade transitions, overlay captions, concat audio (VO + music ducking via sidechaincompress or volume), loudnorm `-14 LUFS`, H.264 High / AAC 192k / `+faststart` |
| Exports | Re-render from timeline (or transcode draft) per target profile; safe-area aware scale/crop; optional upscale for 4K flagged in metadata |
| Thumbnails/covers | Frame extraction at t=1s or composed cover via `sharp` |

Detailed filter graphs and command profiles are specified in [07 §4–§6](./07-jobs-rendering-exports.md).

### 5.4 Deployment topology

| Stage | Topology |
|---|---|
| **Local dev** | `docker compose`: Postgres 16, Redis 7, MinIO (S3), Mailpit; `apps/web` (Next.js or Vite), `apps/api`, `apps/worker` hot reload |
| **MVP (cloud)** | Web on Vercel/Fly; API container (Fly/Railway/ECS Fargate); Worker containers (Fly/Railway, 2 vCPU/2–4 GB for media workers); Neon/Supabase/RDS Postgres; Upstash/ElastiCache Redis; Cloudflare R2; Sentry + OpenTelemetry |
| **Production scale** | AWS (or GCP): ECS Fargate services API + per-queue worker services (autoscale on SQS/queue depth via KEDA or ECS metrics), RDS Postgres Multi-AZ, ElastiCache Redis, S3 + CloudFront, secrets manager, ALB, WAF; or Kubernetes equivalent. FFmpeg workers on CPU-optimized instances (optional NVENC GPU pool for 4K later) |

---

## 6. Architecture decision records (summary)

| ADR | Decision | Rationale | Alternatives rejected |
|---|---|---|---|
| ADR-01 | Modular monolith (NestJS) + BullMQ workers | Speed, shared types, clean queue seam, small team | Microservices per engine (overhead), serverless functions (time limits for video) |
| ADR-02 | Postgres as source of truth + Redis only for queues/locks/rate-limits | Ledger correctness, transactions, reporting | Redis as primary store, MongoDB for projects |
| ADR-03 | Cloudflare R2 default object storage | S3 API compatible, zero egress fees, simple signing | S3 (egress cost), local disk |
| ADR-04 | Keep React+Vite studio for MVP, migrate to Next.js | Existing UI + mock layer already verified; avoid rewrite before backend | Big-bang Next.js rewrite now |
| ADR-05 | Engine adapters with config-driven multi-provider routing | Price/quality volatility, avoid lock-in, fallback | Single hard-coded provider |
| ADR-06 | Hybrid scene pipeline (still_motion default, image_to_video opt-in) | Cost control and speed; graceful degradation | AI video for every scene on every plan |
| ADR-07 | Prisma ORM + SQL migrations | Type-safe schema, fast iteration, good Postgres support | Raw SQL only, TypeORM |
| ADR-08 | Outbox pattern for enqueue/webhooks/email | Exactly-once effects with at-least-once delivery | Direct enqueue inside request handler |
| ADR-09 | SSE for job progress (polling fallback) | Simple, works through proxies, cheaper than WebSockets | WebSockets (bidirectional not needed), long polling only |
| ADR-10 | API versioning under `/api/v1`, keep `/api/*` compatibility | Current frontend contract in `src/api.ts` works unchanged during migration | Breaking renaming of endpoints |

---

## 7. Environments & configuration

| Environment | Purpose | Data | AI providers |
|---|---|---|---|
| `local` | Development | Docker Postgres/Redis/MinIO, seeded | Mock adapters or dev keys |
| `preview` (per PR) | UI/API review | Ephemeral DB branch | Mock adapters (no spend) |
| `staging` | Release candidate, evals, load tests | Seeded/anon data | Real providers with low caps |
| `production` | Customers | Real | Real providers, circuits + caps |

**Core env contract (target):** `DATABASE_URL`, `REDIS_URL`, `JWT_SECRET`, `JWT_REFRESH_SECRET`, `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET`, `R2_PUBLIC_BASE_URL`, `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `GOOGLE_AI_API_KEY`, `ELEVENLABS_API_KEY`, `DEEPGRAM_API_KEY`, `VIDEO_PROVIDER_KEYS`, `EMAIL_API_KEY`, `SENTRY_DSN`, `OTEL_EXPORTER_OTLP_ENDPOINT`, `FEATURE_AI_VIDEO=true|false`, `MAX_WORKSPACE_COGS_RATIO=0.45`, `MOCK_MODE` (frontend demo) — the current `.env.example` keeps `VITE_API_MODE=mock|live` for the frontend boundary.
