# 10 — Cost Estimation, Unit Economics & AI Usage Optimization

Related: [01 PRD](./01-prd.md) · [06 AI Engines](./06-ai-engines.md) · [07 Jobs & Rendering](./07-jobs-rendering-exports.md) · [08 Security & Billing](./08-security-billing-compliance.md) · [09 Tech Comparisons](./09-tech-comparisons.md)

> All figures are planning estimates in USD. Provider prices are indicative (see caveat in [09](./09-tech-comparisons.md)); compute prices assume small container/VM rates (≈ $0.03–$0.06 per vCPU-hour effective). Every assumption below is parameterized in the cost model so it can be re-run with live price sheets.

---

## 1. Assumptions

| Assumption | Value | Source |
|---|---|---|
| Reference output video | 60 s vertical (9:16), 6 scenes × ~8.5 s (after scene trimming) | [06 §6.4](./06-ai-engines.md), mock script shape |
| Characters per project | 1 | — |
| Keyframe image cost (standard) | $0.05 per 1080-class portrait image (range $0.04–$0.06) | [09 §4](./09-tech-comparisons.md) |
| Keyframe image cost (premium) | $0.20 per image (range $0.17–$0.25) | [09 §4](./09-tech-comparisons.md) |
| TTS cost — Standard voice, 60 s (~900 chars) | $0.015 | [09 §6.1](./09-tech-comparisons.md) |
| TTS cost — Premium voice, 60 s (~900 chars) | $0.15 | [09 §6.1](./09-tech-comparisons.md) |
| LLM blended cost per run (Sonnet-class primary with prompt caching) | DNA $0.07 · Ideas $0.06 · Script $0.07 | [09 §3](./09-tech-comparisons.md) |
| LLM retry/regeneration buffer | +20% on LLM subtotal | Originality/schema repair, occasional user regen |
| Image retake buffer | +15% on keyframe subtotal | QA-triggered auto retakes |
| FFmpeg compute per render minute (2 vCPU container effective) | $0.02–$0.03 | Worker container cost [§4](#4-monthly-infrastructure-costs) |
| Storage/egress | R2: $0.015/GB-month, $0 egress | [09 §2](./09-tech-comparisons.md) |
| Payment processing | 2.9% + $0.30 per transaction | Stripe |
| Credit list value | **1 credit = $0.005** (200 credits = $1.00) | This document, §5 |
| Target blended gross margin | ≥ 60% (after AI COGS, compute, storage; before payment fees/infra) | [01 PRD G2](./01-prd.md) |
| Workspace COGS cap ratio | 0.45 of credit revenue (trigger for throttle/alerts) | [08 §3.4](./08-security-billing-compliance.md) |

---

## 2. Unit cost model per engine run

| Engine (job kind) | Primary cost driver | Typical COGS / run | Notes |
|---|---|---|---|
| 01 Content DNA (`analysis.dna`) | LLM input ~12k tokens (8k static system+rubric cached) + output ~3k | **$0.06–$0.10** (plan $0.07) | Single structured call; +1 repair round in worst case (~+$0.03) |
| 02 Trend Discovery (`analysis.trends`) | LLM input ~5k + output ~3.5k for 6 ideas; trend snapshot shared cache | **$0.05–$0.09** (plan $0.06) | Snapshot cache TTL 24 h shared across workspaces |
| 02 Custom topic refine | LLM small call ~1.5k in / 1k out | $0.01–$0.02 | Inline or quick job |
| 03 Character lock (`character.lock`) | — (deterministic) | $0.00 | No provider call |
| 03 Character turnaround (`character.turnaround`) | 3 reference images × $0.05 standard (or Flux Dev ~$0.025) | $0.08–$0.18 | P1 optional |
| 04 AI Director (`script.generate`) | LLM input ~7k + output ~4k; originality screen local | **$0.06–$0.10** (plan $0.07) | `script.scene` ≈ $0.015–$0.025 |
| 05 Keyframe (`production.frames`) | 1 image standard / premium | **$0.04–$0.06** / **$0.17–$0.25** | Cache hit $0 |
| 05 Scene clip (`production.clip`, i2v, 5 s) | Video provider per second (primary ~$0.15/s; fallback ~$0.075/s) | **$0.38–$0.80** (primary ~$0.75) | 8 s clip ≈ $1.20; fallback to still-motion $0 |
| 06 Voice (`edit.render` TTS portion) | Standard $0.012–$0.02/min; Premium $0.10–$0.20/min | **$0.015 / $0.15** per 60 s | Cache hit $0 (per voice+text hash) |
| 06 Alignment | TTS-native timestamps $0; else Deepgram ~$0.007/min | $0–$0.01 | Negligible |
| 06 Edit render compute (`edit.render`) | 60 s 1080p draft: ~1.5–3 min wall on 2 vCPU (zoompan/xfade/ASS) | **$0.03–$0.08** | `veryfast` preset; 6 scenes with transitions at upper bound |
| 06 Music/SFX | Owned catalogue amortized | $0.01–$0.03 | Mostly fixed license cost [§4](#4-monthly-infrastructure-costs) |
| 07 Export (`export.render`) | 720p transcode ~20–40 s: $0.01–$0.02; 1080p re-render ~1–2 min: $0.02–$0.05; 4K upscale ~4–8 min: $0.10–$0.20 | **$0.01–$0.20** | Same-aspect low-res uses fast transcode path ([07 §6.2](./07-jobs-rendering-exports.md)) |
| 07 Bundle (`export.bundle`) | ZIP of 3–6 MP4s, ~2–5 GB I/O | $0.005–$0.02 | 24 h TTL |

---

## 3. COGS per finished 60 s video (by quality tier)

Pipeline: DNA → ideas → script → 6 keyframes → edit (VO + compute) → exports. Rows are **per finished project**, including ~20% LLM buffer and ~15% keyframe retake buffer, excluding failed-job waste beyond buffers.

| Cost line | Economy (text-base, Standard VO, 720p) | Standard (still-motion, Standard VO, 3× 1080p exports) | Premium (premium keyframes, Premium VO, 3× 1080p) | Max (premium + Premium VO + 2× 5 s i2v + 4K) |
|---|---|---|---|---|
| DNA (incl. buffer) | $0.084 | $0.084 | $0.084 | $0.084 |
| Trend ideas (incl. buffer) | $0.072 | $0.072 | $0.072 | $0.072 |
| Script (incl. buffer) | $0.084 | $0.084 | $0.084 | $0.084 |
| Character lock | $0 | $0 | $0 | $0 |
| Keyframes (6 × unit × 1.15) | 6 × $0.05 × 1.15 = $0.345 | $0.345 | 6 × $0.20 × 1.15 = $1.380 | $1.380 |
| Scene clips i2v | — | — | — | 2 × $0.75 × 1.15 = $1.725 |
| Voiceover (6 scenes, ~60 s total) | $0.09 (Standard) | $0.09 (Standard) | $0.90 (Premium) | $0.90 (Premium) |
| Alignment | $0.00 | $0.01 (fallback allowance) | $0.00 | $0.00 |
| Edit compute | $0.05 | $0.06 | $0.06 | $0.06 |
| Exports | 1 × 720p $0.015 | 3 × 1080p $0.09 | 3 × 1080p $0.09 | 4K $0.15 + 2 × 1080p $0.06 |
| Storage (life-of-export, amortized) | $0.01 | $0.01 | $0.02 | $0.04 |
| Music/SFX amortized | $0.01 | 0.02 | $0.02 | $0.02 |
| **Total COGS** | **≈ $0.76** | **≈ $0.80** | **≈ $2.62** | **≈ $4.42** |
| **Credits charged** (§5) | 353 | 413 | 1,085 | 1,620 |
| **List credit revenue** | $1.77 | $2.07 | $5.43 | $8.10 |
| **Gross margin (before payment fees)** | **57%** | **61%** | **52%** | **45%** (≈ 62% if clips land on Kling fallback) |

**Reading of the results**

- The **hybrid `still_motion` pipeline is the core cost control**: keyframes + TTS + compute are ~10× cheaper than all-i2v (6 clips ≈ $4.50–$10.00 COGS on primary providers), which is why AI video is an opt-in augmentation for hook/climax scenes on Creator/Studio plans only.
- **Persona mix assumption for planning:** 55% Standard, 20% Economy/Free outputs, 15% Premium, 10% Max → blended COGS ≈ **$1.35 per exported video** (inside the PRD target of $1.50–$6.00 once payment/infra allocation and failed-job buffer of ~15% are included: effective ≈ $1.60–$1.80).
- **Premium voice and i2v are the two margin-dilutive items** — they are priced near cost-plus and gated by plan; the COGS cap protects blended margin.
- **Failed-job waste:** provider errors after retries are absorbed; the 10–15% buffer in retake/LLM allowances covers typical failure rates at steady state. If failure rate > 5%, the waste shows in `engine_runs.status='error'` and is reviewed weekly.

---

## 4. Monthly infrastructure costs

### 4.1 Fixed + baseline variable (MVP: ~50–150 active workspaces, ≤ 1,000 videos/month)

| Item | Provider / spec | Monthly cost |
|---|---|---|
| Web hosting | Vercel Pro (1 seat) | $20 |
| API containers | Fly.io / Railway, 2 × shared 1 vCPU / 1 GB + autoscale | $15–$30 |
| Worker containers (render/export) | 2 × 2 vCPU / 4 GB always-on + burst to 4 (`performance` class) | $70–$140 |
| Worker containers (research/content, IO-bound) | 1–2 × shared 1 vCPU / 1 GB (or same pool) | $10–$25 |
| PostgreSQL | Neon Launch (or Supabase Pro) | $19–$25 |
| Redis | Upstash pay-as-you-go (BullMQ + cache + SSE pub/sub) | $10–$25 |
| Object storage (R2) | ~100 GB stored ($1.50) + class A/B ops (~$2–$5); egress $0 | $4–$8 |
| CDN / WAF | Cloudflare free/pro | $0–$20 |
| Error tracking | Sentry Team | $26 |
| Observability | Grafana Cloud free/starter or Axiom | $0–$30 |
| Email | Resend (≤ 50k/mo) | $0–$20 |
| Music/SFX catalogue | Owned/commissioned (amortized) or OEM license | $50–$200 (amortized) |
| Domain, SSL, misc | — | $10 |
| **Fixed subtotal** | | **≈ $235–$560 / mo** (plan ≈ $350) |
| AI variable (COGS, pass-through of §3) | blended $1.35–$1.80 per exported video | $1,350–$1,800 at 1,000 videos/mo |
| Stripe fees | 2.9% + $0.30 of revenue | variable |
| **Total at 1,000 videos/mo** | | **≈ $1,700–$2,400 / mo** against ~$5,000–$5,500 credit revenue (≈ 150–170 paying workspaces at blended ~$35 ARPU) → contribution after infra ≈ 55–62% |

### 4.2 Scaling path (order-of-magnitude)

| Scale | Key cost changes | Approx. monthly infra (excl. AI COGS) |
|---|---|---|
| 150 workspaces / 1k videos | MVP stack above | $350–$500 |
| 1,000 workspaces / 10k videos | Workers 8–16 vCPU steady + burst; DB $100–$250; Redis $80–$200; observability $150–$300; CDN; catalogue | $1,200–$2,200 |
| 5,000 workspaces / 60k videos | AWS ECS Fargate autoscaled worker pools (queue-depth), RDS Multi-AZ, ElastiCache, CloudFront; dedicated observability; support tooling | $5,000–$9,000 |
| 20,000 workspaces / 300k videos | Reserved compute + spot mix, GPU pool optional for upscale/self-hosted models, S3/R2 tiering, multi-region read replicas | $18,000–$35,000 |

AI COGS scales roughly linearly with exported videos (with cache hits and quality-mix optimizations reducing it 15–30% at maturity). Storage grows ~60–100 MB per exported video retained per plan retention window; R2 at $0.015/GB-month makes storage a minor line until multi-TB scale.

---

## 5. Plans, credits & pricing

### 5.1 Credit price list (Σ credits per operation; 1 credit = $0.005 list value)

| Operation | Credits | List value | Typical COGS | Margin | Notes |
|---|---|---|---|---|---|
| Content DNA analysis | 40 | $0.20 | $0.07–$0.10 | 50–65% | First analysis of a URL |
| Trend ideas batch (3–6 ideas) | 35 | $0.175 | $0.06–$0.09 | 49–66% | Regenerate ideas without re-analysis |
| Custom topic refine | 10 | $0.05 | $0.01–$0.02 | 60–80% | — |
| Character lock | 0 | — | $0 | — | Free, deterministic |
| Character turnaround reference sheet (3 angles) | 120 | $0.60 | $0.10–$0.18 | 70–83% | P1; optional |
| Script + storyboard (≤ 10 scenes) | 40 | $0.20 | $0.07–$0.10 | 50–65% | — |
| Regenerate single scene | 20 | $0.10 | $0.015–$0.025 | 75–85% | — |
| Keyframe — standard | 25 | $0.125 | $0.05 | 60% | Auto-retake on QA failure included once |
| Keyframe — premium | 90 | $0.45 | $0.20 | 56% | Higher-quality image model |
| Scene clip i2v — 5 s (720p/1080p) | 240 | $1.20 | $0.75 (primary) / $0.375 (fallback) | 38% / 69% | Creator+ only; capped per plan; 8 s clip ≈ 360 credits |
| Edit base (timeline + FFmpeg draft, 60 s) | 25 | $0.125 | $0.03–$0.08 | 36–76% | Includes one draft re-render on failure; settings change = new render (voice cached) |
| Voice — Standard (per 60 s scene block / video) | 8 | $0.04 | $0.015 | 62% | OpenAI TTS / Chirp; cached text free |
| Voice — Premium (per 60 s video) | 55 | $0.275 | $0.15 | 45% | ElevenLabs; cloned voices |
| Music/SFX licence surcharge | 0 | — | amortized | — | Included in edit base |
| Export 720p | 15 | $0.075 | $0.015 | 80% | Free plan max |
| Export 1080p | 25 | $0.125 | $0.03 | 76% | Default paid export |
| Export 4K (upscaled flagged) | 80 | $0.40 | $0.10–$0.20 | 50–75% | Studio plan only |
| Export bundle ZIP | 10 | $0.05 | $0.005–$0.02 | 60–90% | Bundle expires in 24 h |

*Cache hits (identical DNA URL+metadata within 24 h, identical keyframe scene hash, identical voice text, identical export source+profile) cost **0 credits** and 0 COGS. Destructive edits invalidate caches per [02 §4](./02-workflows.md).*

**Worked example — Standard 60 s video (6 scenes, 3 × 1080p exports):**
`40 (DNA) + 35 (ideas) + 40 (script) + 6×25 (keyframes) + 25 (edit base) + 8 (Standard VO) + 3×25 (exports) = 413 credits` → **≈ 415 credits ($2.07 list)**; COGS ≈ **$0.80**; margin ≈ **61%**.

### 5.2 Plan catalogue (`plans` table seed)

| | **Free** | **Starter** | **Creator** | **Studio** |
|---|---|---|---|---|
| Price (monthly / annual) | $0 | **$19 / $190** | **$49 / $490** | **$149 / $1,490** |
| Included credits / month | 100 (trial allowance) | 3,800 | 9,800 | 29,800 |
| ≈ Standard 60 s videos / month | 0–1 (analysis only) | ~9 | ~23 | ~70 (or ~18 Max-tier) |
| Credit rollover | none | none | none | up to 1× monthly grant, 1 cycle |
| Top-up packs | — | $10 = 2,000 credits; $25 = 5,250; $50 = 11,000 | same | same |
| Max concurrent jobs | 1 | 2 | 4 | 8 |
| Max export resolution | 720p | 1080p | 1080p | 1080p + 4K (upscaled flagged) |
| Watermark on exports | Yes | Yes | **No** | No |
| AI video (i2v) clips | — | — | ✔ (up to 2 × 5 s clips per video) | ✔ (up to 6 clips, priority queue) |
| Premium voices | — | Pay-per-use credits | Included credits, pay-per-use beyond | Included credits, priority |
| Character library size | 1 | 10 | 20 | Unlimited (fair use 200) |
| Storage included | 1 GB | 25 GB | 100 GB | 500 GB |
| Export retention | 7 days | 30 days | 90 days | 365 days |
| Seats | 1 | 2 | 5 | 15 |
| Support | Help center | Email (48 h) | Email (24 h) | Priority email + onboarding call |
| Target COGS at full credit utilization | ≈ $0.20–$0.30 (Free) | ≤ $7.50 (≈ 39% of $19) | ≤ $21 (≈ 43% of $49) | ≤ $75–$85 (≈ 50–57% of $149) |

**Unit-economics check (plan-level, before payment fees and infra):**

| Plan | Revenue | Mix assumption (credits used) | COGS | Gross margin | − Stripe (2.9%+$0.30) | − Infra allocation (~$2–4/workspace) | Contribution |
|---|---|---|---|---|---|---|---|
| Starter $19 | $19.00 | 100% Standard (3,800 cr ≈ 9.2 videos) | ~$7.40 | 61% | $0.85 | $2.50 | **≈ $8.25 (43%)** |
| Creator $49 | $49.00 | 60% Standard / 40% Premium mix | ~$19–$22 | 55–61% | $1.72 | $3.00 | **≈ $24–$26 (50–53%)** |
| Studio $149 | $149.00 | 50% Premium / 30% Standard / 20% Max | ~$55–$68 | 54–63% | $4.62 | $5.00 | **≈ $72–$84 (48–56%)** |
| Top-up $10 | $10.00 | 2,000 cr at blended COGS | ~$3.60 | 64% | $0.59 | — | **≈ $5.80 (58%)** |

**Break-even:** with fixed operating cost ≈ $2,500/month (infra + tools + minimal support, excluding salaries), contribution per paying workspace ≈ $15–$30 → **~110–140 paying workspaces** to cover fixed operating cost. At 250 paying workspaces (blended ARPU ≈ $38, revenue ≈ $9,500/mo; COGS ≈ $3,800; Stripe ≈ $390; infra ≈ $1,300) the product is contribution-positive by ≈ $4,000/month. Salaried team costs are a separate investment decision.

---

## 6. AI usage optimization strategies

| # | Strategy | Mechanism | Expected saving |
|---|---|---|---|
| O1 | **Hybrid scene pipeline (`still_motion` default)** | Keyframe + FFmpeg Ken Burns zoompan/transitions instead of generated video for every scene; i2v opt-in on hook/climax only | 70–90% vs all-i2v ($4.50–$10 → $0.30–$0.45 per video for visuals) |
| O2 | **Provider prompt caching** | Static system prompts/rubrics marked cacheable on Anthropic/OpenAI/Gemini; per-run input cost for ~8k cached tokens drops 50–90% | 40–60% of LLM input cost |
| O3 | **Content-addressed caches** | DNA per (normalized URL + metadata hash) 24 h; scene keyframe per (content hash + style + refs + quality); voice per (voice + text + rate); export per (timeline hash + profile) | Repeat/re-render/export flows drop to near-zero marginal COGS; user pays 0 credits on hits |
| O4 | **Single-call structured output** | One LLM call per engine run with strict JSON schema; repair round only on validation failure (not default multi-pass) | Avoids 2–3× token spend from multi-step agents |
| O5 | **Scene-level regeneration** | `script.scene` regenerates only the edited scene instead of the whole script | ~$0.02 vs $0.07 per edit |
| O6 | **Standard voice default** | OpenAI TTS (~$0.015/video) as default; ElevenLabs as premium add-on | 90% on voice line for majority of users |
| O7 | **Quality tiers for images** | Standard ($0.05) default; premium ($0.20) opt-in; draft-quality tier ($0.02) for early previews/ideas thumbnails | 60–75% vs always-premium |
| O8 | **Image generation resolution discipline** | Generate at 1024–1536-class and compose to 1080-class with sharp/FFmpeg rather than paying for oversized outputs; 4K strictly FFmpeg upscale | Avoids 2–4× token cost of high-res image calls |
| O9 | **Bounded retakes & retries** | One free auto-retake inside keyframe on QA failure; extra retakes charged; fallback chains prefer cheaper candidate when circuit opens; retry budgets per job | Caps expected waste at ~10–15% |
| O10 | **Batch APIs for non-interactive work** | Nightly trend refresh, eval suites, weekly DNA/idea enrichments via providers' batch endpoints (typically 50% discount) | 50% on background LLM work |
| O11 | **Output token caps & input trimming** | Metadata trimming (only permitted fields), max output tokens per schema field documented, scene count 4–6 default (max 10) | 15–25% token reduction |
| O12 | **Cheap-model routing for low-risk tasks** | Custom topic refinement, title/description metadata (`platform_meta` suggestions), summarization use small/Flash/mini models; high-stakes DNA/script stay on primary | 60–80% on those calls |
| O13 | **Export render path selection** | Transcode-from-draft for same-aspect ≤ source; re-render only when aspect/captions change; export 720p from draft scale filter | 30–60% export CPU time |
| O14 | **Lifecycle & storage hygiene** | Temp files in `/tmp` removed on job end; superseded drafts purged at 7 days; export retention by plan; E2E-encoded ZIP not stored (bundle 24 h) | Keeps storage < 2–4% of COGS |
| O15 | **Free-tier guardrails** | 100 credits/mo, watermark, 720p, no i2v, 1 concurrent job, verified email + device fingerprint | Caps free COGS ≈ $0.20–$0.30/workspace/mo |
| O16 | **Adaptive routing on price/health** | Model registry holds per-candidate cost and health; monthly price review; auto-pause expensive candidate when spend cap approached | Hedges provider price changes; protects COGS cap |

---

## 7. Cost tracking, budgets & governance

| Control | Implementation |
|---|---|
| Per-run cost | `engine_runs` records provider/model/tokens or units/cost_usd/latency/cache_hit; provider adapters map usage to a single `cost_usd` using a price table in config (`PROVIDER_PRICES`, versioned by effective date) |
| Per-video cost | `GET /api/v1/usage/projects/:id` aggregates `engine_runs` by project → engine breakdown, cache hits, retries, total COGS vs credits charged, margin % |
| Workspace usage | `GET /api/v1/usage?groupBy=engine\|project\|day`; nightly `usage_daily` rollup; credit balance and burn-rate forecast ("at current pace, credits run out in N days") |
| Dashboards (admin) | Daily provider spend vs cap, COGS/credit revenue ratio (target ≤ 0.40, cap 0.45), margin by plan/tier, failure waste (`status='error'` cost), cache hit ratio by engine, p50/p95 latency by engine |
| Alerts | Spend ≥ 80% / 100% of daily provider cap; COGS ratio > 0.45 for a workspace (auto-throttle AI video + notify); failure waste > 5% of daily COGS; cache hit ratio drop > 20 pts week-over-week; provider unit price drift > 10% (config review) |
| Budgets & kill-switches | Per-provider daily spend caps; per-workspace concurrency; feature flags `ai_video`, `upscale_4k`, `premium_images` can be disabled globally or per workspace within seconds; circuit breaker removes a failing/expensive provider automatically |
| Pricing review cadence | Monthly: re-verify provider price sheet, recompute §2–§3, adjust `PROVIDER_PRICES` + credit price list (versioned, in-app changelog); evaluate cache hit ratios and quality-tier mix against margin targets |
| Forecasting | Plan-level COGS forecast at full credit utilization (§5.2) checked against margin target; if a plan's projected margin < 50%, adjust credit prices or grant size before launch of that plan |
| Cost-aware evals | Eval runs record cost & latency alongside quality; prompt/model changes that raise quality < threshold at > 30% higher cost are rejected (see [11 §5](./11-roadmap-testing-deployment.md)) |
