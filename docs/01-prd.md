# 01 — Product Requirements Document (PRD)

| Field | Value |
|---|---|
| Product | **Origyn Studio** — AI Multi-Platform Content Automation SaaS |
| Document version | 1.0 (architecture & planning baseline) |
| Status | Approved for planning; **no production code started** |
| Audience | Founders, Product, Design, Engineering, QA, Finance/Ops |
| Related docs | [02 Workflows](./02-workflows.md) · [03 Architecture](./03-architecture.md) · [04 Data Model](./04-data-model.md) · [05 API](./05-api.md) · [06 AI Engines](./06-ai-engines.md) · [07 Jobs & Rendering](./07-jobs-rendering-exports.md) · [08 Security, Billing & Compliance](./08-security-billing-compliance.md) · [09 Tech Comparisons](./09-tech-comparisons.md) · [10 Costs](./10-costs-optimization.md) · [11 Roadmap, Testing & Deployment](./11-roadmap-testing-deployment.md) |

---

## 1. Executive summary

Origyn Studio is a professional SaaS platform that turns a public social-media reference (YouTube, TikTok, Instagram or Facebook channel/video URL) into **original, ready-to-publish short-form videos** for YouTube, TikTok, Instagram and Facebook.

The product is organized into **four phases**, **seven independent AI engines**, and **eight studio steps**:

| Product phase | Studio steps | Core AI engine(s) |
|---|---|---|
| Phase 1 — AI Research Engine | 01 Reference URL → 02 Content DNA → 03 Trend Discovery | 01 Content DNA Engine · 02 Trend Discovery Engine |
| Phase 2 — AI Content Studio | 04 AI Character → 05 Script & Storyboard → 06 Scene Generation (start) | 03 Character Consistency Engine · 04 AI Director Engine · 05 AI Video Generation Engine |
| Phase 3 — AI Video Production | 06 Scene Generation → 07 Auto Video Edit | 05 AI Video Generation Engine · 06 Automated Video Editing Engine |
| Phase 4 — Export & Distribution | 08 Multi-Platform Export | 07 Platform Optimization Engine |

**Key differentiator:** Origyn does not download, re-upload or clone another creator's video. It analyzes *patterns* (structure, hooks, pacing, audience, editing language) using authorized APIs and permitted public data, then generates **original scripts, characters, scenes and cuts** with the user's own AI character. Every stage is reviewable and editable before expensive generation runs.

**Current baseline in this repository:** a verified React + Vite frontend mockup (`src/`) with a complete 8-step studio UI, an in-browser mock model layer (`src/mock/`) implementing all seven engines as independent modules (`src/mock/engines/`), and an Express prototype backend (`server/`) exposing the same `/api/*` contract. The production system specified in these docs replaces the mock layer and prototype server behind the existing `src/api.ts` boundary.

---

## 2. Problem & opportunity

| Problem | Impact on creator / agency |
|---|---|
| Research is manual and slow | Hours spent reverse-engineering why competitors' shorts work |
| Production is fragmented | Script, character art, voice, editing and resizing live in 5+ tools |
| AI output is inconsistent | Character drift across scenes, generic scripts, off-brand visuals |
| Multi-platform delivery is repetitive | Re-cropping and re-exporting for 4 platforms per video |
| Costs are opaque | No visibility into AI spend per generated video |
| Compliance risk | Teams accidentally copy scripts, music, voices or branding |

**Opportunity:** one workflow from URL → original multi-platform video, with per-video cost transparency, review gates, and character consistency. Target buyers: solo faceless-channel creators, micro-agencies producing for clients, and small brand/growth teams.

---

## 3. Goals & success metrics

### 3.1 Business goals
- **G1** Ship a usable end-to-end pipeline (URL → exported MP4) within one MVP cycle (see [11 Roadmap](./11-roadmap-testing-deployment.md)).
- **G2** Keep blended AI COGS per finished 60s video within **$1.50–$6.00** depending on quality tier (see [10 Costs](./10-costs-optimization.md)).
- **G3** Maintain a clear path from single-provider MVP to multi-provider routing without UI changes (engine adapter boundary).

### 3.2 Product metrics

| Metric | Definition | MVP target | 6-month target |
|---|---|---|---|
| Activation rate | New workspace completes first exported video within 24h | ≥ 35% | ≥ 50% |
| Time-to-first-video (TTFV) | Signup → first ready export (median) | ≤ 25 min | ≤ 12 min |
| Render success rate | Jobs reaching `done` without manual retry | ≥ 95% | ≥ 98.5% |
| Credit margin | (Revenue − AI/compute COGS) / Revenue | ≥ 65% | ≥ 75% |
| Cost per video | Mean AI + compute COGS per ready export | tracked, ≤ $6 | ≤ $3.50 |
| Script approval rate | Generated scripts approved with ≤ 1 regeneration | ≥ 60% | ≥ 75% |
| Scene retake rate | Clips regenerated before final render | ≤ 30% | ≤ 20% |
| p95 draft render time | 60s 1080p draft on 6 scenes | ≤ 4 min | ≤ 2.5 min |
| Churn (logo, monthly) | Paid subscribers lost / total paid | n/a | ≤ 6% |

### 3.3 Guardrail metrics
- Copyright/compliance reports: 0 unresolved per quarter.
- Unauthorized-data fetch attempts (video downloads, scraped media): 0 by design; blocked at ingestion.
- Provider spend overrun alerts triggered before plan COGS cap breach.

---

## 4. Personas

| Persona | Profile | Primary jobs | Key needs |
|---|---|---|---|
| **Solo creator "Maya"** | Faceless or AI-host short-form channels, 3–10 videos/week | Find what works in her niche, produce fast without showing her face | Simple flow, predictable credits, good-looking vertical videos |
| **Agency editor "Daniel"** | Runs 5–15 client channels | Reuse a client's branded AI character consistently, batch exports | Character library, editable storyboard/scenes, per-client workspaces, cost tracking |
| **Growth marketer "Priya"** | Small brand team | Turn blog/news topics into shorts across platforms | Custom topic ideas, brand-safe originality, approval workflow, analytics-ready exports |
| **Workspace admin / Ops "Sam"** | Manages seats, billing, API keys, compliance | Control spend, roles, audit trail | RBAC, usage dashboard, audit logs, data retention controls |

---

## 5. Scope

### 5.1 In scope (production system)

1. **Account & workspace**: email/OAuth auth, workspaces, seat roles (`owner`, `admin`, `editor`, `viewer`), subscription & credit ledger.
2. **Phase 1 — AI Research Engine**
   - Reference intake with platform detection, validation, compliance flags.
   - Content DNA report: niche, audience, hooks, structure, editing language, palette, metrics, viral factors, opportunities.
   - Trend discovery: niche trends, trend-informed original content ideas, custom topic ideation.
3. **Phase 2 — AI Content Studio**
   - Custom AI character: presets and uploads, **multi-angle reference pack**, identity lock (seed + token + rules), optional voice binding.
   - Script & storyboard: directed scenes with VO, on-screen text, camera, motion, transition, SFX; full manual editing; approval gate.
   - Scene generation: per-scene keyframes and per-scene video clips, editable/regenerable individually.
4. **Phase 3 — AI Video Production**
   - Automated editing: timeline assembly, voiceover (TTS), music bed, SFX, transitions, motion, colour grade, captions/subtitles, titles.
   - Draft render (fast preview) and final render, both asynchronous with progress and recovery.
5. **Phase 4 — Export & Distribution**
   - Platform presets (YouTube, TikTok, Instagram Reels/Feed, Facebook) with aspect ratio and resolution variants (720p / 1080p / 4K), download management.
6. **Platform services**
   - Async job orchestration (queues, retries, checkpoints, DLQ, recovery).
   - Engine run ledger & per-video cost/usage reporting.
   - Notification center (in-app + email), asset storage & retention.
   - Admin/ops console, observability, audit log.

### 5.2 Explicit non-goals (initial releases)
- Publishing directly to social platforms via their APIs (roadmap Phase 4+; exports are downloadable files first).
- Downloading or re-hosting third-party videos, music, voices, or cloning a creator's likeness.
- Native mobile app (Flutter is optional/later; responsive web first).
- Real-time collaborative editing (multiplayer cursors) — single-editor with workspace sharing initially.
- Building proprietary foundation models; we orchestrate third-party providers behind our own engine adapters.

### 5.3 Assumptions & constraints
- Users provide lawful public URLs; platform access is via official APIs, oEmbed/metadata endpoints, and permitted public page metadata only.
- AI providers are paid commercial APIs with terms permitting commercial use of outputs; provider choice is configurable per deployment (see [09 Tech Comparisons](./09-tech-comparisons.md)).
- 4K exports from 1080p source are clearly labelled "enhanced/upscaled" unless native 4K generation was used.
- One generated clip is short (typically 4–10s); longer scenes are assembled from multiple clips or animated stills (Ken Burns).

---

## 6. Functional requirements

Priority legend: **P0** = MVP blocker, **P1** = production-grade (should ship with public launch), **P2** = later enhancement. Each requirement is testable.

### 6.1 Accounts, workspaces, billing

| ID | Pri | Requirement | Acceptance criteria |
|---|---|---|---|
| FR-ACC-01 | P0 | Email magic-link + Google OAuth sign-in | User can register/login via either; session refresh works; logout invalidates refresh token |
| FR-ACC-02 | P0 | Workspace auto-created per new user; invite members with roles | Invitee sees shared projects per role; `viewer` cannot mutate |
| FR-ACC-03 | P1 | Password + email verification, password reset | Reset link single-use, 30 min expiry |
| FR-ACC-04 | P1 | Stripe subscription checkout, portal, webhooks | Plan change reflected within 1 min; failed payment → grace state + banner |
| FR-ACC-05 | P0 | Credit ledger: every billable engine call debits credits atomically | Insufficient credits blocks job enqueue with actionable error; ledger is append-only and reconciles to usage |
| FR-ACC-06 | P2 | Team seats management with prorated billing | Seat add/remove updates invoice preview |
| FR-ACC-07 | P2 | SSO (SAML/OIDC) for Studio plan | Okta/Google Workspace login works |

### 6.2 Phase 1 — AI Research Engine

| ID | Pri | Requirement | Acceptance criteria |
|---|---|---|---|
| FR-RES-01 | P0 | Submit public channel/video URL (YT, TikTok, IG, FB); detect platform; validate reachability | Unsupported/invalid URLs rejected with clear message; blocked URLs return compliance reason |
| FR-RES-02 | P0 | Fetch permitted metadata only (oEmbed, public page metadata, official APIs where authorized) | No video/audio download; fetch log records source type; failure degrades gracefully to metadata-less analysis with warning |
| FR-RES-03 | P0 | Content DNA Engine produces structured report (niche, sub-niche, audience, score, metrics, tone, palette, pillars, hooks, structure, editing, viral factors, opportunities) | Report passes JSON schema; score 0–100; every field populated or explicitly null with reason |
| FR-RES-04 | P0 | Analysis runs asynchronously with progress + retries | Job exposes progress 0–100 and phases; transient provider errors retry with backoff; final failure surfaces error code |
| FR-RES-05 | P0 | Trend Discovery Engine generates ≥ 4 original content ideas per DNA, each with hook/tension/insight/proof/shift/CTA, on-screen beats, suggested backgrounds, duration estimate, potential score, rationale | Ideas validate against schema; each idea is original (no verbatim lifting — see FR-RES-08) |
| FR-RES-06 | P0 | User can enter a custom topic; engine produces a custom idea card | Custom topic ≥ 4 chars; idea persists and is selectable |
| FR-RES-07 | P1 | Trend signals are cached with TTL and attributed (source + retrieval time) | Trend snapshot expires ≤ 24h; UI shows "as of" timestamp |
| FR-RES-08 | P0 | Originality guard: prompts prohibit reproducing reference script, lyrics, branding; generated text screened against reference excerpts | No n-gram overlap above threshold (see [06 §9](./06-ai-engines.md)); violations auto-regenerate once then flag for review |
| FR-RES-09 | P1 | Re-analyze reference without losing chosen character; invalidates dependent artifacts with explicit warning | Downstream `script/video/edit/export` cleared with confirmation dialog |

### 6.3 Phase 2 — AI Content Studio

| ID | Pri | Requirement | Acceptance criteria |
|---|---|---|---|
| FR-CHR-01 | P0 | Choose a studio character preset or upload own portrait (PNG/JPG/WebP ≤ 14 MB) | Image validated, EXIF stripped, resized server-side (max 2048px longest edge), stored in object storage |
| FR-CHR-02 | P0 | Multi-angle reference pack: user may upload/label front, 3/4, side, back, full-body, expression images (recommended ≥ 3 angles) | Character shows completeness indicator ("1 of 3 recommended angles"); engine uses all provided refs |
| FR-CHR-03 | P1 | AI-assisted turnaround generation: generate missing angles from a primary portrait for user approval | Generated angles are watermarked "AI generated" until accepted; user confirms likeness |
| FR-CHR-04 | P0 | Character Consistency Engine creates identity lock: deterministic seed, fingerprint/token, attributes (role, framing, expression, wardrobe, palette), consistency rules | Same character yields stable token; lock persisted and referenced by scene/video generation |
| FR-CHR-05 | P0 | Character profile fields: name, role, description, style, wardrobe, expression, pose, framing, voice, accent colour, traits (≤ 6) | Validation + defaults per product spec; changing saved character invalidates downstream artifacts with warning |
| FR-CHR-06 | P1 | Character library across projects within a workspace | Reuse character in a new project without re-upload; edits versioned |
| FR-CHR-07 | P2 | Optional fine-tuned character model (LoRA) for high-volume channels | Training job async; model only usable after visual QA approval |
| FR-CHR-08 | P0 | Voice binding with consent confirmation for cloned voices | Cloned voice requires explicit consent attestation; no public-figure voice cloning (blocklist + moderation) |
| FR-SCR-01 | P0 | AI Director Engine generates script + storyboard from DNA + selected idea + character + optional instruction | 4–10 scenes (default 6), each with VO, on-screen text, visual direction, action, camera, bgKey, duration, transition, expression, pose, SFX, motion |
| FR-SCR-02 | P0 | Full storyboard editing before approval: edit any scene field, add/remove/reorder scenes, regenerate single scene or whole script | PATCH saves new script version; durations recomputed; validation prevents empty VO > 0 duration |
| FR-SCR-03 | P0 | Explicit review gate: "Approve storyboard" required before expensive scene generation | UI blocks generation until approved; approval recorded with user id + timestamp |
| FR-SCR-04 | P1 | Regenerate with instruction ("punchier hook", "make scene 3 slower"); previous version restorable | Versions listed; restore creates new version |
| FR-SCR-05 | P0 | Scene Generation: per-scene keyframe (image) and per-scene clip (video) generated asynchronously, each individually regenerable | Each scene shows status `idle/keyframe_ready/clip_ready/failed`; retake preserves others; cost shown per attempt |
| FR-SCR-06 | P1 | Hybrid scene modes: `still_motion` (keyframe + pan/zoom — cheap & fast), `image_to_video` (animated clip), `stock` (licensed library) | Mode selectable globally and per scene; fallback to `still_motion` if video provider fails after retries |

### 6.4 Phase 3 — AI Video Production

| ID | Pri | Requirement | Acceptance criteria |
|---|---|---|---|
| FR-EDT-01 | P0 | Automated Video Editing Engine assembles timeline from approved scenes + edit settings | Deterministic timeline JSON (see [07 §4](./07-jobs-rendering-exports.md)) |
| FR-EDT-02 | P0 | Settings: voice (per project), music track + volume, captions on/off + style, pacing (`relaxed/balanced/punchy`), colour grade (`warm/teal/noir/vivid`), motion (`dynamic/subtle`) | Preview reflects settings; changing settings re-renders draft only (clips reused) |
| FR-EDT-03 | P0 | Voiceover synthesis per scene in character voice; optional word-level timestamps for captions | Audio aligns to scene duration; captions timing error ≤ 150 ms |
| FR-EDT-04 | P0 | Subtitles: burned-in captions with brand-safe styles; SRT/VTT sidecar generated | Burned captions legible at 360p preview; SRT matches VO text |
| FR-EDT-05 | P0 | Transitions, motion, SFX and titles applied from storyboard cues | Timeline reflects transition/motion/sfx per scene |
| FR-EDT-06 | P0 | Asynchronous draft render with phase progress, cancel, retry; draft preview player | Progress phases visible; cancel frees worker within 5s; draft ready ≤ 4 min p95 |
| FR-EDT-07 | P1 | Music library: licensed royalty-free tracks + licensed generation with provenance recorded | Export metadata stores track id/licence; no copyrighted tracks |
| FR-EDT-08 | P1 | Manual overrides per scene: trim in/out, duration override, reorder before final render | Timeline re-renders draft with overrides |
| FR-EDT-09 | P2 | AI-selected b-roll inserts from licensed stock library | Attribution/licence metadata preserved |

### 6.5 Phase 4 — Export & Distribution

| ID | Pri | Requirement | Acceptance criteria |
|---|---|---|---|
| FR-EXP-01 | P0 | Platform presets: YouTube (16:9 1080p, Shorts 9:16), TikTok (9:16 1080p), Instagram Reels (9:16) & Feed (1:1/4:5), Facebook (9:16/1:1/16:9) | Each preset maps to width/height/bitrate/format/fps profile |
| FR-EXP-02 | P0 | Platform Optimization Engine reframes/rescales safely: 9:16, 16:9, 1:1 at 720p/1080p/4K | Output dimensions exact; letterbox/crop policy per preset; 4K labelled "upscaled" if source < 2160p |
| FR-EXP-03 | P0 | Async export jobs with progress, retry, error surfacing; export history per project | Record contains fileName, bytes, duration, dims, status, timeline of attempts |
| FR-EXP-04 | P0 | Download management: signed time-limited URLs; download-all zip for a project | URL expires ≤ 15 min; zip streams without exceeding memory limits |
| FR-EXP-05 | P1 | Export presets validation against platform spec (duration/fps/aspect/size advisories) | Warn when e.g. TikTok > 10 min or file > platform guidance |
| FR-EXP-06 | P1 | Platform caption/title/description suggestions generated per export | Editable; stored with export metadata |
| FR-EXP-07 | P2 | Direct publish via official platform APIs (OAuth per workspace) | Only where platform ToS permits; publish recorded in export audit |
| FR-EXP-08 | P2 | Scheduled exports/publishing queue | Scheduled job runs within ±1 min; cancel supported |

### 6.6 Platform services (cross-cutting)

| ID | Pri | Requirement | Acceptance criteria |
|---|---|---|---|
| FR-JOB-01 | P0 | Every long-running operation is a tracked async job with progress, phases, attempts, logs | `GET /jobs/:id` + SSE stream; job history retained ≥ 30 days |
| FR-JOB-02 | P0 | Retries with exponential backoff + jitter; per-error classification (`retryable`, `fatal`, `user_error`, `provider_outage`) | Non-retryable errors fail immediately; retryable retried up to max; attempt log persisted |
| FR-JOB-03 | P0 | Checkpointing & resume: completed scene clips/keyframes are persisted and reused on retry | Retrying a production job after 4/6 scenes done only regenerates 2 |
| FR-JOB-04 | P0 | Crash recovery: stalled jobs re-queued; worker restart resumes in-flight work; idempotency keys prevent double-charge/duplicate outputs | Kill worker mid-render → job resumes or fails cleanly with partial assets intact |
| FR-JOB-05 | P1 | Dead-letter queue + admin retry/discard UI | Failed jobs visible with error code + stack trace reference |
| FR-JOB-06 | P1 | Per-job cost rollup and per-workspace usage dashboard (credits, spend, videos, provider mix) | Dashboard totals reconcile with `credit_ledger` |
| FR-JOB-07 | P0 | Concurrency limits per workspace/plan; fair queueing; priority for interactive draft vs batch export | Free plan limited to 1 concurrent job; paid plans per plan matrix |
| FR-JOB-08 | P1 | Notifications: in-app bell + optional email on job completion/failure | Email respects user preferences; unsubscribe link present |
| FR-JOB-09 | P1 | Asset lifecycle: originals, keyframes, clips, drafts, exports stored with retention & GC rules | Deleting project soft-deletes then purges per retention; exports retain per plan |

---

## 7. Non-functional requirements

### 7.1 Performance & capacity

| Area | Requirement |
|---|---|
| API latency | Read endpoints p95 ≤ 300 ms, p99 ≤ 800 ms (excluding asset bytes); write/enqueue p95 ≤ 600 ms |
| Job pickup | Enqueue → worker start p95 ≤ 5 s |
| Job SLAs (p95, 6-scene 60s video) | DNA + ideas ≤ 45 s; script ≤ 45 s; keyframe set ≤ 90 s; hybrid production (stills) ≤ 3 min; AI-video production ≤ 12 min; draft render ≤ 4 min; per-export ≤ 5 min |
| Progress freshness | Job progress updated ≥ every 2 s or per phase transition; SSE delivers within 1 s |
| Frontend | Core Web Vitals LCP ≤ 2.5 s on studio dashboard (fast 4G); route code-split; storyboard lists virtualized beyond 50 scene cards |
| Scale (design target) | 1,000 workspaces, 10,000 projects, 200 concurrent jobs, 50 TB media in year 1; horizontal worker autoscaling on queue depth |
| Media throughput | 1 worker renders 60s 1080p draft in ≤ 2.5 min CPU-bound (2 vCPU equivalent), exports parallelizable |

### 7.2 Reliability & availability

| Area | Requirement |
|---|---|
| Availability | API 99.5% MVP → 99.9% production target; worker pool degradable (jobs queue, UI remains usable) |
| Durability | Postgres PITR (RPO ≤ 5 min, RTO ≤ 1 h); object storage versioning for exports |
| Job reliability | ≥ 95% (MVP) / ≥ 98.5% success without manual retry; no lost jobs — at-least-once execution + idempotent effects |
| Graceful degradation | One AI provider outage falls back to secondary provider or `still_motion` pipeline; UI shows degraded-mode banner |
| Backpressure | Queue depth, provider rate limits and workspace concurrency enforced before enqueue; 429 with `Retry-After` |

### 7.3 Security, privacy, compliance

| Area | Requirement |
|---|---|
| Auth | Short-lived access JWT (15 min) + rotating refresh tokens (httpOnly, SameSite=Lax); OAuth (Google, Apple later); MFA for admin roles (P1) |
| Authorization | Workspace-scoped RBAC enforced server-side on every request; row-level checks in repository layer; IDOR test suite |
| Transport/storage | TLS 1.3 everywhere; encryption at rest (DB + bucket SSE); signed URLs only; secrets in managed secret store |
| PII | Minimal PII (email, name, avatar); EXIF stripped from uploads; data export & deletion (GDPR/CCPA) endpoints |
| Payments | No card data touches our servers (Stripe hosted fields/portal); webhook signature verification |
| AI safety | Prompt-injection defenses for URL/transcript content; moderation checks on uploads/outputs; provider data-retention settings configured (no training on customer data where available) |
| Copyright | Originality guard, licensing provenance for music/models, takedown workflow, consent for voice/likeness |
| Platform compliance | Only authorized APIs / permitted public data; no media downloading/scraping; robots/ToS respected; rate limits honored |
| Audit | Immutable audit log for auth events, billing, project deletes, member/role changes, exports |

### 7.4 Maintainability, observability, accessibility

| Area | Requirement |
|---|---|
| Code quality | TypeScript strict; shared contracts package (`zod` schemas + generated OpenAPI types); ESLint/Prettier; PR review required; unit test coverage ≥ 70% on engine/service logic |
| Observability | Structured JSON logs with `requestId`, `workspaceId`, `projectId`, `jobId`, `engineRunId`; OpenTelemetry traces across API → queue → workers → providers; Prometheus metrics; Sentry error tracking; alerting on job failure rate, provider latency, spend |
| Accessibility | WCAG 2.1 AA for core flows: keyboard operable stepper, focus states, contrast ≥ 4.5:1, captions on all video previews (simulated player has scene description text), reduced-motion support |
| Internationalization | All UI copy externalized (i18n-ready); English launch; locale-aware date/number formatting |
| Browser support | Evergreen Chrome/Edge/Safari/Firefox last 2 versions; responsive ≥ 360 px |
| Documentation | OpenAPI 3.1 spec kept in repo; ADRs for architecture decisions; runbooks for incidents |

### 7.5 Cost & efficiency requirements
- Every AI call is attributed to workspace/project/engine with `provider`, `model`, `units`, `cost_usd` in `engine_runs`.
- Hard per-workspace monthly COGS cap (configurable, default 45% of plan revenue) triggers job rejection + admin alert.
- Cached artifacts: DNA reports keyed by reference URL + refresh TTL (24h); trend snapshots 24h; keyframes/clips reused across draft/final renders; prompt prefix caching for LLM calls.

---

## 8. Product rules (mandatory guardrails)

1. **Originality first** — analyze patterns, never copy: no verbatim script reuse, no source video download, no third-party music/voice/character/branding reuse. Reference excerpts are never included in prompts for final script generation; DNA output is abstracted patterns only.
2. **Authorized data only** — platform metadata via official APIs / oEmbed / permitted public metadata; honor robots and rate limits; store only derived analysis plus minimal reference metadata; log the source method used.
3. **Virality is probabilistic** — UI and docs consistently state DNA/trend outputs are pattern-based estimates, not guarantees; show confidence and "why this might work" rationale rather than absolute claims.
4. **Character consistency is reference-driven** — multi-angle reference pack recommended and completeness surfaced; single-image limitation disclosed; identity lock token attached to every scene/frame; user can review identity before expensive generation.
5. **Honest resolution** — 4K export from a lower-resolution source is marked "Upscaled from <source>"; only native 4K generation may be labelled 4K native.
6. **Review gates** — script & storyboard must be explicitly approved before scene generation; scenes individually retakeable before final render.
7. **Editable scenes** — scene order, text, duration, expression, camera, background, transition, motion, SFX all editable pre-render.
8. **Async with recovery** — all generation/rendering/export is asynchronous; progress is tracked; retries/checkpoints produce no duplicate charges or partial corrupt outputs.
9. **Aspect-ratio native** — layout is aspect-aware at timeline/reframing level, not blind crop; text/captions safe areas per platform.
10. **Transparent cost** — credit estimate shown before any billable action; actual usage visible after; no silent regeneration charges.

---

## 9. Constraints & dependencies

| Constraint | Implication |
|---|---|
| Social platform API limits & ToS | Reference analysis depth varies by platform; some URLs yield only public metadata. Design supports partial DNA with confidence notes |
| Third-party AI provider variability | Provider selection per engine; schemas validated; fallback chains; timeouts & circuit breakers |
| Video-gen clip length (5–10s) & cost | Scenes > clip length split into multiple takes; hybrid still-motion mode is default on Free/Starter |
| FFmpeg single-threaded efficiency | CPU worker pool with autoscaling; NVENC optional later |
| Voice cloning ethics/law | Explicit consent, blocklist for public figures, provenance metadata |
| 4K cost/compute | 4K export opt-in on paid plans; honest labelling |
| Storage growth | Lifecycle policies: raw uploads retained per plan; intermediate frames GC after 30 days; exports retained per plan |

---

## 10. Key risks (summary; full register in [11](./11-roadmap-testing-deployment.md))

| Risk | Severity | Mitigation |
|---|---|---|
| Provider price/API changes | High | Adapter abstraction, config-driven model routing, cost ceilings, quarterly provider re-evaluation |
| Character drift across generated clips | High | Multi-angle refs, identity prompt templates, first-frame anchoring, per-scene retake, QA rubric |
| Platform API access restrictions | High | Official APIs/oEmbed first; compliant metadata fallback; no scraping; clear limitation copy |
| AI video cost explosion | High | Credit pre-check, default hybrid still-motion, max takes per scene, workspace COGS cap |
| Copyright/IP complaints | Medium | Originality guard, licensed music, provenance, takedown workflow |
| Async job failures at scale | Medium | BullMQ flows, checkpointing, idempotency, DLQ, partial-result resume |
| Low script approval / quality | Medium | Structured prompt library, few-shot exemplars, single-scene regeneration, eval harness |
