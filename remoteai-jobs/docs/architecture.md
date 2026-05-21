# Architecture Overview

## Summary

RemoteAI Jobs is a full-stack freemium SaaS platform that uses AI to match remote workers with jobs. The platform is built as a polyglot monorepo: a Next.js frontend, an Express API, Python-based AI workers (Celery), PostgreSQL via Supabase, Redis via Upstash, and infrastructure managed by Terraform on GCP + Vercel.

---

## System Diagram

```
┌─────────────────────────────────────────────────────────────────────────┐
│                         USERS / CLIENTS                                 │
│         Browser (Next.js)        Recruiter Portal       Mobile (future) │
└───────────────┬─────────────────────────┬───────────────────────────────┘
                │ HTTPS (Cloudflare CDN)   │
                ▼                          ▼
┌──────────────────────┐      ┌───────────────────────┐
│   Vercel Edge (Web)  │      │  Cloud Run (API)       │
│   Next.js 15 App     │◄────►│  Express 5 + Drizzle  │
│   Tailwind + shadcn  │      │  PORT 4000             │
└──────────────────────┘      └───────────┬───────────┘
                                          │
                    ┌─────────────────────┼──────────────────────┐
                    ▼                     ▼                      ▼
           ┌──────────────┐    ┌────────────────┐    ┌────────────────────┐
           │  Supabase    │    │  Upstash Redis │    │  OpenRouter / LLM  │
           │  PostgreSQL  │    │  Task Queue    │    │  GPT-4.1 / Claude  │
           │  Auth + RLS  │    │  Session Cache │    │  Llama / DeepSeek  │
           └──────────────┘    └───────┬────────┘    └────────────────────┘
                                       │
                    ┌──────────────────┼────────────────────────┐
                    ▼                  ▼                         ▼
           ┌──────────────┐  ┌─────────────────┐  ┌───────────────────────┐
           │  Resume      │  │  Job Ingestion  │  │  Scoring + Ranking    │
           │  Processor   │  │  Worker         │  │  Worker               │
           └──────────────┘  └─────────────────┘  └───────────────────────┘
                    │                  │                         │
                    ▼                  ▼                         ▼
           ┌──────────────┐  ┌─────────────────┐  ┌───────────────────────┐
           │  Verification│  │  Chat Assistant │  │  Celery Beat          │
           │  Worker      │  │  Worker         │  │  (Scheduler)          │
           └──────────────┘  └─────────────────┘  └───────────────────────┘

                    MONITORING & OBSERVABILITY
           ┌───────────────────┐    ┌───────────────────────┐
           │  Datadog          │    │  Sentry               │
           │  Metrics / APM    │    │  Error Tracking       │
           └───────────────────┘    └───────────────────────┘
```

---

## Component Breakdown

### Frontend — `apps/web`

| Component | Technology | Purpose |
|-----------|-----------|---------|
| Framework | Next.js 15 (App Router) | SSR + ISR + Edge Functions |
| Styling | Tailwind CSS + shadcn/ui | Component library, glassmorphism design |
| Animations | Framer Motion | Page transitions, micro-interactions |
| Icons | Lucide Icons | Consistent icon system |
| Auth | Clerk / Supabase Auth | OAuth, magic links, session |
| Data Fetching | TanStack Query + SWR | Caching, optimistic updates |
| Payments UI | Stripe.js + Elements | Hosted checkout, subscription management |

**Key pages:**
- `/` — Landing page (public)
- `/dashboard` — Job feed + match scores
- `/jobs/[id]` — Job detail + apply
- `/profile` — Resume + public profile
- `/resume` — Upload + editor + health score
- `/billing` — Plan management + invoices
- `/recruiter` — Recruiter portal (gated)
- `/chat` — AI career assistant

### API — `apps/api`

| Component | Technology | Purpose |
|-----------|-----------|---------|
| Framework | Express 5 | HTTP API server |
| ORM | Drizzle ORM | Type-safe SQL, migrations |
| Database | Supabase PostgreSQL | Primary data store + Auth |
| Validation | Zod | Request/response schema validation |
| Auth | Supabase JWT / Clerk JWT | Middleware verification |
| Billing | Stripe Node SDK | Subscription + webhook handler |
| Cache | Upstash Redis (REST) | Rate limiting, session cache |
| Logging | Pino + Sentry | Structured logging, error capture |

### AI Services — `services/`

| Service | Language | Models | Purpose |
|---------|---------|--------|---------|
| `resume-processor` | Python | `all-MiniLM-L6-v2`, `text-embedding-3-small` | Parse resume, extract skills, create embeddings |
| `job-ingestion` | Python | n/a | Scrape + deduplicate job listings |
| `scoring` | Python | DeepSeek / GPT-4.1 | Rank matches, score resume-job fit |
| `verification` | Python | Mistral | Validate company data, normalize salaries |
| `chat-assistant` | Python | Llama 3.3 (free) / GPT-4.1 (pro) | Career Q&A, cover letter generation |

### Infrastructure

| Layer | Tool | Hosting |
|-------|------|---------|
| Frontend | Next.js + Vercel | Vercel Edge Network |
| API | Express + Docker | GCP Cloud Run |
| Database | PostgreSQL | Supabase |
| Cache | Redis | Upstash |
| AI | OpenRouter | OpenRouter (proxied) |
| Containers | Docker Compose | Local / GCP |
| IaC | Terraform | GCP + Datadog |
| CDN + WAF | Cloudflare | Cloudflare |
| Monitoring | Datadog + Sentry | SaaS |
| CI/CD | GitHub Actions | GitHub |

---

## Data Flow: Job Match

```
User uploads resume
        │
        ▼
resume-processor (Celery task)
  → Parse PDF/DOCX
  → Extract skills, experience, education
  → Generate embedding (text-embedding-3-small)
  → Store vector in Supabase pgvector
        │
        ▼
job-ingestion (scheduled every 15 min)
  → Fetch new listings from sources
  → Deduplicate by URL + content hash
  → Generate job embedding
  → Store in Supabase
        │
        ▼
scoring (triggered on new job OR new resume)
  → Cosine similarity: resume ↔ job embeddings (top-K)
  → LLM reranking (skill gap analysis, context match)
  → Write match score + explanation to DB
        │
        ▼
API: GET /api/jobs/matches
  → Filter by plan (5/day free, unlimited pro)
  → Return ranked list with scores + highlights
        │
        ▼
Dashboard: Job feed renders with match score badges
```

---

## Security Architecture

- **Auth**: JWTs issued by Supabase/Clerk, verified on every API request
- **RLS**: Supabase Row Level Security enforces per-user data isolation at DB level
- **Plan Enforcement**: Middleware checks subscription tier before gated endpoints
- **Secrets**: Stored in GCP Secret Manager; never in code or ENV files in production
- **Rate Limiting**: Upstash Redis sliding window per user + per IP
- **Stripe Webhooks**: Signature verification on every webhook event
- **CORS**: Allowlist of production origins only

---

## Freemium Architecture Decisions

| Decision | Rationale |
|----------|-----------|
| Cheaper models (Llama, Mistral) for free tier | Keeps marginal cost per free user near zero |
| Queue priority: Pro > Free | Free tasks run in a lower-priority Celery queue |
| Watermarked exports on free tier | Conversion lever, not a hard paywall |
| pgvector for embeddings | Avoids separate vector DB cost at MVP scale |
| ISR + edge caching for public job listings | Reduces DB load from unauthenticated traffic |
