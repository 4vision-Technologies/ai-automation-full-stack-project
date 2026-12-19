# 09 — Technology Evaluation & Comparison Matrices

Related: [03 Architecture](./03-architecture.md) · [06 AI Engines](./06-ai-engines.md) · [10 Costs](./10-costs-optimization.md) · [11 Roadmap](./11-roadmap-testing-deployment.md)

> **Pricing caveat.** All prices below are indicative list prices compiled for planning (USD, late-2025/2026 public price sheets). AI provider pricing and model line-ups change frequently. The **model registry is configuration** ([03 §5.2](./03-architecture.md)); before contracting or publishing cost targets, re-verify against the providers' live pricing pages and run the eval harness ([11 §5](./11-roadmap-testing-deployment.md)) on the current model versions.

---

## 1. Evaluation method

Each candidate is scored 1–5 (5 best) on the criteria relevant to its category; weights sum to 100%. Scores are planning judgments based on public documentation, benchmarks and our engine needs — they must be confirmed by a small bake-off with our golden sets before final provider selection.

| Category | Criteria & weights |
|---|---|
| LLM | Output quality/instruction following 30 · Structured output & reliability 20 · Price per 1M tokens 20 · Latency 10 · Data-use/licensing 10 · Ecosystem/tooling 10 |
| Image generation | Character/reference consistency 30 · Output quality/aesthetics 25 · Price per image 20 · Text/typography & control 10 · Speed 10 · Commercial licensing & safety 5 |
| Video generation | Motion quality/realism 25 · Character/identity preservation 20 · Price per second 20 · Clip length & resolution options 15 · Speed/turnaround 10 · API maturity & licensing 10 |
| Voice (TTS) | Naturalness 30 · Voice cloning/consistency 20 · Price 20 · Word/character timestamps 15 · Multilingual 10 · Licensing 5 |
| STT / alignment | Word-level timestamp accuracy 35 · Price 25 · Speed 20 · Language coverage 10 · API maturity 10 |

---

## 2. Platform stack decisions (non-AI)

| Layer | Recommended | Alternatives considered | Decision rationale | Indicative cost |
|---|---|---|---|---|
| Web frontend | **Next.js 15 (App Router)** target; **existing React 19 + Vite 6 SPA for MVP** | Remix, SvelteKit, keep Vite forever | Marketing site + auth pages benefit from Next.js SSR/SEO; studio is a heavy client app that already exists and is verified (ADR-04). Migrate incrementally by hosting the SPA under the Next.js app or moving routes after MVP | Vercel Pro $20/user/mo |
| Studio state/data | React Query (or existing fetch wrapper) + SSE job hook | Redux, SWR | Minimal change from current `src/api.ts` boundary; SSE subscription per active job | — |
| Backend API | **NestJS 11 (Fastify adapter) modular monolith** | Express (current prototype), Fastify raw, Go, Django | Typed modules match the 7-engine domain; DI for provider adapters; OpenAPI generation; Express prototype is reference for contracts only | Included in container cost |
| Workers | **NestJS standalone app + BullMQ 5** | Temporal, Inngest, AWS Step Functions, Celery | BullMQ Flows give parent/child fan-out with retries, delays and Redis we already run; Temporal adds operational weight; serverless limits hurt 10-min FFmpeg jobs | Worker containers ~$60–150/mo MVP |
| Database | **PostgreSQL 16** (Neon/Supabase/RDS) + Prisma; pgvector optional | MySQL, MongoDB, Supabase-only | Relational ledger + JSONB documents; transactional credit settlement; strong ecosystem | Neon Launch ~$19–25/mo |
| Queue/cache | **Redis 7** (Upstash/ElastiCache) + BullMQ | SQS+DB polling, RabbitMQ, Kafka | BullMQ features (flows, rate limiting, repeatables) require Redis; low ops | Upstash ~$10–30/mo |
| Object storage | **Cloudflare R2** (default) | AWS S3, Backblaze B2, Supabase Storage | S3 API compatible, **zero egress fees** (video downloads are the dominant cost risk), presigned PUT/GET, CDN integration | $0.015/GB-mo, egress $0 |
| Video processing | **FFmpeg 7** (libx264, libass, zimg, loudnorm) on CPU containers | Shotstack, Creatomate, Mux, Cloudinary transforms | Per-render platform fees for timeline editing are significant at scale; FFmpeg gives full control of timeline, captions and safe areas; container-based, can move to GPU later | bundled in worker compute |
| Compute | MVP: Fly.io or Railway containers; Scale: AWS ECS Fargate (or K8s) | Vercel serverless (no), Heroku (cost), bare EC2 | Long-running FFmpeg needs always-on CPU; Fargate task-per-queue autoscaling via queue depth | API ~$20–30; workers $60–150 |
| Auth | Custom JWT (NestJS) + Auth.js on Next.js for OAuth; or Clerk/WorkOS managed | Auth0 (pricey at scale), Supabase Auth | Full control over refresh rotation/device sessions; Auth.js OAuth is cheap; managed auth considered for speed but adds per-MAU cost | $0–50/mo |
| Payments | **Stripe** (Checkout, Billing Portal, Tax, webhooks) | Paddle (merchant of record), Lemon Squeezy | Industry standard, subscriptions + credits top-ups + tax; MoR option (Paddle) useful if global VAT burden is high | 2.9% + $0.30 |
| Email | Resend or Postmark | SES | Deliverability + templates; SES cheapest at scale | $0–20/mo |
| Observability | OpenTelemetry + Grafana Cloud (or Sentry + Axiom) | Datadog (cost) | Traces across API→queue→worker, Sentry for errors, structured logs | $26–80/mo |
| CI/CD | GitHub Actions, Docker images, Fly/Railway deploy or ECS via Terraform | GitLab CI, Render | Simple, free minutes for small team | $0–40/mo |

**Storage comparison (why R2):** For a video product, egress dominates. S3 standard is $0.023/GB-mo + $0.09/GB egress; a single 60 s 1080p export ≈ 60–80 MB; at 10,000 downloads/mo that is ~700 GB → ~$63/mo egress on S3 vs $0 on R2. R2 also supports S3 API so `@aws-sdk/client-s3` works unchanged and MinIO can emulate locally.

---

## 3. LLM providers (Engines 01, 02, 04)

| Criterion (weight) | Anthropic Claude (Sonnet-class) | OpenAI GPT (flagship / mini) | Google Gemini (Pro / Flash) | Open-weight (Llama/Qwen/Mistral via Together/Fireworks/self-host) |
|---|---|---|---|---|
| Instruction following & long-context quality (30) | **5** — strong at nuanced analysis, following negative constraints ("patterns only, never quote") | 5 — strong structured JSON, broad knowledge | 4–5 — strong, large context, cost-effective Flash | 3–4 — good for cost-sensitive fallback/custom topics |
| Structured output reliability (20) | 4–5 (tool-use / JSON schema) | **5** (native strict JSON schema) | 4–5 (response schema) | 4 (guided JSON; self-host needs vLLM grammar) |
| Price per 1M tokens (20) | 3 — ~$3 in / ~$15 out (Sonnet-class); ~$1 / ~$5 Haiku-class; prompt caching & batch discounts | **4** — flagship ~$1.25 / ~$10; mini ~$0.25 / ~$2; cached input discount | **5** — Flash ~$0.30 / ~$2.50; Pro ~$1.25–$2 / ~$10–12 | **5** — ~$0.10–$0.60 / ~$0.20–$2 or GPU costs |
| Latency (10) | 4 — ~3–6 s for 2–4k output tokens | 4 | **5** (Flash) | 3–4 (depends on host) |
| Data use / licensing (10) | 5 — commercial API, no training on API data by default, zero-retention options | 4–5 — API data not used for training by default; retention options | 4 — commercial terms, data-use commitments vary by tier | 5 — open weights, self-host possible |
| Ecosystem/tooling (10) | 4 | **5** | 4 | 3 |
| **Weighted score** | **4.4** | **4.5** | **4.6** | **3.9** |
| Role in Origyn | **Primary** for DNA, ideas, script (long constraint-following prompts, low hallucination on negative rules) | **Fallback #1** + repair-round model; also cheapest for simple custom-topic refinement | **Fallback #2**; Flash for cost-sensitive bulk idea generation | Not needed in MVP; optional later for bulk generation |

**Recommendation:** Anthropic Claude Sonnet-class as primary for Engine 01 Content DNA and Engine 04 AI Director; OpenAI as first fallback (structured outputs + strong JSON schema); Gemini Flash as cost fallback and candidate for high-volume Trend Discovery. All three expose structured output; our adapter normalizes to the same `LlmProvider` interface ([06 §0.4](./06-ai-engines.md)). Use provider prompt caching for the large static system prompts (DNA rubric, script rules) to cut input cost.

---

## 4. Image generation providers (Engine 03 turnaround, Engine 05 keyframes)

| Criterion (weight) | OpenAI `gpt-image` family | Google Imagen (3/4 class via Vertex) | Black Forest Labs Flux (1.1 Pro / Kontext / Dev via BFL or Fal/Replicate) | Ideogram / Recraft | Self-hosted Flux/SDXL + LoRA |
|---|---|---|---|---|---|
| Character/reference consistency (30) | **5** — image-edit/reference input, keeps identity and outfit well with reference images | 4 — strong aesthetics; subject reference limited in availability | **5** with Kontext/reference conditioning; best-in-class prompt adherence; LoRA path for locked identity | 3 — strong typography/design, weaker multi-image identity | **5** with trained LoRA but training/ops effort |
| Output quality/aesthetics (25) | 4–5 | **5** — photoreal, prompt adherence | **5** — control & quality | 4 | 4 |
| Price per image (20) | 3 — ~$0.02–$0.06 standard 1024-class; ~$0.17–$0.25 premium/high | 4 — ~$0.03–$0.06 | 4 — ~$0.03–$0.06 (Pro), ~$0.01–$0.03 (Dev/schnell hosts) | 4 — ~$0.02–$0.08 | 3–4 at scale, high fixed ops/GPU cost |
| Control/typography (10) | 4 — good in-image text | 4 | 4 (Kontext edits); typography moderate | **5** | 3–4 |
| Speed (10) | 4 — ~10–30 s | 4 | **5** — 3–10 s on hosted | 4 | 3 |
| Licensing/safety (5) | 5 — commercial use allowed, moderation built in | 5 | 4–5 — Apache-2.0 for Dev/schnell; Pro license terms per host | 4 | 5 (open licenses with use restrictions) |
| **Weighted score** | **4.2** | **4.4** | **4.5** | **3.8** | **4.1** |
| Role | **Primary keyframes** — reference/edit model gives best identity consistency through the API; strongest safety/moderation | **Fallback keyframes** + premium aesthetic tier | **Secondary fallback** / cost alternative; candidate for turnaround reference sheet; LoRA training (P2) for Studio identity lock | Covers/thumbnails with text (P2) | P2 only for Studio heavy users |

**Character consistency strategy (multi-provider):** consistency comes from the pipeline, not one model: (1) identity lock token + deterministic attributes ([06 §3](./06-ai-engines.md)); (2) multi-angle reference pack uploaded by user and sent as reference images on every keyframe call (providers with multi-reference/edit capability: OpenAI image edit, Flux Kontext, Imagen subject customization where available); (3) standardized prompt scaffold (character sheet + scene + camera + wardrobe + lighting); (4) visual QA score (face embedding similarity + human review loop) with automatic retake if below threshold; (5) optional LoRA per character (P2, `character_models`). **A single image is treated as low-confidence and the UI prompts for at least 2–3 angles.**

---

## 5. Video generation providers (Engine 05 `image_to_video`)

| Criterion (weight) | Google Veo (3.x / Fast) | Kling (2.x) | Runway Gen-4 / Turbo | Luma Ray (2/3) | OpenAI Sora 2 (+Pro) | MiniMax Hailuo | Self-hosted Wan 2.x (GPU) |
|---|---|---|---|---|---|---|---|
| Motion quality/realism (25) | **5** | **5** | 4–5 | 4 | **5** | 4–5 | 4 |
| Identity preservation from image/reference (20) | 4–5 (image-to-video + reference) | 4–5 | 4 | 4 | 4 | 4 | 4 |
| Price per second (20) | 3 — Fast ~$0.15/s; standard with audio ~$0.40/s | 4 — ~$0.05–$0.15/s standard tiers | 3–4 — ~$0.05/s Turbo, ~$0.12/s standard | 4 — ~$0.05–$0.12/s | 2 — ~$0.10/s standard, $0.30–$0.50/s Pro | **5** — ~$0.03–$0.05/s | 3 — GPU $0.5–$2/hr, slow; breaks even only at very high scale |
| Clip length & resolution (15) | 5 — 5–8 s, 720p/1080p, vertical, native audio | 4–5 — 5–10 s, 720p/1080p | 4 — 5–10 s, 720p/1080p | 4 | 4–5 — up to 10–15 s, 720p/1080p | 4 — 6–10 s, 1080p | 4 |
| Speed (10) | 3–4 — minutes | 3–4 | 4 | 4 | 3 | 4 | 2 |
| API maturity & licensing (10) | 4–5 | 4 | **5** — mature API | 4 | 4 | 3–4 | 5 (open weights) |
| **Weighted score** | **4.2** | **4.4** | **4.2** | **4.0** | **3.7** | **4.4** | **3.6** |
| Role | **Primary clip candidate** (Fast tier for hook/climax) | **Fallback / cost primary** for standard i2v tiers | Fallback #2; strong API reliability | Cost fallback | Premium audio-heavy scenes (P2) | Volume i2v when budget-constrained (evaluate licensing/data-use first) | Not for MVP |

**Recommendation:** treat i2v as an *augmentation*, not the default. Router chain `google/veo-fast → kling/standard → still_motion fallback`. Generate clips only for the hook scene and one climax scene (≤ 2 clips of 5 s in `image_to_video` mode, max per plan), because 6 × 8 s of i2v would cost more than our whole per-video COGS target. Providers must be reviewed for: commercial use of outputs, likeness/safety filters, data retention, availability of vertical aspect ratio, and whether generated clips carry watermarks in the API tier.

---

## 6. Voice (TTS) and speech alignment (STT)

### 6.1 TTS

| Criterion (weight) | ElevenLabs | OpenAI TTS (`tts-1` / `gpt-4o-mini-tts`) | Google Cloud TTS / Chirp 3 HD | Cartesia / PlayHT | Self-hosted open TTS |
|---|---|---|---|---|---|
| Naturalness (30) | **5** | 4 | 4 | 4–5 | 3–4 |
| Voice consistency & cloning (20) | **5** — voice IDs + consented instant clone | 3 (fixed preset voices, no cloning) | 4 (custom voice via Vertex) | 4 (clones) | 4 (clones) |
| Price (20) | 2–3 — ~$0.10–$0.20 per 1k chars (≈ $0.10–$0.20 per 60 s VO); Flash/turbo cheaper | **5** — ~$15/1M chars ≈ $0.01–$0.02 per 60 s VO | 4–5 — ~$16–30/1M chars | 3–4 | 4 (GPU) |
| Word/character timestamps (15) | **5** — native alignment data | 3–4 — word timestamps in newer APIs | 4 (timepoints via SSML) | 4 | 3 |
| Multilingual (10) | **5** | 4 | **5** | 4 | 3–4 |
| Licensing (5) | 4–5 commercial use; cloning consent rules | 5 | 5 | 4 | 4 |
| **Weighted score** | **4.2** | **4.2** | **4.3** | **4.0** | **3.6** |
| Role | **Premium voices tier** (character voices, cloned voices) | **Default / Standard voices** — cheapest, fast, timestamps available; fallback for all | Fallback / non-English | Evaluate for cost | Not needed |

**Recommendation:** two voice tiers: **Standard** (OpenAI TTS default at ~$0.01–0.02 per video) and **Premium** (ElevenLabs, ~$0.10–0.20 per video; included in Creator/Studio or +credits on Starter). ElevenLabs is primary for clone/consistent character voice IDs; OpenAI TTS is the universal fallback and the cost-optimization lever for Free/Starter.

### 6.2 STT / forced alignment

| Criterion (weight) | Deepgram Nova-class | OpenAI Whisper / gpt-4o-transcribe | AssemblyAI | Groq/Fal hosted Whisper large-v3-turbo |
|---|---|---|---|---|
| Word-level timestamp accuracy (35) | **5** | 4 | **5** | 4 |
| Price (25) | 4 — ~$0.005–$0.01/min | 4–5 — ~$0.006/min (mini ~$0.003) | 3–4 — ~$0.002–$0.006/min + features | **5** — < $0.001/min |
| Speed (20) | **5** — sub-second for 60 s audio | 4 | 4–5 | **5** |
| Language coverage (10) | 4–5 | **5** | 4–5 | 4–5 |
| API maturity (10) | 5 | 5 | 5 | 4 |
| **Weighted score** | **4.6** | **4.4** | **4.4** | **4.4** |
| Role | **Primary forced-alignment / STT** | Fallback; also transcribe uploads (P2) | Fallback | Cheapest fallback |

**Recommendation:** first try **provider-native word timestamps** from the TTS (ElevenLabs provides alignment; OpenAI word timestamps available) → zero marginal STT cost. If missing or low confidence, use Deepgram Nova-class on the synthesized audio (~$0.01/min). Subtitle timing tolerance ≤ 150 ms; cost is negligible per video.

---

## 7. Music, SFX & fonts licensing

| Option | Cost model | SaaS-suitable? | Notes |
|---|---|---|---|
| **Origyn-owned / commissioned catalogue** (recommended) | One-time production or revenue-share; hosted in `catalog/music` | **Yes** — clearest rights to sync into user videos and sublicense outputs | Build 20–40 tracks across moods + 30 SFX at launch; expand quarterly |
| Production-library commercial license (Artlist/Epidemic Sound/Soundstripe) | Subscription per seat; terms often restrict reselling/API distribution of raw music | **Risk** — many consumer/prosumer licenses prohibit providing the music as part of a generation service; enterprise/API licenses must be negotiated in writing | Only use with an explicit OEM/API license; verify in contract |
| AI-generated music (Suno/Udio/ElevenLabs Music) | Subscription/API; terms on commercial use and training vary | Check per provider | Only if terms allow embedding in outputs of third-party SaaS users; keep provenance metadata |
| Open-license music (CC0, Free Music Archive CC-BY) | Free with attribution | Yes with attribution (auto-added in description if CC-BY) | Smaller catalogue; quality varies |

**Recommendation:** launch with a small explicitly owned/commissioned catalogue (also usable in mock/demo), and negotiate one library OEM license only after traction. Never mix tracks from unlicensed sources; export provenance copies `licence` from the catalogue row.

**Fonts:** bundle only OFL/Apache/commercial-licensed fonts in the worker image with license files; reference by family name in ASS.

---

## 8. Summary — recommended production stack

| Layer | Primary | Fallback | Config key |
|---|---|---|---|
| LLM | Anthropic Claude Sonnet-class | OpenAI GPT flagship/mini → Google Gemini Flash | `ENGINE_MODELS.content-dna` etc. |
| Image (keyframes) | OpenAI `gpt-image` | Google Imagen → BFL Flux | `ENGINE_MODELS.ai-video-generation.image` |
| Image (turnaround) | BFL Flux Kontext or OpenAI image-edit | Google Imagen | `ENGINE_MODELS.character-consistency` |
| Video (i2v) | Google Veo Fast | Kling standard → still-motion fallback | `ENGINE_MODELS.ai-video-generation.video` |
| TTS Standard | OpenAI TTS | Google Chirp 3 HD | `ENGINE_MODELS.auto-video-editing.tts-standard` |
| TTS Premium | ElevenLabs | OpenAI TTS (downgrade with warning) | `...tts-premium` |
| Alignment/STT | TTS-native timestamps | Deepgram → char-count estimate (degraded) | `...alignment` |
| Music/SFX | Origyn-owned catalogue | Licensed OEM library (later) | `catalog/music` |
| Storage | Cloudflare R2 | S3-compatible (MinIO local) | `STORAGE_*` |
| Auth/Billing | Custom JWT + Auth.js, Stripe | Managed auth (Clerk/WorkOS), Paddle (MoR) | — |

**Selection guardrails applied to every provider:** commercial-use output license; no training on our/our users' API content; data residency options; API-level moderation; published rate limits; SLA/status page; documented model deprecation policy; and presence of a fallback candidate in the router. A provider failing any of these is not placed in production (see [08 §5.3](./08-security-billing-compliance.md)).
