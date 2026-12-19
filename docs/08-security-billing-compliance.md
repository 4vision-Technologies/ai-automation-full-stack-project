# 08 — Authentication, Subscriptions, Security, Privacy, Compliance & Limitations

Related: [02 Workflows](./02-workflows.md) · [03 Architecture](./03-architecture.md) · [04 Data Model](./04-data-model.md) · [05 API](./05-api.md) · [07 Jobs & Storage](./07-jobs-rendering-exports.md) · [10 Costs](./10-costs-optimization.md)

---

## 1. Authentication & session management

### 1.1 Methods

| Method | Status | Notes |
|---|---|---|
| Email + password | MVP | Argon2id hash (`memoryCost 19456 KiB, timeCost 2, parallelism 1`), min 10 chars, breached-password check via HIBP k-anonymity range API at registration/change |
| Email magic link | P1 | Single-use token (32 bytes random, hashed at rest), 15 min TTL, invalidated on use; same email enumeration protections as password reset |
| OAuth — Google | MVP | Authorization Code + PKCE; minimal scopes `openid email profile`; links by verified email or `(provider, subject)` |
| OAuth — Apple | P1 | Required if native iOS app ships; Sign in with Apple |
| MFA — TOTP | P1 | RFC 6238, 30 s window ±1 step, 10 single-use recovery codes (hashed); **mandatory for `admin` platform operators**, optional for workspace users |
| Organization SSO (SAML/OIDC) | P2 | Enterprise plan only |
| Workspace API keys | P2 | `origyn_sk_{prefix}_{secret}`, only hash stored, scoped to workspace + role, revocable, last-used tracking, shown once |

### 1.2 Token & session model

```mermaid
sequenceDiagram
    participant B as Browser (web app)
    participant A as API /auth
    participant R as Redis (session store)
    participant DB as Postgres

    B->>A: POST /auth/login {email, password}
    A->>DB: verify Argon2id hash
    A->>R: create session family (sid, userId, wsDefault, uaHash, ip)
    A-->>B: Set-Cookie origyn_rt (opaque, 30d, HttpOnly, Secure, SameSite=Lax, Path=/api/v1/auth) + body {accessToken (15m), expiresAt}
    B->>A: API call Authorization: Bearer <accessToken>
    A->>A: verify JWT (HS256/RS256), check sid not revoked
    B->>A: POST /auth/refresh (cookie)
    A->>R: rotate refresh token (old marked used)
    alt token reuse detected
        A->>R: revoke entire session family
        A-->>B: 401 AUTH_REQUIRED
    else valid
        A-->>B: new accessToken + rotated refresh cookie
    end
```

| Property | Rule |
|---|---|
| Access token | JWT, 15 min TTL, claims `sub` (userId), `sid` (session id), `ws` (default workspace), `amr` (auth methods), `iat/exp`; signed with rotating asymmetric key (RS256) so workers/SSE can verify offline; stored in memory (not localStorage) |
| Refresh token | Opaque 256-bit random, 30 days sliding (absolute max 90 days), stored **hashed (SHA-256)** in Redis with `{ sid, userId, familyId, usedAt, uaHash, createdAt }`; rotation on every use with reuse detection → revoke family + security email |
| Cookies | `origyn_rt` only on `/api/v1/auth`; `HttpOnly; Secure; SameSite=Lax`; `__Host-` prefix in production; optional cookie-mode access token `origyn_at` with SameSite=Lax + CSRF double-submit token for browsers that prefer not to hold tokens in JS |
| CSRF | Cookie-authenticated mutating requests require `X-CSRF-Token` matching a readable `origyn_csrf` cookie; Bearer-token requests are exempt; SSE and downloads are GET-only |
| Logout | Revokes session family + deletes cookie; `POST /auth/logout-all` revokes all families for the user |
| Password reset / magic link | Token hashed in DB, single use, 15 min (reset) / 15 min (magic), invalidates existing sessions on password change |
| Brute force | Per IP+email counter in Redis: 5 failed logins → exponential delay, 10 → 429 for 15 min; alert on distributed attempts; generic error messages (no account enumeration) |
| Session visibility | `/settings/security` lists active sessions (UA, IP city, last seen) with revoke action (P1) |
| Service-to-service | API ↔ worker authenticate via private network + short-lived signed internal JWT (`aud=worker`) minted by API; Redis requires AUTH/TLS; no public exposure of worker |
| Secrets | Provider keys, DB URLs, signing keys only in cloud secret manager / encrypted env; never in repo; `.env.example` documents names only; keys rotated quarterly and on incident |

---

## 2. Authorization & multi-tenancy

### 2.1 Roles (workspace-scoped)

| Capability | Owner | Admin | Editor | Viewer |
|---|---|---|---|---|
| View projects, assets, exports, usage | ✔ | ✔ | ✔ | ✔ |
| Create/edit projects, run engines, approve scripts, render/export | ✔ | ✔ | ✔ | — |
| Download exports | ✔ | ✔ | ✔ | ✔ |
| Manage character library (create/edit) | ✔ | ✔ | ✔ | — |
| Delete projects (soft) | ✔ | ✔ | ✔ (own projects) | — |
| Invite/remove members, change roles | ✔ | ✔ | — | — |
| Billing, plan changes, top-ups, payment methods | ✔ | ✔ (billing role) | — | — |
| Workspace settings (retention, defaults, COGS cap) | ✔ | ✔ | — | — |
| Transfer ownership / delete workspace | ✔ | — | — | — |

Platform operator (`platform_admin`) is a separate, non-workspace role for `/api/v1/admin/*`, enforced by `PlatformAdminGuard` + mandatory MFA, and every action is audit-logged. No platform admin can read workspace media through product APIs without a break-glass procedure (time-boxed, justified, logged).

### 2.2 Enforcement

| Layer | Control |
|---|---|
| Route guard | `JwtAuthGuard` → resolves `userId`, `sid`; `WorkspaceGuard` resolves workspace from path/`X-Workspace-Id`/project lookup and asserts membership + role via `@Roles()` decorator |
| Service/repository | Every query on workspace-owned tables includes `workspace_id = :ws` from request context; repository helpers require the scoped context object (no raw unscoped access) |
| Row-level security (defense-in-depth) | Optional Postgres RLS policies keyed on `current_setting('app.workspace_id')` set per transaction in the Prisma middleware (P1) |
| Object storage | Bucket private; signed URLs minted only after authorization check; storage keys embed `workspaceId` and downloads re-verify ownership of the `assetId` |
| SSE | `/jobs/:jobId/events` verifies job → workspace membership before upgrading; event channel is per job id (ULID), never broadcast |
| Optimistic concurrency | Project mutations check `expectedRev`; no cross-workspace writes possible |
| Character/library sharing | Workspace-scoped only in v1; cross-workspace sharing via explicit link is P2 |
| Tests | Authorization matrix tests (role × endpoint) run in CI; every new endpoint requires a row in the matrix |

---

## 3. Subscriptions, credits & billing architecture

### 3.1 Model

- **Plans** (`free`, `starter`, `creator`, `studio`): monthly subscription via **Stripe** (Checkout + Billing Portal + webhooks). Plan definitions live in DB (`plans` table) and are editable via admin without deploy; prices/credits/limits are listed in [10 §5](./10-costs-optimization.md).
- **Credits**: workspace-scoped prepaid units consumed by engine runs. `credit_ledger` is append-only; `workspaces.credit_balance` is a denormalized cache updated only in the same transaction as a ledger insert (`SELECT ... FOR UPDATE` on workspace row).
- **Credit prices per engine output** are stored in a versioned `credit_prices` config (code-managed, surfaced via `/api/v1/config`); every job returns its credit estimate before confirmation.

### 3.2 Credit lifecycle

```mermaid
sequenceDiagram
    participant C as Client
    participant A as API (BillingService)
    participant DB as Postgres
    participant W as Worker
    participant PG as Providers

    C->>A: POST /edit/render (or exports, production/start, analyze…)
    A->>A: estimate credits from payload (e.g. 413 for a Standard 60 s video)
    alt balance < estimate
        A-->>C: 402 INSUFFICIENT_CREDITS {required, balance}
    else enough
        A->>DB: tx: ledger(-estimate, reason=reserve, key=reserve:{jobId}); balance -= estimate; create job
        A-->>C: 202 { job, estimatedCredits }
        W->>PG: calls with actual cost (engine_runs)
        W->>DB: tx: ledger(+refund = estimate - actualCredits, reason=settle_refund, key=settle:{jobId}); balance += refund; job.status=done
    end
    Note over W,DB: On terminal failure: refund = estimate - actualCreditsIncurred (0 if nothing ran)
```

| Rule | Detail |
|---|---|
| Reservation | Always at enqueue; `ledger.idempotency_key = "reserve:{jobId}"`; refund key `"settle:{jobId}"` — both unique, so retries/double dispatch cannot double-charge |
| Settlement | Actual credits = Σ engine credit prices for successful provider calls + deterministic compute credit (FFmpeg). Provider failures after retries are absorbed by the platform (not charged) unless `engine_runs` shows a billed provider result; policy configurable |
| Overrun | Video retries have a 15% overrun allowance on the estimate (documented in estimate breakdown `maxOverrunPct`); LLM engines 0% |
| Cache hits | 0 credits; recorded in `engine_runs` with `cache_hit = true` |
| Expiry | Monthly plan credits expire at period end (use-it-or-lose-it) except Studio rollover up to 1× monthly grant for 1 cycle; top-up credits expire after 12 months. Notify at 80% and 100% usage; `credits.low` at ≤ 10% remaining |
| Plan change | Upgrade: immediate proration via Stripe, new plan limits active immediately, credits granted pro-rata. Downgrade: at period end, limits reduced; existing exports keep retention until new period; over-quota workspaces become read-only for new jobs until under limits |
| Top-ups | Stripe PaymentIntent one-time packs; credited on `payment_intent.succeeded` webhook (idempotent by event id) |
| Past due | Stripe `invoice.payment_failed` → `past_due`: 7-day grace with banner; after grace workspace becomes read-only (existing downloads still work), then jobs blocked with `402` and plan reverts to Free limits 30 days later |
| Refund / dispute | Support-issued ledger `adjustment` entries (requires admin role, reason, audit log); chargeback → workspace suspended pending review |

### 3.3 Stripe integration

| Concern | Implementation |
|---|---|
| Checkout | `POST /billing/checkout` creates Checkout Session (`mode=subscription`, `client_reference_id=workspaceId`, metadata) → returns URL; success/cancel URLs to app settings |
| Portal | `POST /billing/portal` returns Billing Portal session for payment methods/invoices/cancel |
| Webhooks | `POST /api/v1/webhooks/stripe` verifies raw-body signature (`STRIPE_WEBHOOK_SECRET`), stores event in `webhook_events` (unique `event_id`), processes idempotently, returns 200 quickly (async processing via outbox for slow parts). Handled: `checkout.session.completed`, `customer.subscription.created/updated/deleted`, `invoice.paid`, `invoice.payment_failed`, `payment_intent.succeeded/failed`, `charge.refunded` |
| Source of truth | Stripe owns subscription status; local `subscriptions` table mirrors it via webhooks; a nightly reconciler pulls drift for active subscriptions |
| Tax/VAT | Stripe Tax enabled by default in supported regions; invoices handled by Stripe |
| Free trial / abuse | One trial/Free workspace per verified email + payment fingerprint; device/IP heuristics on Free grants; Free exports carry watermark |

### 3.4 Cost guardrails tied to billing

| Guard | Behaviour |
|---|---|
| Workspace COGS cap (`cogs_cap_ratio`, default 0.45) | If rolling 30-day COGS / revenue-collected-for-credits exceeds cap → admin alert, automatic throttle of AI-video-enabled features for that workspace, top-up-only mode |
| Global provider spend cap per day | Redis counter per provider; at 100% the router pauses that candidate (fallback or delayed job), page on-call |
| Anomaly detection | > 3σ credits/hour per workspace or > 50% provider failure rate → flag for review; hard rate limits still apply |
| Zero-cost demo mode | `MOCK_MODE` / `VITE_API_MODE=mock` runs no provider calls; preview environments use mock adapters |

---

## 4. Security controls

### 4.1 Application security

| Area | Control |
|---|---|
| Transport & headers | TLS 1.2+ everywhere including internal; HSTS (preload), `X-Content-Type-Options: nosniff`, `Referrer-Policy: strict-origin-when-cross-origin`, `Permissions-Policy` minimal, CSP `default-src 'self'` + explicit CDN/font origins, frame-ancestors 'none' on app (except none needed) |
| Input validation | zod schemas at every boundary (HTTP DTOs, queue payloads, provider responses, timeline JSON); strict unknown-key rejection; size limits on JSON bodies (1 MB default) |
| SSRF (reference URL fetch) | Resolve DNS then block private/link-local/loopback/metadata ranges (RFC 1918, 127/8, 169.254/16, ::1, fc00::/7, 100.64/10), allow only http/https, re-resolve on redirect (max 3 redirects), allowlist of platform metadata endpoints, 10 s timeout, response size cap 512 KB, never fetch arbitrary embedded URLs from metadata |
| Prompt injection | Reference metadata wrapped as untrusted data; engine outputs cannot trigger tools; structured JSON schemas; no code execution |
| File uploads | MIME allowlist + magic-byte sniff + full decode (`sharp`, `limitInputPixels` 100 MP), max 14 MB image, EXIF/GPS stripped, re-encoded; filenames never used as paths; stored keys generated server-side; ClamAV scan (P1) |
| FFmpeg hardening | `spawn` argv arrays only (no shell), inputs are server-controlled temp files with safe names, `-filter_complex_script` files generated by our code, no user-supplied filter strings, resource limits (threads, disk quota, wall timeout), container runs as non-root with read-only root FS + writable `/tmp` |
| SQL & ORM | Prisma parameterized queries; raw SQL only via reviewed migrations; no string interpolation from request data |
| XSS | React escaping by default; user-supplied text never passed to `dangerouslySetInnerHTML`; exported metadata JSON served as attachment; markdown/script rendering not enabled |
| IDOR | All resource lookups scoped by workspace; random ULIDs; authorization tests in CI |
| Rate limiting & abuse | Per IP/user/workspace limits ([05 §9](./05-api.md)); Cloudflare/WAF in front; bot protection on auth endpoints; signup email verification |
| Secrets & supply chain | Secret manager; least-privilege provider keys (separate keys per env; spend-limited keys where provider supports); lockfile + `npm audit`/Dependabot; container image scanning (Trivy) in CI; SBOM (CycloneDX) per release; signed images (cosign, P1) |
| Logging | Structured JSON logs with `requestId`, no tokens/cookies/passwords/signed URLs; PII redaction; error tracking (Sentry) with scrubbing; audit log for security-relevant actions |
| Backups | Encrypted snapshots; quarterly restore drill |
| Vulnerability mgmt | Dependency updates weekly; annual third-party penetration test before scale-up (P1); `security.txt` + disclosure policy |
| Incident response | Severity matrix, on-call rotation, 72-hour GDPR breach notification runbook, post-incident review; key rotation & session revocation runbook |

### 4.2 Data security & isolation

| Data class | At rest | In transit | Access |
|---|---|---|---|
| Credentials / tokens | Argon2id (passwords), SHA-256 (refresh tokens, magic links), never reversible | TLS | Auth module only |
| User content (uploads, generated media) | R2 SSE, private bucket, workspace-prefixed keys | TLS + signed URLs ≤ 15 min | Workspace members via signed URLs; workers via internal creds |
| Project/script/DNA JSON | Postgres disk encryption (cloud KMS) | TLS | Workspace members; platform admin break-glass only |
| Billing data | Stripe holds card data (we never see PAN); local stores customer/subscription ids + ledger | TLS | Owner/Admin billing, finance ops |
| Provider credentials | Secret manager; runtime env injection | — | Ops only |
| Analytics | Pseudonymous IDs; no script/VO content in analytics events | TLS | Product/growth |

---

## 5. Privacy & data protection

### 5.1 Data inventory & roles

- **Controller**: Origyn Studio (the SaaS operator). **Processor** for customer content (workspace data) under a DPA; **sub-processors**: cloud infra (Fly/Railway/AWS), Cloudflare (R2/CDN), Neon/Supabase/RDS, Upstash/ElastiCache, AI providers (LLM, image, video, voice, STT), Stripe, email provider (Resend/Postmark), Sentry, analytics. A public sub-processor list with purpose, region and DPA link is maintained; 30-day change notice.
- **Customer data we process**: account data (email, name, auth metadata), workspace content (project titles, URLs, DNA reports, scripts, prompts, character images, voice selections, generated media, exports), usage/cost records, billing identifiers.
- **Special-category/minors**: service not directed at children (18+); face images of real people are allowed only when the uploader is that person or holds documented permission (character upload checkbox + ToS representation); no public-figure cloning; CSAM/NCII hash-matching via provider moderation → hard block + report per law.

### 5.2 Rights & operations (GDPR / UK GDPR / CCPA-CPRA)

| Right | Implementation |
|---|---|
| Access / portability | `GET /api/v1/workspaces/:wid/export-data` (P1) produces JSON of projects/scripts + ZIP of media links, within 30 days (target 72 h) |
| Erasure | Workspace delete → soft delete 30 days → hard delete; media objects purged via `asset.gc`; ledger retained 7 years as financial record (legal obligation); backups expire within 30 days |
| Rectification | Profile/workspace settings; script edits |
| Restriction/objection | Workspace read-only mode via support; marketing opt-out per email |
| Do not sell/share (CPRA) | We do not sell personal information; analytics configurable, GPC signal honored for marketing site |
| Automated decision-making | No solely-automated decisions with legal effect; content moderation blocks are reviewable via support |
| Data location | Primary region US or EU chosen per deployment; sub-processor regions documented; EU customers can be pinned to EU region (P2) |
| Retention | Per [04 §5.4](./04-data-model.md) and [07 §7.4](./07-jobs-rendering-exports.md) |

### 5.3 AI provider data handling

- All AI providers must be on **zero-data-retention / no-training** configurations where offered (enterprise API tiers, data processing addenda). Provider selection in [09](./09-tech-comparisons.md) lists data-use notes; any provider without a no-training commitment is disqualified from production or requires explicit workspace consent.
- We store prompts/outputs needed for product function (scripts, DNA, render records); `engine_runs` stores metadata and prompt hash/version, not raw full prompts for failed moderation content (PII minimization).
- Voice cloning: requires explicit recorded consent statement (upload/recording + checkbox) and verified account; cloned voice stored only for that workspace and never used across workspaces; deletion on request.
- User content is **not** used to train our models or shared across workspaces; shared caches (trend snapshots, TTS voice-text cache within a workspace, public catalogue) never mix workspace-private content. Cross-workspace cache scope: DNA cache keyed by public URL metadata only (public data); voice cache is workspace-scoped.
- Transparency: AI disclosure in exports (`aiGenerated: true` metadata, provider/model provenance), UI labeling of generated content, and plain-language explanation in the privacy notice of which sub-processors see which content.

### 5.4 Communications & cookies

- Transactional email only via verified domain (SPF/DKIM/DMARC); marketing requires opt-in.
- Marketing site cookie banner with granular consent (analytics/marketing); app uses strictly necessary cookies (session) only; no third-party trackers in the studio app.
- Privacy notice, DPA template, sub-processor list, and cookie policy are launch prerequisites.

---

## 6. Copyright, originality & AI content policy

### 6.1 Core rules

| Rule | Enforcement |
|---|---|
| No copying of creator videos, audio, scripts, or branding | Research engine fetches **metadata only** via oEmbed / official APIs / public OpenGraph tags; no video/audio download, no transcript scraping of third-party content; scripts are written from scratch from DNA patterns; originality screen ([06 §0.2](./06-ai-engines.md)) rejects ≥ 12% 5-gram overlap or ≥ 12-word matches and regenerates once; UI shows originality badge |
| No reuse of creator branding | No scraping of logos/watermarks; generated visuals are original (AI-generated or licensed assets); thumbnails/covers composed from our own frames |
| Music & SFX | Only Origyn-owned or commercially licensed catalogue whose license permits redistribution of synced video outputs to end users (SaaS-suitable license); each asset carries `licence` metadata copied into export provenance; user-uploaded music requires ownership representation |
| Fonts | Open-source/commercially licensed fonts bundled in worker image with license files |
| Character likeness | Users may upload only their own face or licensed characters; public figures (politician, celebrity, etc.) blocked by a deny-list check on prompts/names (best-effort; also provider safety filters); photorealistic depiction of real people requires consent checkbox at upload |
| Voice | Preset voices licensed for commercial use; cloned voices require consent; no cloning of public figures or third parties |
| Output ownership | ToS: user owns outputs they generate, subject to provider terms and law; Origyn receives a limited license to host/process/display as needed to run the service; users are responsible for their uploads and for verifying rights before publishing |
| AI disclosure | Export metadata + optional visible label; guidance for users to comply with platform AI-disclosure rules and local law (e.g., EU AI Act transparency obligations for synthetic media) |
| Provider terms | Only providers whose terms allow commercial use of outputs and do not require attribution (or attribution is added automatically) are eligible; recorded in [09](./09-tech-comparisons.md) |

### 6.2 Originality pipeline (cross-engine)

```mermaid
flowchart LR
    A[Reference metadata<br/>title, description snippet, tags] --> B[Build short reference fingerprint<br/>5-gram set from permitted excerpts only]
    C[Generated script / idea / metadata] --> D[Originality screen]
    B --> D
    D -->|overlap < threshold| E[Pass → store originality score]
    D -->|overlap ≥ threshold| F[Regenerate once with stricter prompt]
    F --> G{Second pass?}
    G -->|Pass| E
    G -->|Fail| H[Flag needs_review → user must edit before approval]
```

Reference excerpts are kept volatile in memory during the job; only hashed fingerprints + scores are persisted in `ideas.originality` / `engine_runs`.

### 6.3 Takedown & dispute process

- Public `copyright@origyn.studio` / web form; DMCA-compliant notice fields (identification of work, URL, contact, good-faith statement, signature).
- Operations: acknowledge within 2 business days; disable/remove reported content or workspace feature; notify uploader with counter-notice instructions; maintain repeat-infringer policy (workspace termination after 2 valid strikes); log everything.
- Because research stores only metadata and outputs are generated, the most likely complaint vectors are uploaded character images (likeness/copyright) and reference-derived outputs — both covered by audit trail (`reference_sources`, `engine_runs` prompt versions, originality scores) and upload representations.

---

## 7. Platform API & data-source compliance

| Platform | Data used | Allowed mechanism | Explicitly not done | Failure mode |
|---|---|---|---|---|
| YouTube | Video/channel title, description, tags, public stats, channel name, thumbnails (only to identify reference, not reused in output) | YouTube Data API v3 with our key (quota-limited) and/or oEmbed endpoint and public page metadata; YouTube API Services Terms + Developer Policies honored (no data storage beyond what is needed; no downloading of audiovisual content; API data not used to train models) | Downloading videos/audio, scraping watch pages at scale, fetching captions/transcripts of third-party videos, monitizing raw API data | Quota exceeded → oEmbed fallback; if both fail → `REFERENCE_UNREACHABLE` / low-confidence analysis |
| TikTok | Display name, creator handle, title/description, cover image URL from oEmbed/public OpenGraph | oEmbed endpoint where available + public page metadata; respect robots.txt; official Research/Display API only with approved app | Video download, watermark removal, private data, bulk scraping | Many profiles blocked → low-confidence DNA from handle/title only; UI explains |
| Instagram / Facebook | Public profile/page name, caption snippet, media type from OpenGraph; Graph API if app review + user token present | Meta oEmbed / public page metadata; Meta Platform Terms; Graph API with user-authorized token during app review | Scraping logged-in views, downloading media, storing user data points | Limited availability → `confidence=low`; Meta API integration gated behind app review (P2) |
| General web URLs | Title, meta description, OpenGraph tags | Server-side fetch with SSRF guard + robots.txt respect | Private hosts, paywalled content, bypassing auth | `REFERENCE_NOT_PERMITTED` / `REFERENCE_UNREACHABLE` |

**Legal basis of analysis**: analyzing publicly available metadata to derive general patterns (pacing, hook structure, niche, audience) is a transformative, pattern-level analysis; no media is copied, stored, or re-published; no personal data beyond public creator handle is processed, and creator handles are not displayed in generated outputs. `reference_sources.compliance` records `media_downloaded:false`, `robots_respected:true`, methods used, and timestamp for auditability.

**Platform publishing (future)**: v1 only exports files for manual upload; automated posting to platforms requires each platform's publishing API and app approval (YouTube Data API upload with user OAuth, TikTok Content Posting API, Meta Graph Reels publishing) and is deferred to Phase 4+ / P2 with explicit per-platform compliance review. No unofficial "auto-poster" bots.

---

## 8. Technical & product limitations (explicit)

These are acknowledged constraints communicated in-product and to stakeholders; they shape the MVP recommendation in [11](./11-roadmap-testing-deployment.md).

| # | Limitation | Why | Product handling |
|---|---|---|---|
| L1 | **Not every social URL yields complete channel/video data** | Platforms restrict unauthenticated access; TikTok/Instagram often return only OpenGraph; no media download is permitted | Analysis degrades gracefully with `confidence: high/medium/low`; UI states what signals were used; user can add a topic/niche manually; no retry storms |
| L2 | **AI identifies virality-associated patterns but cannot guarantee virality** | Audience/distribution depend on many factors outside the model | UI labels scores as "Virality pattern fit — heuristic, not a guarantee"; no marketing claim of guaranteed views; ideas show `whyNow` separating observed signals from AI inference |
| L3 | **A single character image is often insufficient for consistent characters** | Models drift on face/wardrobe/angles across scenes | Recommend multi-angle reference pack (front, 3/4, side), generate turnaround (P1), identity lock + consistency rules in every prompt, visual QA score, retake flow, default `still_motion` for keyframe-level control; target identity pass ≥ 85% hybrid (not 100%) |
| L4 | **4K export from lower-resolution source is not native 4K** | Keyframes/clips are generated at 1080-class; upscaling adds pixels, not detail | `upscaled: true` + `native_resolution` + "Upscaled 4K" badge + metadata note; native 4K generation deferred |
| L5 | **AI video clips are short (≈5–10 s) and costly** | Provider limits and per-second pricing | Hybrid pipeline: `still_motion` default; `image_to_video` opt-in for hook/climax scenes only; fallback to still-motion on failure; plan gating |
| L6 | **LLM outputs are probabilistic** | Structured outputs reduce but don't eliminate variance | Schema validation + repair round, low temperature for DNA/script, originality screen, mandatory human approval of script/scene plan, "needs_review" flags |
| L7 | **Voice quality and pronunciation vary by language/accent** | TTS limitations | Voice catalogue with previews; regenerate per scene; editable script text before render; pronunciation overrides (P2) |
| L8 | **Provider availability, rate limits and price changes** | Third-party dependency | Multi-provider router + circuit breaker + fallback chains; model registry is config; daily spend caps; prices re-verified in [09](./09-tech-comparisons.md) before contracting |
| L9 | **Third-party models are not deterministic across versions; deleted provider outputs cannot be replicated bit-exact** | Model updates/retirements | Store all generated assets immediately in our storage; exports are durable deliverables; export backup offered |
| L10 | **Platform specs, APIs and policies change** | External | Preset catalogue and validation rules versioned in DB; monthly spec review; compliance fields on reference sources |
| L11 | **AI moderation can produce false positives/negatives** | Imperfect classifiers | User can edit/retry; human support appeals; donor-blocklist only for high-risk categories |
| L12 | **Long-form (> 3 min) videos are slow and expensive to render/enhance** | FFmpeg CPU + per-second AI costs | v1 targets ≤ 90 s shorts; longer formats are Studio/P2 with draft-first workflow and queue priority |
| L13 | **Mock/demo mode is not a substitute for provider integration** | `src/mock/*` produces deterministic placeholder assets | Demo mode clearly badged; live mode gated on keys; evals run only in staging/prod |
| L14 | **No automated publishing in v1** | Platform app review and compliance | Manual download/upload; publishing APIs planned as separate gated phase |

---

## 9. Compliance checklist before public launch

- [ ] Terms of Service, Privacy Notice, DPA, Cookie Policy, Acceptable Use Policy, AI Content Policy published and linked in app.
- [ ] Sub-processor list incl. AI providers with data-use notes and DPAs signed.
- [ ] Stripe live mode + tax + billing portal tested with webhook replay tests; refund/cancel flows verified.
- [ ] Copyright/DMCA agent + takedown workflow live; prod notice address monitored.
- [ ] Data deletion + export runbooks verified end-to-end (workspace delete → object purge).
- [ ] Security headers, CSP, dependency scan, container scan, secret scan in CI; pen-test scheduled.
- [ ] Provider terms review signed off (commercial use, attribution, no-training configuration confirmed).
- [ ] AI disclosure + provenance present in export metadata; UI disclaimers for virality score, 4K upscale, and reference confidence.
- [ ] Backup restore drill and incident-response runbook exercised.
