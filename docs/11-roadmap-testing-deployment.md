# 11 — Development Roadmap, MVP Recommendation, Testing & Deployment

Related: [01 PRD](./01-prd.md) · [02 Workflows](./02-workflows.md) · [03 Architecture](./03-architecture.md) · [04 Data Model](./04-data-model.md) · [05 API](./05-api.md) · [06 AI Engines](./06-ai-engines.md) · [07 Jobs & Rendering](./07-jobs-rendering-exports.md) · [08 Security & Billing](./08-security-billing-compliance.md) · [10 Costs](./10-costs-optimization.md)

This document closes the planning phase: phases and milestones (§1–§2), the recommended MVP cut (§3), team and workstreams (§4), testing and the engine eval harness (§5), CI/CD and deployment (§6), risk register (§7), and open decisions (§8).

---

## 1. Delivery approach

- **Ship vertically, phase by phase:** each phase delivers a working slice from UI through API/worker to real providers, behind feature flags, deployed to staging. The existing React+Vite studio (`src/`) and its mock engines (`src/mock/engines/*`) are the UX reference and remain the demo mode; backend work plugs in behind `src/api.ts` (`VITE_API_MODE=live`).
- **Contracts first:** `packages/contracts` zod schemas + OpenAPI are written before implementation; workers, API, and web all import the same types.
- **Team assumption (planning baseline):** 2 full-stack engineers (React/TS), 1 backend/platform engineer (NestJS/Postgres/queues), 1 AI engineer (prompts/adapters/evals/FFmpeg pipeline), 0.5 product designer, 0.5 QA/automation. ≈ 4.5 FTE.
- **Estimate:** **MVP in 10–12 weeks**; public beta in **~16–18 weeks**; full v1 (remaining P1 features) by ~week 24.

---

## 2. Phases, milestones & timeline

```mermaid
gantt
    title Origyn Studio — delivery plan (weeks)
    dateFormat  YYYY-MM-DD
    axisFormat  W%V
    section Phase 0 — Foundations
    Monorepo, contracts, DB, auth, CI/CD, staging      :p0, 2027-01-04, 14d
    section Phase 1 — AI Research Engine (MVP)
    Metadata fetchers, Content DNA, Trend Discovery     :p1a, after p0, 21d
    Jobs+SSE, credits ledger, Studio live wiring       :p1b, after p0, 21d
    M1 Research live                                    :milestone, after p1b, 0d
    section Phase 2 — AI Content Studio (MVP)
    Characters, uploads, identity lock, keyframes       :p2a, after p1b, 21d
    AI Director, storyboard versions, approval, moderation :p2b, after p1a, 21d
    M2 Studio live                                      :milestone, after p2a, 0d
    section Phase 3 — AI Video Production (MVP)
    TTS, alignment, captions, timeline, FFmpeg draft    :p3a, after p2a, 21d
    i2v clips (flag), retakes, quality passes           :p3b, after p3a, 14d
    M3 Draft render live                                :milestone, after p3a, 0d
    section Phase 4 — Export & Distribution (MVP)
    Export presets, reframe, 4K policy, bundles, Stripe :p4a, after p3a, 14d
    M4 MVP complete                                     :milestone, after p4a, 0d
    section Phase 5 — Hardening & launch
    Security, load, closed beta, pricing, public beta   :p5, after p4a, 28d
```

| Phase | Weeks | Scope (epics) | Exit criteria / milestone |
|---|---|---|---|
| **0 — Foundations & contracts** | 1–2 | Monorepo (`apps/web`, `apps/api`, `apps/worker`, `packages/*`); Prisma schema + first migration + seed; email/password + Google OAuth; workspaces/roles; project CRUD; outbox + queue skeleton + job/SSE endpoints; provider accounts + terms review; staging/preview environments; CI pipeline | **M0:** staging deploy on merge; user can sign up, log in, create/list/delete projects; mock adapters respond through the real API; OpenAPI published; authorization matrix tests green |
| **1 — AI Research Engine** | 2–5 | Reference URL validation + SSRF guard; YouTube Data API / oEmbed / OpenGraph metadata fetchers with compliance flags; real LLM adapter (Claude primary, OpenAI fallback) + router/circuit breaker; Engine 01 Content DNA (prompt v1, rubric, confidence); Engine 02 Trend Discovery + custom topic; ideas UI wiring; credit ledger reserve/settle; job progress SSE in Studio | **M1:** a public YouTube channel URL and a TikTok/Instagram URL (degraded path) produce a DNA report + ≥ 3 ideas end-to-end in staging; schema validity 100% on golden set; DNA p95 ≤ 45 s; originality violations 0; credits debited/refunded correctly |
| **2 — AI Content Studio** | 5–8 | Character library + upload presigned flow (EXIF strip, resize, validation); identity lock + multi-angle reference pack UI (upload kinds, optional turnaround P1); Engine 04 AI Director: script + storyboard schema, 2-pass originality screen, moderation; script versions, editing, approval flow, scene regeneration; Engine 05 keyframes (real image adapter, reference conditioning, `still_motion` mode), visual QA score, retake flow; production flow `production.build` with fan-out | **M2:** from an approved idea and uploaded character → approved 6-scene script → 6 keyframes; keyframe acceptance ≥ 85% on benchmark; identity pass ≥ 85% hybrid; approval blocks production until approved; invalidation works when character/script changes |
| **3 — AI Video Production** | 8–12 | Engine 06: TTS routing (Standard default, Premium tier), alignment, ASS caption styles, music catalogue integration, timeline builder (deterministic, cached), FFmpeg pipeline (`draft` profile, zoompan, xfade, loudnorm, faststart), progress phases, poster + SRT; edit settings UI wiring; `production.clip` adapter behind `FEATURE_AI_VIDEO` (Veo Fast primary → Kling fallback → still-motion fallback) | **M3:** 60 s vertical draft renders from timeline with captions, music ducking and −14 ±1 LUFS; render success ≥ 98% stitched in staging load; A/V sync ≤ 100 ms; caption timing ≤ 150 ms; i2v flag works in staging with fallback; golden FFmpeg tests green |
| **4 — Export & Distribution** | 11–14 | Engine 07: preset catalogue, render path selection, reframe policies (crop/blur-pad), captions re-rendered at target canvas, 4K upscale policy (`upscaled` flag, Studio gate), watermarking, platform metadata suggestions, file naming, bundles ZIP, signed downloads; export UI wiring; Stripe products/prices, Checkout/Portal/webhooks, plans & limits enforcement (resolution, concurrency, retention), top-ups, past-due flow; email notifications | **M4 (MVP complete):** one project exported to TikTok 9:16, Reels 9:16, YouTube 16:9, IG Feed 1:1 at 720p/1080p with correct dimensions, loudness and safe areas; 4K export flagged "Upscaled"; Stripe test-mode subscription + top-up + cancel flows verified; limits enforced per plan |
| **5 — Hardening, beta & launch** | 14–18 | Security review + external pen test; load tests (50 concurrent renders, queue depth autoscale); eval harness tuning & prompt v2 iterations; observability dashboards/alerts/runbooks; privacy/legal docs (ToS, DPA, AUP, sub-processors); onboarding polish; closed beta (25–50 creators) → fix list → public beta launch | **M5:** SLOs met for 2 consecutive weeks; 0 P0/P1 security findings open; UAT acceptance per phase signed; landing/pricing live; support runbooks ready; public beta live |
| **6 — v1 (post-MVP)** | 18–24 | Character turnaround generation, team invites/roles UI, script version restore, magic link + MFA, native exports queue priority, bundles history, Studio Next.js migration for marketing/auth, batch pricing adjustments, P1 items from feedback | v1.0 release |

---

## 3. Recommended MVP (build and test before the full SaaS)

### 3.1 MVP scope (what ships in ~10–12 weeks)

**One complete, paid, reliable loop for a solo creator making short-form videos:**

`public reference URL → DNA + ideas → pick/enter idea → upload 1–3 character images + voice → generate & approve script/storyboard → generate keyframes (still-motion scenes) → render draft with VO, captions, music, transitions → export to TikTok/Reels/YouTube formats at 720p/1080p → download`

| Included in MVP | Explicitly deferred (v1.1+) |
|---|---|
| Email/password + Google OAuth, single personal workspace + invites (API ready, UI minimal) | Teams UI, Apple OAuth, magic link, MFA, SSO, API keys |
| Reference analysis via permitted metadata; TikTok links require user-provided context when clip details are unavailable | Meta Graph API app review, official trend APIs |
| Engines 01, 02, 04 with Claude primary + OpenAI fallback; cache + originality + moderation | Third LLM candidate routing, batch APIs for user flows |
| Character upload + multi-angle reference pack + identity lock + keyframe generation (OpenAI primary, fallback Flux/Imagen) | Turnaround generation, LoRA character models, premium image tier UI (API flag only) |
| Script/storyboard versions, editing, approval gate, scene regenerate | Script collaboration/comments, restore UI (endpoint exists) |
| TTS Standard voices (OpenAI) + 1–2 Premium voices (ElevenLabs) as feature-flagged option; captions styles (bold/clean); music from a 6–10 track owned catalogue; FFmpeg draft 1080-class; timeline build/verify; retake per scene | Full voice catalogue, custom music upload, pronunciation overrides, `final` profile, GPU encoding |
| `still_motion` scenes only in public UI; `production.clip` (i2v) implemented behind `FEATURE_AI_VIDEO` and enabled for internal/friendly beta on Studio plan only | Public i2v on all plans, 6-clip Studio mode, native 4K clips |
| 4 presets: `tiktok`, `reels`, `youtube-shorts` (9:16), `youtube` (16:9); 720p/1080p; 4K upscaled behind Studio flag (can be disabled at launch) | `ig-feed`, `facebook` (config only), automated publishing |
| Stripe subscriptions (Free trial, Starter, Creator) + top-ups; Studio plan configured but sales-assisted; credit estimates, reserve/settle, limits, past-due grace | Annual billing UI, invoicing, coupons, referral credits |
| Async jobs for everything provider-bound, SSE progress, retry/fallback, checkpoints, cancel, credit ledger, admin job/DLQ view, per-video cost view (API) | Admin analytics UI polish, usage dashboard graphs (basic table in MVP) |
| Existing React+Vite Studio on live API; Settings shows engine status; Docker Compose dev env; staging + production on Fly/Railway + Neon + Upstash + R2 | Next.js migration, marketing site full build (simple landing page only) |

### 3.2 Why this cut

- It preserves the **entire user journey** already prototyped in the UI, so beta feedback tests the real product hypothesis (willingness to pay for reference → original video) rather than a partial tool.
- It avoids the three biggest risk/cost items until validated: (1) per-scene AI video (cost, latency, provider availability — `still_motion` already produces publishable motion via FFmpeg and keeps COGS ≈ $0.80–$2.60/video); (2) 4K (not native anyway); (3) team/enterprise features.
- Every deferred item has a defined seam: DB tables (`character_models`, `api_keys`), job kinds (`character.turnaround`), flags (`FEATURE_AI_VIDEO`, `upscale_4k`), and API endpoints already specified in [04](./04-data-model.md)/[05](./05-api.md), so v1.1 work is additive.

### 3.3 MVP validation plan (first 60 days after beta)

| Hypothesis | Metric | Target |
|---|---|---|
| Users reach first export quickly | Median time signup → first ready export | ≤ 15 minutes |
| The pipeline produces acceptable quality | Export completion rate; keyframes accepted without retake; storyboard approved with ≤ 1 regen | ≥ 98%; ≥ 75%; ≥ 60% |
| Output is publishable | Export download rate; self-reported "published" in follow-up survey | ≥ 60%; ≥ 30% of surveyed |
| Users return | Paid workspace week-4 retention; second video within 14 days | ≥ 40%; ≥ 50% |
| Pricing works | Free → paid conversion (trial/Starter); Starter → Creator upgrade within 2 months | ≥ 8% of activated; ≥ 20% |
| Unit economics hold | Blended COGS / credit revenue (rolling 30 days); provider failure waste | ≤ 0.40 (cap 0.45); ≤ 5% |
| Reliability | Render success rate; p95 API latency (reads); job retry success after transient failure | ≥ 98%; ≤ 300 ms; ≥ 90% |

Go/no-go for Phase 6 (v1.1 i2v, teams, Next.js): at least 3 of the first 4 quality/retention targets met for 4 consecutive weeks and blended margin ≥ 55%.

---

## 4. Team & workstreams

| Workstream | Owner | Phase focus |
|---|---|---|
| Web app (existing Studio → live API, Settings, billing pages) | Full-stack #1 | 0–4 |
| API/platform (NestJS modules, DB, auth, billing, jobs, SSE) | Backend + Full-stack #2 | 0–5 |
| Workers & media (BullMQ, FFmpeg pipeline, storage, export) | Backend + AI engineer | 0–4 |
| Engines & evals (prompts, adapters, originality/moderation, golden sets) | AI engineer | 1–5 |
| Design & QA (flows polish, test automation, UAT) | Designer + QA | 0–5 |
| Ops/security (infra, CI/CD, monitoring, pen test, legal docs) | Backend lead + fractional | 0, 5 |

---

## 5. Testing strategy & engine eval harness

### 5.1 Test pyramid and tooling

| Level | What is tested | Tooling | Gate |
|---|---|---|---|
| **Static** | Types, lint, formatting, schema drift; secret scan; dependency audit | TypeScript strict, ESLint, Prettier, `gitleaks`, `npm audit`, Trivy (images) | Every PR (blocking) |
| **Unit** | Engine pure logic (identity lock/fingerprint determinism, rubric scoring, timeline builder, caption chunking, originality overlap math, credit estimate/settle math, backoff formula, URL/platform parser, SSRF allowlist) | Vitest | Every PR; ≥ 80% lines in `packages/engines` core + billing |
| **Contract** | zod schemas ↔ OpenAPI ↔ frontend client types; `Project` aggregate JSON matches `src/types.ts`; job result shapes per kind; error envelope/codes | Vitest + `openapi-diff`, schema snapshot tests | Every PR |
| **Integration (API)** | Auth flows (refresh rotation, reuse detection, RBAC matrix), project CRUD + optimistic locking, credit reserve/settle, outbox dispatch, webhook idempotency (Stripe fixtures), export limits per plan | Testcontainers (Postgres 16, Redis 7, MinIO), Supertest, Stripe test clocks/fixtures | Every PR |
| **Worker/queue** | Job lifecycle, retries with fake timers, backoff, DLQ, cancel, checkpoint resume, stalled-job reaper, flow parent/child finalize, fallback chains with mock providers (fault injection: 429/5xx/timeout/schema-invalid/policy-block) | Vitest + BullMQ with Testcontainers Redis; provider mocks (MSW/nock) | Every PR |
| **FFmpeg golden tests** | Generated timelines with fixture assets (stills, clips, TTS audio, music): assert via `ffprobe` exact dimensions, fps, codecs, pixel format, duration (±0.2 s), `loudnorm` measured I−14 ±1 LUFS, captions rendered (frame-diff sample), faststart (`moov` before `mdat`), blur-pad and crop reframe geometry, 4K upscale flag; failure fixtures (missing input, corrupt file, OOM simulation → error mapping) | Node test harness invoking real FFmpeg in the worker image + `ffprobe` JSON assertions; golden frames compared with pixel tolerance | Every PR (media package), nightly full matrix |
| **Engine evals (AI quality)** | Golden sets per engine (§5.2) measuring schema validity, rubric quality via LLM-as-judge + human spot-check, originality violations, identity consistency (embedding similarity), latency, cost | `packages/engines/*/eval` runner, scheduled job + CLI; results stored to compare prompt/model versions | Nightly on staging (real providers, low caps); **blocking on any prompt/model change PR** |
| **E2E (UI)** | Happy path: signup → project → analyze (mocked providers in preview; real in staging smoke) → idea → character → script approve → production → edit render → export → download; failure paths: insufficient credits, provider 429 banner, cancel job, retry failed export, script approval gate, 4K upsell | Playwright against preview/staging; network fixtures for deterministic runs | Every PR (preview), post-deploy smoke (staging) |
| **Load & soak** | 50 concurrent DNA analyses; 20 concurrent draft renders; export burst 100 jobs; SSE with 200 subscribers; queue autoscale; DB connection pool; credit contention (parallel enqueues on same workspace) | k6 + worker pool in staging; Locust optional | Weekly in staging; before launch; after queue/worker changes |
| **Security** | AuthZ matrix (role × endpoint), IDOR probes, SSRF corpus (private IPs, redirects, DNS rebinding), upload fuzz (polyglot, oversize, decompression bomb), prompt-injection corpus in reference metadata, dependency/CVE scans, ZAP baseline, CSP/header checks | Automated suites in CI + OWASP ZAP; external pen test before public beta | CI + pre-launch |
| **Accessibility & UX** | Axe checks on key pages, keyboard flows, color contrast, empty/loading/error states, responsive 375–1440 px | `@axe-core/playwright` + manual checklist | Pre-release |
| **UAT** | Product owner + 5 friendly creators execute scripted journeys per phase against staging with real providers | Manual script with acceptance criteria per FR ([01 §6](./01-prd.md)) and NFR ([01 §7](./01-prd.md)) | Phase exit |

### 5.2 Engine eval harness (details)

**Structure:** each engine has `eval/golden/*.json` inputs + expected rubric checks and `eval/run.ts` producing a JSON report `{engine, promptVersion, model, metrics, costUsd, p50LatencyMs, cases[]}` stored in `eval_runs` (object storage + DB summary) so trends are comparable across versions.

| Engine | Golden set | Pass criteria (release gate) | Judge / automation |
|---|---|---|---|
| 01 Content DNA | 30 URLs (YouTube 12, TikTok 8, IG 5, FB 5) × 4 themes, incl. 5 degraded-metadata cases | Schema validity 100%; confidence correctly `low` on degraded cases; rubric score vs human panel variance ≤ 15 pts on 20-case subset; forbidden verbatim quotes = 0; p95 latency ≤ 45 s; cost ≤ $0.12 | Rule checks + LLM judge (rubric anchored) + quarterly human calibration |
| 02 Trend Discovery | 20 DNA samples × 5 runs (100 ideas) | Schema 100%; duplicate rate ≤ 5%; originality pass ≥ 98%; judge "would make" ≥ 3.5/5; `whyNow` correctly separates observed vs inferred signals 100% | LLM judge + automated similarity |
| 03 Character Consistency | 10 characters (5 single-image, 5 multi-angle) × 6 scenes × 2 modes | Identity pass ≥ 85% hybrid (multi-angle + prompt scaffold + QA retake), ≥ 70% single-image; i2v ≥ 70%; retake rate ≤ 20%; deterministic fingerprint/token matches snapshot | Face-embedding similarity threshold + human review sheet per run |
| 04 AI Director | 25 idea × character combos × 2 runs | Schema 100%; durations within 2.5–20 s and total ≤ 90 s; hook judge ≥ 4/5 in ≥ 70%; approval-with-≤1-regen proxy (internal score) ≥ 60%; originality pass 100%; banned-content 0 | LLM judge with hook/retention rubric + rule checks |
| 05 AI Video Generation (keyframes + clips) | 50-scene benchmark keyframes; 10-clip clip benchmark | Keyframe acceptance ≥ 85%; clip success ≥ 95% incl. fallback; every result stored with provenance; p95 keyframe ≤ 60 s | Human acceptance grid + automated checks (resolution, not blank, face present) |
| 06 Automated Video Editing | 20 scripts × settings matrix (caption styles × grades × motions × transitions × music on/off) | Render success ≥ 98%; ffprobe assertions 100%; A/V sync ≤ 100 ms; caption timing ≤ 150 ms; loudness −14 ±1 LUFS; no missing glyphs (font coverage check) | FFmpeg golden harness + automated audio analysis |
| 07 Platform Optimization | 6 presets × 3 aspects × 3 resolutions (54 combos) + unsafe-text fixtures | Exact dimensions/codec/audio 100%; safe-area checks pass; 4K from 1080p sets `upscaled=true` and processingNote; duration/size warnings correct | Contract tests + ffprobe + frame sampling |

**Process for prompt/model changes:** (1) PR edits prompt `vN → vN+1`; (2) CI runs the affected engine eval on a fixed sample (30% of golden set, real providers, cost cap); (3) PR blocked unless pass criteria hold and cost delta ≤ +30% (or justified in PR); (4) merge → nightly full eval on staging → report reviewed weekly; (5) canary: new prompt version enabled for 10% of staging jobs and internal workspace in prod via flag before global rollout; (6) rollback = flip prompt version in registry (no deploy). Prompt versions are stored on every `engine_runs` row so quality/cost regressions can be traced to a version.

**Human-in-the-loop calibration:** weekly 30-minute spot-check (10 keyframes, 5 scripts, 5 clips) scored by product/design; disagreements with the LLM judge adjust the rubric. Identity and aesthetics cannot be fully automated — the human grid remains the ground truth.

**Test data hygiene:** golden sets use public URLs/metadata or synthetic fixtures; generated character test images use consented internal likenesses or synthetic personas; no customer content is ever added to golden sets without written consent. Eval staging workspace is isolated from production data.

---

## 6. CI/CD, deployment & operations

### 6.1 Pipeline

```mermaid
flowchart LR
    A[PR opened] --> B[Lint · typecheck · unit · contract]
    B --> C[Build api/worker/web images + Trivy scan]
    C --> D[Integration + worker + FFmpeg golden + Playwright on Preview env]
    D --> E{Eval needed?<br/>prompt/model/engine change}
    E -->|yes| F[Affected engine eval on sample · real providers low cap]
    E -->|no| G[Merge to main]
    F --> G
    G --> H[Build & push images tagged sha · SBOM]
    H --> I[Deploy staging · prisma migrate deploy · smoke tests]
    I --> J[Nightly full evals · load tests weekly]
    I --> K{Manual release approval}
    K -->|yes| L[Deploy prod: api rolling → worker draining → web]
    L --> M[Post-deploy smoke · error-rate watch 30 min]
```

- **Preview environments:** every PR gets an ephemeral web+api instance with mock adapters (zero provider spend) and an isolated DB branch (Neon) where needed.
- **Staging:** auto-deployed from `main`; real providers with low spend caps; seeded plan catalogue, music catalogue, export presets; Stripe test mode.
- **Production:** manual promotion of a tagged staging build (same images). Web on Vercel (atomic), API on Fly/Railway (rolling, health-gated), workers on Fly/Railway machines (see below).
- **Current Vercel frontend:** this Vite app builds to `dist` and defaults to mock API mode. Connecting the GitHub repository to Vercel enables automatic preview/production deployments on pushes; the Vercel site is a frontend demo only. AI/API calls and FFmpeg rendering remain on Hetzner and are not connected to the Vercel frontend.
- **Current Hetzner deployment:** `.github/workflows/deploy-hetzner.yml` builds the frontend with `VITE_API_MODE=live` and deploys `dist/`, `server/`, `public/`, and the package manifests on pushes to `main`. It deliberately leaves the server's `.env` and `data/` untouched, then restarts the configured systemd service. Before enabling it, configure the `HETZNER_HOST`, `HETZNER_USER`, `HETZNER_PORT`, `HETZNER_PATH`, and `HETZNER_SERVICE` repository variables; add the unencrypted, dedicated `HETZNER_SSH_KEY` and verified `HETZNER_KNOWN_HOSTS` entry as repository secrets. The deploy user needs write access to the app path and passwordless permission to restart only the app's systemd service.
- **Migrations (expand-contract):** additive first (new nullable columns/tables), backfill job, switch reads/writes, remove old columns in a later release. `prisma migrate deploy` runs as a pre-deploy step with a lock; never destructive in the same release as code that still reads old shape. Rollback = previous image tag; DB rollback only via forward-fix migrations (PITR for disasters).
- **Worker deployment (zero-downtime draining):** workers run with graceful shutdown: stop accepting new jobs, finish or checkpoint active jobs (long FFmpeg/encode jobs extend lock; on `SIGTERM` they have a 90 s grace: small jobs finish, long jobs abort → requeue from checkpoint by the next worker). Deploy one machine at a time; `job.reaper` reconciles any interrupted rows.
- **Feature flags:** `FEATURE_AI_VIDEO`, `upscale_4k`, `premium_voices`, `new_prompt_version:<engine>`, per-workspace overrides via `feature_flags` table ([05 §8](./05-api.md)); flag evaluation cached in Redis with 10 s TTL so toggles are effectively instant.
- **Secrets & config:** per-environment secret manager; config validated with zod at boot (fail fast on missing/invalid); `GET /health/ready` reports dependency and circuit status.

### 6.2 Environments, SLOs & monitoring

| Environment | Data | Providers | Purpose |
|---|---|---|---|
| `local` | Docker Compose Postgres/Redis/MinIO/Mailpit | Mock or dev keys | Development |
| `preview` | Ephemeral DB branch, seeded | Mock adapters | PR review, E2E fixtures |
| `staging` | Synthetic/demo workspaces | Real providers, low caps, Stripe test | Evals, load, UAT, smoke |
| `production` | Real | Real, circuit breakers + caps, Stripe live | Customers |

| SLI | SLO (public beta) | Alert |
|---|---|---|
| API availability | 99.5% monthly | 5xx rate > 1% over 5 min → page |
| API read latency | p95 ≤ 300 ms | p95 > 500 ms over 10 min → ticket |
| Job success rate (excluding user-input errors) | ≥ 98% daily | < 95% over 30 min → page |
| Draft render duration | p95 ≤ 4 min (60 s 1080p) | p95 > 8 min → ticket |
| Queue wait (render/export) | p95 ≤ 60 s at concurrency limit | > 3 min over 10 min → scale out / ticket |
| Provider failure rate | < 5% per candidate / 15 min | > 10% → circuit opens (auto) + alert |
| Credit ledger integrity | 0 mismatches (daily sum of ledger = balance; reserve−settle pairs complete) | Any mismatch → page immediately |
| Storage purge lag | `asset.gc` processes due assets within 24 h | Lag > 24 h → ticket |

Observability stack: OpenTelemetry traces spanning HTTP → outbox → queue → worker → provider HTTP call (attributes `requestId`, `workspaceId`, `projectId`, `jobId`, `engineId`, `provider`, `model`); Sentry for exceptions with PII scrubbing; structured JSON logs shipped to Grafana/Loki or Axiom; dashboards for the SLIs above plus cost dashboards ([10 §7](./10-costs-optimization.md)). Alerts route to PagerDuty/Slack; on-call rotation starts at public beta.

### 6.3 Runbooks (must exist before public beta)

| Incident | Runbook summary |
|---|---|
| Provider outage / circuit open | Confirm circuit state in `/admin/providers`; verify fallback candidate health; if video provider down → enable "force still-motion" flag; post status update; do not disable circuit manually except to force half-open probe |
| Queue backlog / worker saturation | Check queue depth metrics; scale worker machines (`fly scale count` / ECS desired count); verify no zombie jobs; if Redis memory pressure → check `removeOnComplete` and event streams |
| Render failure spike | Inspect recent `job_attempts.error_message` / worker logs; common causes: font missing, OOM (reduce preset/threads), storage 403 (rotate key), corrupt asset (regenerate keyframe); rollback worker image if regression coincides with deploy |
| Credit ledger mismatch | Freeze affected workspace jobs (flag), recompute balance from ledger deltas, reconcile against Stripe, correct via audited `adjustment` entry only after dual approval |
| Stripe webhook failure | Replay from Stripe dashboard → `webhook_events` idempotency handles duplicates; run reconciler job |
| Data deletion request / leak | Follow incident-response plan in [08 §4](./08-security-billing-compliance.md); revoke keys/sessions; rotate storage creds; notify per GDPR timelines |
| Rollback | `fly releases` / image tag rollback for API & workers; Vercel instant rollback for web; forward-fix DB migrations; verify queues drain without duplicate side effects (idempotent keys) |

---

## 7. Risk register (full)

| ID | Risk | Likelihood | Impact | Mitigation | Owner |
|---|---|---|---|---|---|
| R1 | Reference metadata unavailable (platform blocks TikTok/IG) → weak DNA | High | Medium | Confidence levels + degraded analysis; manual niche/topic input; YouTube first-class; never download media | AI + Product |
| R2 | AI video cost/latency/availability worse than planned | High | High | `still_motion` default; i2v opt-in capped per plan; fallback chain to still-motion; credit price reviewed monthly; flag off | AI + Finance |
| R3 | Character inconsistency across scenes → user churn | High | High | Multi-angle refs + turnaround (P1), identity lock, prompt scaffold, QA retake, `still_motion` control; eval gate ≥ 85%; set expectations in UI | AI |
| R4 | Prompt injection / unsafe content via URLs or uploads | Medium | High | Untrusted-data wrapping, SSRF allowlist, moderation, public-figure/voice blocks, human approval gate, security tests | Backend + AI |
| R5 | Copyright / likeness complaints | Medium | High | Originality screen; metadata-only research; owned music/fonts; consent checkbox; DMCA workflow; audit trail | Product + Legal |
| R6 | Provider price/terms/model changes | High | Medium | Config-driven registry + fallbacks; monthly price review; no single-provider lock-in; zero-retention review | AI + Finance |
| R7 | Render pipeline bugs (sync, captions, loudness, OOM) | Medium | High | Golden `ffprobe` tests, verification before `ready`, checkpoints, bounded retries, `veryfast` draft, resource limits, runbooks | Media/Backend |
| R8 | FFmpeg/image/pdf vulnerabilities via crafted inputs | Low–Medium | High | Server-generated inputs only (no user media beyond decoded images), argv spawn, container isolation, patched base image, upload validation | Security/Backend |
| R9 | Credit/billing inconsistency (double charge, unpaid jobs) | Medium | High | Append-only ledger + unique idempotency keys + reserve/settle in tx + daily integrity job + webhook idempotency | Backend |
| R10 | Abuse of free tier (multi-account) | Medium | Medium | Verified email/device fingerprint, 100 credits, watermark, 720p; anomaly alerts | Growth + Backend |
| R11 | Scope creep delays MVP | High | High | MVP cut locked (§3); deferred items behind seams; weekly milestone review | PM |
| R12 | Team size/skills insufficient for AI + media + SaaS | Medium | Medium | Vertical slices; evals + runbooks reduce key-person risk; contractor for pen test; documentation (this set) as onboarding source | PM |
| R13 | Platform policy/API changes break research fetchers | Medium | Medium | Fetchers behind interfaces per platform; graceful `REFERENCE_*` codes; compliance fields; monthly spec review | Backend + Legal |
| R14 | Poor beta conversion / willingness to pay | Medium | High | Price validation in beta; top-up flexibility; Starter entry; measure download/publish/return metrics weekly; pivot quality tiers/pricing | Founder/Product |
| R15 | Loss of generated media (provider or storage incident) | Low | Medium | Immediate copy to own storage; R2 durability; backups/PITR for DB; exports re-creatable from timeline; R2 replication (P2) | Backend |

---

## 8. Open decisions & assumptions to confirm

| # | Question | Default assumption in these docs | Needed by |
|---|---|---|---|
| Q1 | Primary launch market/language (English-only vs multilingual UI/VO) | English-first; voice/TTS multilingual in v1.1 | Phase 0 |
| Q2 | Brand/trademark availability for "Origyn Studio" | Working name only; clearance check before launch | Phase 0 |
| Q3 | Pricing validation ($19/$49/$149, credits per operation) | As [10 §5](./10-costs-optimization.md); validated in closed beta | Phase 4 |
| Q4 | Provider contracts & committed-use discounts | Pay-as-you-go list prices; negotiate after beta volumes known | Phase 1 |
| Q5 | Music strategy (commission owned catalogue vs OEM license) | Owned 6–10 track MVP catalogue; expand later | Phase 2 |
| Q6 | 4K: keep as upscale-only Studio flag, or pursue native 4K via partner upscaler | Upscale-only with honest labeling; no native 4K in v1 | Phase 4 |
| Q7 | Next.js migration timing | After public beta (marketing site can be separate static site earlier) | Phase 6 |
| Q8 | Automated publishing to platforms | Out of scope; evaluate after platform app approvals | Phase 6+ |
| Q9 | Data residency / EU region | Single region (US) at launch; EU pinning if enterprise demand | Phase 4 |
| Q10 | Voice cloning at launch | No — preset/consented catalogue voices only; cloning UI P1 with consent flow | Phase 3 |

---

## 9. Definition of Done & launch checklist

**Per phase:** all acceptance criteria in the phase exit milestone met in staging; tests green (unit/contract/integration/golden/E2E); eval thresholds met; docs updated (API in OpenAPI, runbook entries, env vars, ADRs); feature flags configured; rollback verified.

**Public beta launch (M5):**
- [ ] MVP scope (§3.1) complete and UAT-signed on staging with real providers.
- [ ] Evals for all 7 engines meet pass criteria on the current prompt/model versions; results archived.
- [ ] Load test evidence: 50 concurrent analyses, 20 concurrent draft renders, 100-export burst within SLOs.
- [ ] Security: pen test findings resolved or accepted; headers/CSP/rate limits verified; secret scan clean; backup restore drill passed.
- [ ] Billing: Stripe live products/prices match `plans`; subscription, top-up, cancel, past-due, refund paths verified in production with test card then real low-value transaction; ledger integrity job green.
- [ ] Compliance: ToS, Privacy, DPA, AUP, AI policy, sub-processor list published; DMCA agent and takedown workflow live; provider terms signed off; zero-retention configs confirmed.
- [ ] Disclaimers live: virality heuristic label, reference confidence banner, upscaled-4K badge, AI-generated disclosure in export metadata.
- [ ] Monitoring: SLI dashboards, cost dashboards, paging alerts, on-call rotation, runbooks accessible.
- [ ] Support: help center articles (getting started, character photo tips, export guides for 4 platforms, credits & billing, troubleshooting failed jobs), support inbox with SLA.
- [ ] Go/no-go review with product, engineering, and finance sign-off on unit economics model vs beta actuals.

---

*End of documentation set. Index and suggested reading order: [docs/README.md](./README.md).*
