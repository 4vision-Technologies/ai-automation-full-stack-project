# 04 — Database Design & Entity Relationship Diagram (ERD)

Related: [03 Architecture](./03-architecture.md) · [05 API](./05-api.md) · [06 AI Engines](./06-ai-engines.md) · [07 Jobs & Rendering](./07-jobs-rendering-exports.md)

Target database: **PostgreSQL 16** (+ `pgvector` optional for embeddings/trend similarity). ORM: **Prisma** with SQL migrations. This schema is a superset of the current frontend contracts in `src/types.ts` (`Project`, `Dna`, `Idea`, `Character`, `Script`, `Scene`, `Production`, `EditState`, `ExportRecord`, `Job`), so the existing UI maps 1:1.

---

## 1. Conventions

| Convention | Rule |
|---|---|
| Primary keys | `text` ULID (sortable, URL-safe) generated app-side, e.g. `prj_01J...`; prefix per entity for debuggability |
| Timestamps | `timestamptz` UTC everywhere: `created_at`, `updated_at`; soft delete `deleted_at timestamptz null` on user-facing aggregates |
| Tenancy | Every workspace-owned row carries `workspace_id`; all queries scoped by it (enforced in repository layer + composite indexes) |
| JSON documents | Structured engine outputs stored as `jsonb` (validated by zod at write time); normalized only where queried/reported (statuses, costs, selections, exports) |
| Enumerations | Postgres enums for stable state machines; `text` with check constraint for provider-extensible values |
| Money & cost | `cost_usd numeric(12,6)`, credits as integer (`1 credit = 1 unit`, defined in plan config), never floats |
| Binary media | Never in Postgres. `assets` rows store storage key + metadata; bytes live in R2/S3 |
| Optimistic concurrency | `projects.rev int` incremented on each mutation |
| Partitioning | `engine_runs`, `job_events` monthly range partitions (retain 12 months); `audit_logs` monthly (retain 24 months) |

---

## 2. ERD — Content & production domain

```mermaid
erDiagram
    WORKSPACES ||--o{ PROJECTS : owns
    PROJECTS ||--o{ REFERENCE_SOURCES : "has versions"
    PROJECTS ||--o{ DNA_REPORTS : has
    PROJECTS ||--o{ IDEAS : generates
    PROJECTS ||--o{ SCRIPTS : versions
    PROJECTS ||--o{ CHARACTERS : "uses/casts"
    PROJECTS ||--o{ EDIT_RENDERS : renders
    PROJECTS ||--o{ EXPORTS : produces
    PROJECTS ||--o{ JOBS : runs

    WORKSPACES ||--o{ CHARACTERS : "library"
    CHARACTERS ||--o{ CHARACTER_ASSETS : "reference pack"
    CHARACTERS ||--o{ CHARACTER_MODELS : "optional LoRA"
    ASSETS ||--o{ CHARACTER_ASSETS : stores

    DNA_REPORTS ||--o{ IDEAS : informs
    SCRIPTS ||--o{ SCENES : contains
    SCENES ||--o{ SCENE_RENDERS : "keyframe/clip/voice"
    SCENE_RENDERS }o--|| ASSETS : output
    CHARACTERS ||--o{ SCENE_RENDERS : "identity ref"

    EDIT_RENDERS }o--|| SCRIPTS : "approved script"
    EDIT_RENDERS }o--|| ASSETS : "draft mp4"
    EXPORTS }o--|| EDIT_RENDERS : "source cut"
    EXPORTS }o--|| ASSETS : "export mp4"

    PROJECTS {
      text id PK
      text workspace_id FK
      text title
      text stage
      text status
      int rev
      text reference_url
      text selected_idea_id
      text active_script_id
      text character_id
      jsonb meta
      timestamptz deleted_at
    }
    WORKSPACES {
      text id PK
      text name
      text slug
      text owner_user_id FK
      text plan_id FK
      bigint credit_balance
      numeric cogs_cap_ratio
      jsonb settings
    }
    REFERENCE_SOURCES {
      text id PK
      text project_id FK
      text url
      text platform
      text source_method
      text creator
      text title
      jsonb metadata
      jsonb compliance
      text fetch_status
    }
    DNA_REPORTS {
      text id PK
      text project_id FK
      int version
      text theme
      text niche
      int score
      text confidence
      jsonb payload
      text engine_run_id FK
    }
    IDEAS {
      text id PK
      text project_id FK
      text dna_report_id FK
      text title
      text source
      int potential
      boolean selected
      jsonb payload
    }
    CHARACTERS {
      text id PK
      text workspace_id FK
      text name
      text role
      text style
      text wardrobe
      text expression
      text pose
      text framing
      text voice_id
      text accent
      jsonb traits
      text identity_token
      bigint identity_seed
      timestamptz locked_at
      jsonb consistency_rules
    }
    CHARACTER_ASSETS {
      text id PK
      text character_id FK
      text asset_id FK
      text kind
      text angle
      text expression
      boolean is_primary
      boolean ai_generated
      boolean approved
    }
    SCRIPTS {
      text id PK
      text project_id FK
      int version
      text title
      text status
      text instruction
      int total_duration_sec
      text engine_run_id FK
      text approved_by FK
      timestamptz approved_at
    }
    SCENES {
      text id PK
      text script_id FK
      int index
      text label
      text on_screen_text
      text vo
      text visual
      text action
      text camera
      text bg_key
      text bg_asset_id FK
      numeric duration_sec
      text transition
      text expression
      text pose
      text sfx
      text motion
      text content_hash
      text status
    }
    SCENE_RENDERS {
      text id PK
      text scene_id FK
      text kind
      text status
      text mode
      text asset_id FK
      text provider
      text model
      text prompt_hash
      jsonb params
      int attempt
      numeric cost_usd
    }
    EDIT_RENDERS {
      text id PK
      text project_id FK
      text script_id FK
      text kind
      jsonb settings
      jsonb timeline
      text status
      text asset_id FK
      int width
      int height
      numeric duration_sec
      numeric cost_usd
    }
    EXPORTS {
      text id PK
      text project_id FK
      text edit_render_id FK
      text platform
      text format
      text aspect
      text resolution
      int width
      int height
      text status
      text asset_id FK
      text file_name
      bigint bytes
      numeric duration_sec
      boolean upscaled
      text native_resolution
      jsonb platform_meta
    }
    ASSETS {
      text id PK
      text workspace_id FK
      text project_id FK
      text kind
      text storage_key
      text mime
      bigint bytes
      int width
      int height
      numeric duration_sec
      text checksum
      jsonb meta
      timestamptz purge_after
    }
```

---

## 3. ERD — Identity, billing, platform & AI ledger

```mermaid
erDiagram
    USERS ||--o{ WORKSPACE_MEMBERS : joins
    WORKSPACES ||--o{ WORKSPACE_MEMBERS : has
    PLANS ||--o{ SUBSCRIPTIONS : "billed as"
    WORKSPACES ||--o{ SUBSCRIPTIONS : holds
    WORKSPACES ||--o{ CREDIT_LEDGER : "append-only"
    WORKSPACES ||--o{ ENGINE_RUNS : consumes
    PROJECTS ||--o{ ENGINE_RUNS : attributes
    JOBS ||--o{ JOB_EVENTS : logs
    JOBS ||--o{ JOB_ATTEMPTS : attempts
    JOBS ||--o{ ENGINE_RUNS : "produced by"
    USERS ||--o{ AUDIT_LOGS : actor
    WORKSPACES ||--o{ NOTIFICATIONS : receives
    WORKSPACES ||--o{ API_KEYS : "optional"
    TREND_SNAPSHOTS }o--|| WORKSPACES : "shared cache"

    USERS {
      text id PK
      text email
      boolean email_verified
      text name
      text avatar_url
      text password_hash
      text oauth_provider
      text oauth_subject
      timestamptz last_login_at
    }
    WORKSPACE_MEMBERS {
      text id PK
      text workspace_id FK
      text user_id FK
      text role
      timestamptz invited_at
      timestamptz joined_at
    }
    PLANS {
      text id PK
      text name
      int monthly_credits
      int max_concurrent_jobs
      int max_resolution
      jsonb features
      numeric monthly_price_usd
    }
    SUBSCRIPTIONS {
      text id PK
      text workspace_id FK
      text plan_id FK
      text stripe_customer_id
      text stripe_subscription_id
      text status
      timestamptz current_period_start
      timestamptz current_period_end
      boolean cancel_at_period_end
    }
    CREDIT_LEDGER {
      text id PK
      text workspace_id FK
      bigint delta
      bigint balance_after
      text reason
      text ref_type
      text ref_id
      text idempotency_key
      timestamptz created_at
    }
    JOBS {
      text id PK
      text workspace_id FK
      text project_id FK
      text queue
      text kind
      text parent_job_id FK
      text status
      int progress
      text phase
      jsonb payload
      jsonb result
      int attempts
      int max_attempts
      text idempotency_key
      text error_code
      text error_message
      text bull_job_id
      timestamptz started_at
      timestamptz finished_at
    }
    JOB_EVENTS {
      text id PK
      text job_id FK
      timestamptz at
      text level
      text phase
      int progress
      text message
      jsonb data
    }
    JOB_ATTEMPTS {
      text id PK
      text job_id FK
      int attempt
      text status
      text error_code
      text error_message
      int provider_status
      int duration_ms
      timestamptz started_at
      timestamptz ended_at
    }
    ENGINE_RUNS {
      text id PK
      text workspace_id FK
      text project_id FK
      text job_id FK
      text engine_id
      text provider
      text model
      text prompt_version
      text status
      bigint input_tokens
      bigint output_tokens
      numeric units
      text unit_type
      numeric cost_usd
      int latency_ms
      text cache_key
      boolean cache_hit
      text error_code
    }
    TREND_SNAPSHOTS {
      text id PK
      text niche
      text region
      text platform
      jsonb payload
      text source
      timestamptz expires_at
    }
    AUDIT_LOGS {
      text id PK
      text workspace_id FK
      text actor_user_id FK
      text action
      text target_type
      text target_id
      jsonb metadata
      text ip
      timestamptz created_at
    }
    NOTIFICATIONS {
      text id PK
      text user_id FK
      text workspace_id FK
      text type
      text title
      text body
      text link
      timestamptz read_at
    }
    API_KEYS {
      text id PK
      text workspace_id FK
      text name
      text key_prefix
      text key_hash
      text role
      timestamptz last_used_at
      timestamptz revoked_at
    }
```

---

## 4. Table specifications (core)

Only non-obvious columns and constraints are listed; common columns (`created_at`, `updated_at`) apply to all mutable tables.

### 4.1 Identity, workspace, billing

| Table | Key columns | Constraints / notes |
|---|---|---|
| `users` | `id`, `email citext unique`, `name`, `avatar_url`, `password_hash null`, `oauth_provider`, `oauth_subject`, `email_verified_at`, `last_login_at` | Unique `(oauth_provider, oauth_subject)`; password optional for OAuth-only users |
| `workspaces` | `id`, `name`, `slug unique`, `owner_user_id`, `plan_id`, `credit_balance bigint`, `cogs_cap_ratio numeric(4,2) default 0.45`, `settings jsonb`, `deleted_at` | `credit_balance` denormalized from ledger for fast checks; updated only in tx with ledger insert |
| `workspace_members` | `id`, `workspace_id`, `user_id`, `role enum('owner','admin','editor','viewer')`, `invited_email`, `invited_at`, `joined_at` | Unique `(workspace_id, user_id)`; at most one `owner` enforced in service layer |
| `plans` | `id`, `name`, `monthly_price_usd`, `monthly_credits`, `max_concurrent_jobs`, `max_resolution enum('720p','1080p','4K')`, `features jsonb` (ai_video, upscaling, seats, retention_days) | Seeded: free, starter, creator, studio (see [10 §5](./10-costs-optimization.md)) |
| `subscriptions` | `id`, `workspace_id`, `plan_id`, `stripe_customer_id`, `stripe_subscription_id unique`, `status enum('trialing','active','past_due','canceled','incomplete')`, `current_period_start/end`, `cancel_at_period_end` | Updated only by Stripe webhook handler; idempotent by event id |
| `credit_ledger` | `id`, `workspace_id`, `delta bigint`, `balance_after bigint`, `reason enum('plan_grant','topup','reserve','settle_refund','adjustment','expire')`, `ref_type`, `ref_id`, `idempotency_key unique`, `created_at` | Append-only; no updates/deletes. Reservation = negative delta on enqueue linked to `job_id`; settlement records refund or extra debit |
| `api_keys` | `id`, `workspace_id`, `name`, `key_prefix`, `key_hash`, `role`, `last_used_at`, `revoked_at` | P2; hash with argon2/bcrypt-like KDF; shown once |

### 4.2 Projects & research

| Table | Key columns | Constraints / notes |
|---|---|---|
| `projects` | `id`, `workspace_id`, `title`, `stage enum(step_key)`, `status enum(project_status)`, `rev int default 1`, `reference_url`, `reference_platform`, `selected_idea_id`, `active_script_id`, `character_id`, `settings jsonb`, `meta jsonb` (`{ engines: { dna, ideas, character, script, video, edit, export } }` — same shape as current UI), `deleted_at` | Index `(workspace_id, updated_at desc) where deleted_at is null`; `stage` mirrors `StepKey`: `reference|dna|ideas|character|script|production|edit|export`; `status` tracks state machine in [02 §4](./02-workflows.md) |
| `reference_sources` | `id`, `project_id`, `url`, `platform enum('youtube','tiktok','instagram','facebook','other')`, `source_method enum('oembed','public_metadata','official_api','manual')`, `creator`, `title`, `metadata jsonb` (only permitted metadata: title, author, thumbnail url, duration if exposed, oEmbed html), `compliance jsonb` (`{ media_downloaded: false, robots_respected: true, notes: [] }`), `fetch_status enum('ok','partial','unreachable','not_permitted')`, `fetched_at` | No video/audio binaries or transcripts of third-party content stored. Index `(project_id, fetched_at desc)` |
| `dna_reports` | `id`, `project_id`, `version int`, `theme`, `niche`, `sub_niche`, `score int check 0..100`, `confidence enum('high','medium','low')`, `payload jsonb` (full Dna structure matching `src/types.ts Dna`), `source_summary jsonb`, `engine_run_id` | Unique `(project_id, version)`. Current Dna JSON contract is reused verbatim |
| `ideas` | `id`, `project_id`, `dna_report_id`, `title`, `angle`, `source enum('ai','custom')`, `potential int`, `selected boolean`, `payload jsonb` (hook/tension/insight/proof/shift/cta/onScreen/bgs/tags/format/duration/whyNow), `originality jsonb` (`{ overlap_score, checked_at }`) | Partial unique index one `selected = true` per project (or enforced in tx clearing others) |
| `trend_snapshots` | `id`, `niche`, `region`, `platform`, `payload jsonb`, `source`, `expires_at` | Index `(niche, region, platform, expires_at)`; global cache, not workspace-scoped content |

### 4.3 Characters

| Table | Key columns | Constraints / notes |
|---|---|---|
| `characters` | `id`, `workspace_id`, `name`, `role`, `description`, `style`, `wardrobe`, `expression`, `pose`, `framing`, `voice_id`, `voice_provider`, `voice_clone_consent boolean default false`, `accent`, `traits jsonb` (≤6 strings), `preset_id`, `identity_token text unique`, `identity_seed bigint`, `identity_fingerprint`, `consistency_rules jsonb`, `locked_at`, `deleted_at` | Character library is workspace-scoped; projects reference via `projects.character_id` (a project may also hold a snapshot copy in `meta` for immutability of past renders) |
| `character_assets` | `id`, `character_id`, `asset_id`, `kind enum('front','three_quarter','side','back','full_body','expression','upload','generated_ref')`, `angle text`, `expression text`, `is_primary boolean`, `ai_generated boolean`, `approved boolean`, `created_at` | Index `(character_id, kind)`; at most one `is_primary` per character (partial unique index) |
| `character_models` | `id`, `character_id`, `provider`, `model_ref`, `status enum('training','ready','failed','retired')`, `training_cost_usd`, `qa_notes`, `created_at` | P2 optional LoRA/fine-tune records |

### 4.4 Scripts, scenes, renders

| Table | Key columns | Constraints / notes |
|---|---|---|
| `scripts` | `id`, `project_id`, `version int`, `title`, `hook`, `cta`, `angle`, `instruction`, `total_duration_sec int`, `status enum('draft','approved','archived')`, `engine_run_id`, `approved_by`, `approved_at`, `deleted_at` | Unique `(project_id, version)`; at most one `approved` per project (partial unique index). Editing an approved script creates a new `draft` version and clears approval |
| `scenes` | `id`, `script_id`, `project_id`, `index int`, `label`, `title`, `on_screen_text`, `vo`, `visual`, `action`, `camera`, `bg_key`, `bg_asset_id`, `duration_sec numeric(5,2) check 2.5..20`, `transition`, `expression`, `pose`, `sfx`, `motion enum('in','out','pan-left','pan-right')`, `mode enum('still_motion','image_to_video','stock') default 'still_motion'`, `content_hash text` (sha256 of generation-relevant fields + character lock + style), `status enum('draft','ready_keyframe','ready_clip','keyframe_failed','clip_failed')` | Unique `(script_id, index)` (reorder rewrites indexes in tx); `content_hash` drives keyframe/clip caching and invalidation |
| `scene_renders` | `id`, `scene_id`, `project_id`, `kind enum('keyframe','clip','voice')`, `mode`, `status enum('queued','running','ready','failed','superseded')`, `asset_id`, `provider`, `model`, `prompt_version`, `prompt_hash`, `params jsonb`, `cost_usd`, `attempt int`, `error_code`, `created_at`, `completed_at` | Partial unique index: at most one `ready` render per `(scene_id, kind)` — new ready render supersedes previous in same tx. Index `(scene_id, kind, created_at desc)` |
| `edit_renders` | `id`, `project_id`, `script_id`, `kind enum('draft','final')`, `settings jsonb` (EditSettings), `timeline jsonb` (timeline document, see [07 §4](./07-jobs-rendering-exports.md)), `status enum('queued','running','ready','failed','superseded')`, `asset_id`, `poster_asset_id`, `srt_asset_id`, `width int`, `height int`, `duration_sec numeric(6,2)`, `cost_usd`, `error_code`, `created_at`, `completed_at` | At most one `ready draft` per project (partial unique). Index `(project_id, created_at desc)` |

### 4.5 Exports & assets

| Table | Key columns | Constraints / notes |
|---|---|---|
| `exports` | `id`, `project_id`, `workspace_id`, `edit_render_id`, `platform enum('youtube','tiktok','instagram','facebook','other')`, `preset_id`, `format` (`mp4`), `aspect enum('9:16','16:9','1:1','4:5')`, `resolution enum('720p','1080p','4K')`, `width int`, `height int`, `fps int`, `status enum('queued','rendering','ready','error','canceled')`, `progress int`, `asset_id`, `file_name`, `bytes bigint`, `duration_sec numeric(6,2)`, `native_resolution text`, `upscaled boolean default false`, `platform_meta jsonb` (suggested title/description/hashtags, aspect policy applied), `error_message`, `attempt int`, `created_at`, `completed_at` | Index `(project_id, created_at desc)`, `(workspace_id, status)` |
| `assets` | `id`, `workspace_id`, `project_id null`, `kind enum('upload','character_ref','keyframe','clip','voice','music','sfx','poster','draft','export','caption_srt','archive','brand')`, `storage_key text unique`, `mime`, `bytes bigint`, `width`, `height`, `duration_sec`, `checksum text` (sha256), `meta jsonb`, `created_by_job_id`, `purge_after timestamptz`, `deleted_at` | `storage_key` pattern `ws/{workspaceId}/{kind}/{yyyy}/{mm}/{ulid}.{ext}`; content-addressed variants may include checksum in key. Lifecycle GC uses `purge_after` |
| `outbox_events` | `id`, `aggregate_type`, `aggregate_id`, `event_type`, `payload jsonb`, `status enum('pending','processed','failed')`, `attempts`, `available_at`, `processed_at` | Dispatcher claims with `FOR UPDATE SKIP LOCKED` |

### 4.6 Jobs, engine runs, platform

| Table | Key columns | Constraints / notes |
|---|---|---|
| `jobs` | `id`, `workspace_id`, `project_id null`, `queue enum('research','content','render','export','maintenance')`, `kind text` (see [07 §1](./07-jobs-rendering-exports.md)), `parent_job_id`, `status enum('queued','running','done','error','canceled')`, `progress int 0..100`, `phase text`, `payload jsonb`, `result jsonb`, `attempts int`, `max_attempts int`, `idempotency_key text`, `error_code`, `error_message`, `bull_job_id`, `cancel_requested boolean`, `created_at`, `started_at`, `finished_at` | Unique `(idempotency_key)` where not null; index `(project_id, created_at desc)`, `(status, queue)`; job IDs are ULIDs also used as BullMQ `jobId` for dedupe |
| `job_events` | `id`, `job_id`, `at`, `level enum('info','warn','error')`, `phase`, `progress`, `message`, `data jsonb` | Monthly partitions; drives SSE replay (`Last-Event-ID`) |
| `job_attempts` | `id`, `job_id`, `attempt`, `status`, `error_code`, `error_message`, `provider_status`, `duration_ms`, `started_at`, `ended_at` | Unique `(job_id, attempt)` |
| `engine_runs` | `id`, `workspace_id`, `project_id null`, `job_id null`, `engine_id enum(7 engine ids)`, `provider`, `model`, `prompt_version`, `status enum('ok','error','cache_hit','skipped')`, `input_tokens`, `output_tokens`, `units numeric`, `unit_type enum('tokens','images','seconds','minutes','characters','megapixels','cpu_seconds')`, `cost_usd numeric(12,6)`, `latency_ms`, `cache_key`, `error_code`, `created_at` | Monthly partitions; index `(workspace_id, created_at)` for usage dashboards, `(project_id)` for per-video cost |
| `audit_logs` | `id`, `workspace_id null`, `actor_user_id null`, `action text` (e.g. `project.delete`, `member.role_change`, `export.download`, `auth.login`), `target_type`, `target_id`, `metadata jsonb`, `ip inet`, `user_agent`, `created_at` | Append-only; admin/security review |
| `notifications` | `id`, `user_id`, `workspace_id`, `type`, `title`, `body`, `link`, `read_at`, `created_at` | Index `(user_id, read_at, created_at desc)` |
| `webhook_events` | `id`, `provider` (`stripe`, provider callbacks), `event_id unique`, `type`, `payload jsonb`, `processed_at`, `error` | Idempotency for inbound webhooks |
| `feature_flags` | `key`, `workspace_id null`, `enabled boolean`, `config jsonb` | Internal ops |

---

## 5. Key design notes

### 5.1 Mapping current frontend state → normalized tables

| Current project JSON (`src/types.ts`) | Storage |
|---|---|
| `reference` | latest `reference_sources` row |
| `dna` | latest `dna_reports.payload` |
| `ideas`, `selectedIdeaId` | `ideas` rows (`selected` flag) |
| `character` | `characters` row + `character_assets` (project snapshot in `projects.meta.characterSnapshot` when needed for historical renders) |
| `script` (+`scenes`) | active `scripts` row + `scenes` rows |
| `production.frames[]` | `scene_renders` (`kind='keyframe'`) joined to `assets` |
| `edit` | latest ready `edit_renders` row (`settings`, `timeline`, asset) |
| `exports[]` | `exports` rows |
| `meta.engines` | derived from latest successful `engine_runs` per slot; kept denormalized in `projects.meta.engines` for UI parity |
| `stage`, `rev` | `projects.stage`, `projects.rev` |

API responses keep returning the aggregated `Project` shape (assembled by the service from these tables), so the current frontend keeps working unchanged.

### 5.2 Idempotency & dedupe keys

| Operation | Key |
|---|---|
| Credit movement | `ledger.idempotency_key = "{kind}:{ref_id}:{attempt}"` |
| Engine call | `cache_key = sha256(engine_id|model|prompt_version|canonical(input))` |
| Scene keyframe/clip | `scene_renders` partial unique on `(scene_id, kind)` for `ready`; generation key = `scene.content_hash` + provider/model/params |
| Job enqueue | `jobs.idempotency_key = "{projectId}:{kind}:{payloadHash}"` within 10-minute window; BullMQ `jobId = job.id` |
| Stripe webhook | `webhook_events.event_id` unique |

### 5.3 Indexes & query patterns

- Dashboard list: `SELECT ... FROM projects WHERE workspace_id = $1 AND deleted_at IS NULL ORDER BY updated_at DESC LIMIT 50` → partial index.
- Job stream: `SELECT * FROM job_events WHERE job_id = $1 AND id > $lastId ORDER BY id` → index `(job_id, id)`.
- Usage rollups: `SELECT engine_id, sum(cost_usd) FROM engine_runs WHERE workspace_id = $1 AND created_at >= $from GROUP BY engine_id` → index `(workspace_id, created_at)`. Nightly rollup table `usage_daily(workspace_id, day, engine_id, credits, cost_usd, runs)` materialized for dashboards.
- Stale job reaper: `SELECT id FROM jobs WHERE status='running' AND updated_at < now() - interval '10 minutes'`.

### 5.4 Retention & deletion

| Data | Retention | Mechanism |
|---|---|---|
| Projects | Soft-deleted 30 days, then purged | `deleted_at` + maintenance GC |
| Uploads/character refs | Life of workspace/character | Cascade + asset GC |
| Keyframes, clips, voice, drafts | 30 days after final export or project inactivity (plan-dependent: paid plans 90–365 days) | `assets.purge_after`, `asset.gc` job |
| Exports | Plan retention (Free 7d, Starter 30d, Creator 90d, Studio 365d) | `assets.purge_after` |
| Engine runs / job events | 12 months hot, then archive to object storage (Parquet/NDJSON) | Partition drop + archive job |
| Audit logs | 24 months | Partition drop |
| Credit ledger | Life of workspace + 7 years (financial record) | No deletion |

### 5.5 Migration & seeding plan

1. Prisma schema per this document; `prisma migrate dev` for local, `prisma migrate deploy` in CI/CD.
2. Seed: `plans` (4 rows), music library metadata, background catalogue, character presets, demo workspace (optional).
3. Compatibility: a `ProjectAggregator` repository method builds the legacy `Project` JSON from normalized rows so `GET /api/v1/projects/:id` remains drop-in for `src/types.ts`. The mock layer (`src/mock/store.ts`) continues to emulate the same shape in demo mode.
