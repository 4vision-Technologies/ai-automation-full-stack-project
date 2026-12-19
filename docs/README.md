# Origyn Studio — Technical Documentation Set

**AI Multi-Platform Content Automation SaaS** — reference analysis → original AI content → character-consistent scenes → automated video editing → multi-platform export.

> **Status:** Planning & architecture complete. **No backend/application code has been written for this scope yet** — per the brief, documentation and architectural decisions come first. The repository currently holds the verified React + Vite mockup studio (7 independent mock engine modules in `src/mock/engines/`) and an Express prototype in `server/`. This documentation set is the implementation contract for the real platform.

---

## Documents

| # | Document | What it answers |
|---|---|---|
| 01 | [PRD — Product Requirements](./01-prd.md) | Problem, users, goals/metrics, scope & non-goals, functional requirements (FR-ACC/RES/CHR/SCR/EDT/EXP/JOB) with acceptance criteria, non-functional requirements, product rules, risk summary |
| 02 | [User Journeys & Workflows](./02-workflows.md) | Personas, 8-step studio flow, project state machine, invalidation matrix, phase-by-phase sequence/flow diagrams, UX states, notifications, user-facing error taxonomy |
| 03 | [System Architecture](./03-architecture.md) | Principles, high-level architecture diagram, frontend & backend architecture, module boundaries, worker topology, AI integration architecture, folder structure, deployment topology, ADRs, environments/config |
| 04 | [Database Design & ERD](./04-data-model.md) | Conventions, ERD (content/production + identity/billing/AI ledger), ~30 table specs, mapping from `src/types.ts`, idempotency keys, indexes, retention, migration plan |
| 05 | [API Architecture & Endpoints](./05-api.md) | `/api/v1` conventions, legacy-compatibility map, auth, workspaces/billing, projects/research, characters, script, production, editing, exports, jobs + SSE, meta/config, assets, admin, rate limits, contract examples |
| 06 | [Core AI Engine Designs](./06-ai-engines.md) | Shared engine contract & guardrails, and full specs for the 7 engines: Content DNA, Trend Discovery, Character Consistency, AI Director, AI Video Generation, Automated Video Editing, Platform Optimization; originality/moderation/provenance; eval targets |
| 07 | [Jobs, FFmpeg Pipeline, Exports & Media](./07-jobs-rendering-exports.md) | Queue/job catalogue, flow orchestration & progress, checkpointing/recovery/cancel, FFmpeg timeline + filter graphs + encode profiles + verification, retry/fallback/DLQ policy, export presets & 4K honesty policy, R2 storage layout & lifecycle |
| 08 | [Security, Billing, Compliance & Limitations](./08-security-billing-compliance.md) | Authentication & sessions, RBAC/multi-tenancy, subscriptions & credit ledger, security controls, privacy/GDPR, copyright/originality/AI policy, platform API compliance, **explicit technical limitations**, launch checklist |
| 09 | [Technology Comparisons](./09-tech-comparisons.md) | Weighted evaluation matrices for stack + LLM, image, video, voice, STT, music licensing; recommended primary/fallback per layer (with pricing caveat) |
| 10 | [Costs & AI Optimization](./10-costs-optimization.md) | Unit cost model per engine, COGS per 60 s video by tier, monthly infra costs at 4 scales, credit price list, plan catalogue ($0/$19/$49/$149), margin & break-even, 16 optimization strategies, cost governance |
| 11 | [Roadmap, MVP, Testing & Deployment](./11-roadmap-testing-deployment.md) | Phased plan with Gantt & milestones, **recommended MVP cut**, validation metrics, testing pyramid, engine eval harness, CI/CD pipeline, SLOs/runbooks, risk register, open decisions, launch checklist |

---

## One-screen summary

### What we are building
A SaaS where a creator pastes a public social URL, receives a **Content DNA report** (patterns only — never copies) and **original content ideas**, builds a **consistent AI character** from uploaded references, gets an **editable/approvable script & storyboard**, generates **keyframes/video scenes**, has the platform **auto-edit** them (voiceover, captions, music, transitions, grading) and **exports** platform-ready MP4s for YouTube, TikTok, Instagram and Facebook — asynchronously, with progress, retries and per-video cost tracking.

### Recommended MVP (10–12 weeks, then ~6 weeks hardening)
**One paid loop:** `URL → DNA + ideas → character upload (1–3 refs) + voice → script/storyboard approve → keyframes → draft render (still-motion + TTS + captions + music) → export TikTok/Reels/Shorts 9:16 + YouTube 16:9 at 720p/1080p → download`, with Stripe Starter/Creator plans, credits, SSE progress and admin DLQ/cost views.
**Deferred to v1.1+:** public per-scene AI video (implemented behind `FEATURE_AI_VIDEO`), native 4K (4K = flagged upscale, Studio only), teams UI, turnaround generation, LoRA models, automated publishing, Next.js migration.

### Target stack
Next.js 15 (target; **existing React+Vite studio stays for MVP**) · NestJS 11 modular monolith + standalone BullMQ 5 worker app · PostgreSQL 16 + Prisma · Redis 7 + BullMQ Flows · Cloudflare R2 · FFmpeg 7 on CPU containers · SSE for job progress · Stripe · Fly.io/Railway for MVP → AWS ECS Fargate at scale · AI via config-driven multi-provider adapters: **Claude (LLM primary) → OpenAI → Gemini**, **OpenAI gpt-image (keyframes) → Imagen → Flux**, **Veo Fast (clips) → Kling → still-motion fallback**, **OpenAI TTS (Standard) / ElevenLabs (Premium)**, **Deepgram (alignment fallback)**.

### Seven independent engines
1. Content DNA · 2. Trend Discovery · 3. Character Consistency · 4. AI Director · 5. AI Video Generation · 6. Automated Video Editing · 7. Platform Optimization — each with typed contract, prompt library, provider adapters, `engine_runs` accounting, eval golden set. Their mock implementations in `src/mock/engines/*.ts` define the shared `EngineMeta` and data shapes.

### Unit economics (planning estimates)
- Standard 60 s video: **≈ 415 credits ($2.07 list)**, COGS **≈ $0.80**, margin ≈ 61%. Premium ≈ $5.43 / COGS $2.62. Max with 2 i2v clips + 4K ≈ $8.10 / COGS $4.42.
- Plans: **Free** (100 trial credits, 720p, watermark) · **Starter $19** (3,800 credits, ~9 videos) · **Creator $49** (9,800 credits, watermark-free, i2v) · **Studio $149** (29,800 credits, 4K-upscaled, priority). Top-ups from $10 / 2,000 credits.
- Fixed infra MVP ≈ **$250–$550/mo**; break-even ≈ **110–140 paying workspaces** at ≈ $2,500/mo fixed operating cost. All prices are indicative — re-verify in [09 §Pricing caveat](./09-tech-comparisons.md).

### Top technical limitations (accepted & surfaced in product)
| Limitation | Handling |
|---|---|
| Not every social URL returns full data | Metadata-only fetchers (oEmbed/public metadata/official APIs); confidence `high/medium/low`; no media download |
| AI cannot guarantee virality | Scores labeled heuristic "pattern fit — not a guarantee"; `whyNow` separates observed vs inferred |
| Single character image is often insufficient | Prompt for multi-angle reference pack; identity lock + QA retake; target ≥ 85% identity pass (not 100%) |
| 4K export ≠ native 4K | `upscaled: true` + `native_resolution` + "Upscaled 4K" badge + metadata note; no native 4K generation in v1 |
| Original content only | No copying of videos/scripts/branding; originality screen (≥ 12% 5-gram or ≥ 12-word match fail); owned music/fonts; consent for likeness & voice |
| Async generation needs resilience | BullMQ + outbox enqueue; checkpoints; bounded retries with fallback chains; circuit breakers; stalled-job reaper; credit settle/refund; SSE progress |
| AI video clips cost/short (5–10 s) | Hybrid pipeline: `still_motion` via FFmpeg default; i2v opt-in for hook/climax, plan-gated, falls back to still-motion |

Full list in [08 §8](./08-security-billing-compliance.md#8-technical--product-limitations-explicit).

---

## Suggested reading order

| If you are… | Read |
|---|---|
| Founder / PM / stakeholder | 01 → 02 → 11 §2–§3 → 10 §5 → 08 §8 |
| New engineer onboarding | 03 → 04 → 05 → 06 → 07 → 11 §5–§6 |
| Backend engineer | 03 §4 → 04 → 05 → 07 → 08 §1–§4 |
| AI engineer | 06 → 09 → 10 §2–§3, §6 → 11 §5.2 |
| DevOps / SRE | 03 §5.4, §7 → 07 §3, §7 → 11 §6 |
| Finance / ops | 10 → 08 §3 → 11 §7 |

---

## Relationship to the current repository

| Repo area | Role in the plan |
|---|---|
| `src/` (React 19 + Vite SPA, Studio steps, Settings, `api.ts` boundary) | **MVP frontend**. `src/api.ts` switches to the live API via `VITE_API_MODE=live`; async endpoints follow [05 §10.3](./05-api.md) (`202 { project, jobId }` + job await helper) |
| `src/mock/engines/*.ts`, `src/mock/store.ts` | Reference shapes for `EngineMeta`, `Project` aggregate and deterministic demo mode (zero provider cost) |
| `src/types.ts` | Canonical frontend contracts; DB normalization maps 1:1 via `ProjectAggregator` ([04 §5.1](./04-data-model.md)) |
| `server/` (Express prototype) | Contract reference for request/response bodies ([05 §1.3](./05-api.md)); replaced by `apps/api` (NestJS) |
| `docs/` (this folder) | Implementation contract for the full SaaS platform |

Target monorepo layout is sketched in [03 §4.3](./03-architecture.md); MVP migration sequence is in [11 §2–§3](./11-roadmap-testing-deployment.md).

---

## Documentation conventions

- Diagrams use Mermaid (`flowchart`, `sequenceDiagram`, `stateDiagram-v2`, `erDiagram`, `gantt`).
- Cross-references use `[NN §x]` with relative links; section numbers referenced across docs: error taxonomy → [02 §8](./02-workflows.md), timeline/FFmpeg → [07 §4](./07-jobs-rendering-exports.md), retry policy → [07 §5](./07-jobs-rendering-exports.md), export profiles → [07 §6](./07-jobs-rendering-exports.md), auth → [08 §1](./08-security-billing-compliance.md), limitations → [08 §8](./08-security-billing-compliance.md), plans → [10 §5](./10-costs-optimization.md), evals → [11 §5](./11-roadmap-testing-deployment.md).
- Money is USD; provider pricing is indicative and must be re-verified before contracting.
- Identifiers used consistently across docs: plans `free|starter|creator|studio`; queues `research|content|render|export|maintenance`; engine ids `content-dna|trend-discovery|character-consistency|ai-director|ai-video-generation|auto-video-editing|platform-optimization`; scene modes `still_motion|image_to_video|stock`; credit reasons `plan_grant|topup|reserve|settle_refund|adjustment|expire`.
