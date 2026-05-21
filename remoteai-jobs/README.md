# RemoteAI Jobs

[![CI](https://github.com/remoteaijobs/remoteai-jobs/actions/workflows/ci.yml/badge.svg)](https://github.com/remoteaijobs/remoteai-jobs/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE.md)
[![GitHub release](https://img.shields.io/github/v/release/remoteaijobs/remoteai-jobs?sort=semver)](https://github.com/remoteaijobs/remoteai-jobs/releases)
[![Discord](https://img.shields.io/discord/XXXXXXXXX?label=Discord&logo=discord)](https://discord.gg/remoteaijobs)
[![Open Collective](https://img.shields.io/opencollective/all/remoteai-jobs?label=Supporters)](https://opencollective.com/remoteai-jobs)

**AI-powered remote job matching platform.** Upload your resume, get semantically ranked matches from 24,000+ verified remote roles, generate AI cover letters, simulate interviews, and auto-apply — all from one platform.

> **Live:** [remoteaijobs.com](https://remoteaijobs.com) · **Docs:** [docs.remoteaijobs.com](https://docs.remoteaijobs.com) · **Discord:** [discord.gg/remoteaijobs](https://discord.gg/remoteaijobs)

---

## Table of Contents

1. [Architecture](#1-architecture)
2. [API Reference](#2-api-reference)
3. [Usage Guide](#3-usage-guide)
4. [Full Documentation](#4-full-documentation)
5. [Community](#5-community)
6. [License](#6-license)
7. [Security](#7-security)
8. [Changelog](#8-changelog)
9. [Roadmap](#9-roadmap)
10. [Badges](#10-badges)
11. [Funding & Sponsorship](#11-funding--sponsorship)
12. [Issue & PR Templates](#12-issue--pr-templates)
13. [Codeowners](#13-codeowners)
14. [Release Notes](#14-release-notes)
15. [Freemium SaaS Model](#15-freemium-saas-model)
16. [Getting Started](#16-getting-started)
17. [Project Structure](#17-project-structure)
18. [Stack](#18-stack)
19. [AI Services](#19-ai-services)
20. [Infrastructure & DevOps](#20-infrastructure--devops)
21. [Contributing](#21-contributing)
22. [Support](#22-support)

---

## 1. Architecture

RemoteAI Jobs is a polyglot monorepo:

```
Browser (Next.js + Vercel Edge)
        │
        ▼
API (Express 5 + Cloud Run, autoscales 1–20)
        │
   ┌────┴────┬──────────────┐
   ▼         ▼              ▼
Supabase   Upstash      OpenRouter
PostgreSQL  Redis        LLM Gateway
(pgvector)  (queues)     (GPT-4.1 / Claude / Llama)
                │
   ┌────────────┴──────────────────┐
   ▼            ▼         ▼        ▼
Resume      Job       Scoring  Chat
Processor   Ingestion Worker  Assistant
(Celery)    (Celery)  (Celery) (FastAPI)
```

**Full diagram:** [`docs/architecture.md`](docs/architecture.md) · [`docs/diagram.png`](docs/diagram.png)

**Key decisions:**
- **pgvector** for embeddings — avoids a separate vector DB at MVP scale
- **Celery + Upstash Redis** for async workers — job ingestion runs every 15 min
- **Plan-tiered queues** — Pro tasks run at 10× priority over Free tasks
- **OpenRouter** as LLM gateway — swap models without code changes
- **Free tier uses Llama/Mistral** — keeps marginal cost per free user near zero

---

## 2. API Reference

Base URL: `https://api.remoteaijobs.com` (production) | `http://localhost:4000` (local)

### Core Endpoints

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| `GET` | `/health` | — | Health check + dependency status |
| `POST` | `/api/auth/signup` | — | Create account |
| `POST` | `/api/auth/login` | — | Authenticate, get JWT |
| `GET` | `/api/jobs` | — | List/search jobs (query params: `q`, `remote`, `category`, `salary_min`, `limit`, `offset`) |
| `GET` | `/api/jobs/:id` | — | Job detail |
| `GET` | `/api/jobs/matches` | ✅ | AI-ranked matches for authenticated user |
| `POST` | `/api/resume/upload` | ✅ | Upload resume (PDF/DOCX, max 5MB) |
| `GET` | `/api/resume/:id` | ✅ | Parsed resume data + health score |
| `GET` | `/api/billing/plans` | — | Available plans + pricing |
| `POST` | `/api/billing/checkout` | ✅ | Create Stripe checkout session |
| `POST` | `/api/billing/portal` | ✅ | Stripe Customer Portal session |
| `POST` | `/api/billing/webhook` | — | Stripe webhook receiver |
| `POST` | `/api/chat` | ✅ | AI career assistant (streaming SSE) |
| `GET` | `/api/profile/:username` | — | Public candidate profile |

**Full reference:** [`docs/api_reference.md`](docs/api_reference.md)

---

## 3. Usage Guide

### Quick Start

1. **Sign up** at [remoteaijobs.com/signup](https://remoteaijobs.com/signup) — free, no credit card needed
2. **Upload your resume** (PDF or DOCX) — AI analysis takes ~30 seconds
3. **View your AI matches** in the dashboard — scored and ranked by fit
4. **Chat with the AI** — cover letters, interview prep, salary negotiation

**Free tier includes:** 5 AI matches/day · 1 resume · 10 AI chat messages/day · email alerts · public profile

**Full guide:** [`docs/usage.md`](docs/usage.md)

---

## 4. Full Documentation

| Document | Description |
|----------|-------------|
| [`docs/architecture.md`](docs/architecture.md) | System architecture, component breakdown, data flows |
| [`docs/api_reference.md`](docs/api_reference.md) | Complete API endpoints with request/response examples |
| [`docs/usage.md`](docs/usage.md) | User guide — getting started, plan features, FAQ |
| [`docs/diagram.png`](docs/diagram.png) | Visual architecture diagram |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | How to contribute code, issues, and docs |
| [`SECURITY.md`](SECURITY.md) | Vulnerability disclosure policy |
| [`CHANGELOG.md`](CHANGELOG.md) | Version history |
| [`ROADMAP.md`](ROADMAP.md) | Planned milestones and features |

Online docs: [docs.remoteaijobs.com](https://docs.remoteaijobs.com)

---

## 5. Community

| Channel | Link |
|---------|------|
| Discord | [discord.gg/remoteaijobs](https://discord.gg/remoteaijobs) |
| GitHub Discussions | [Discussions](https://github.com/remoteaijobs/remoteai-jobs/discussions) |
| Twitter/X | [@RemoteAIJobs](https://twitter.com/RemoteAIJobs) |
| Bug Reports | [Issue template](.github/ISSUE_TEMPLATE/bug_report.md) |
| Feature Requests | [Issue template](.github/ISSUE_TEMPLATE/feature_request.md) |
| Stack Overflow | Tag: `remoteai-jobs` |

We welcome contributions of all kinds. See [CONTRIBUTING.md](CONTRIBUTING.md) and our [Code of Conduct](CODE_OF_CONDUCT.md).

---

## 6. License

This project is licensed under the **MIT License** — see [`LICENSE.md`](LICENSE.md) for full text.

The hosted cloud service at remoteaijobs.com and enterprise/white-label modules require a separate commercial license. Contact [legal@remoteaijobs.com](mailto:legal@remoteaijobs.com).

---

## 7. Security

**Do not open public GitHub issues for security vulnerabilities.**

Report via:
- [GitHub Private Security Advisories](https://github.com/remoteaijobs/remoteai-jobs/security/advisories/new)
- Email (PGP): **security@remoteaijobs.com**

Response SLA: Critical → 24h / High → 48h / Medium → 5 business days.

Full policy: [`SECURITY.md`](SECURITY.md)

---

## 8. Changelog

See [`CHANGELOG.md`](CHANGELOG.md) for the full version history following [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) format.

**Latest: v1.0.0** — Platform launch with AI matching, freemium billing, Stripe, Supabase Auth, Docker, CI/CD, Terraform monitoring.

---

## 9. Roadmap

| Quarter | Milestone |
|---------|-----------|
| Q4 2025 | Auto-apply workflows, Interview Simulator, ATS Score, Salary Predictor |
| Q1 2026 | Portfolio Generator, AI Career Coach, Browser Extension, Mobile App |
| Q2 2026 | Enterprise SSO, White-Label, Custom AI Fine-Tuning, Audit Logging |

Full roadmap with status: [`ROADMAP.md`](ROADMAP.md)

Vote on features via GitHub 👍 reactions or [open a discussion](https://github.com/remoteaijobs/remoteai-jobs/discussions).

---

## 10. Badges

Full badge collection for forks and derivatives: [`README.badges.md`](README.badges.md)

[![CI](https://github.com/remoteaijobs/remoteai-jobs/actions/workflows/ci.yml/badge.svg)](https://github.com/remoteaijobs/remoteai-jobs/actions/workflows/ci.yml)
[![codecov](https://codecov.io/gh/remoteaijobs/remoteai-jobs/branch/main/graph/badge.svg)](https://codecov.io/gh/remoteaijobs/remoteai-jobs)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE.md)
[![Next.js](https://img.shields.io/badge/Next.js-15-black?logo=nextdotjs)](https://nextjs.org)
[![Python](https://img.shields.io/badge/Python-3.12-blue?logo=python)](https://python.org)
[![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker)](https://docker.com)
[![Terraform](https://img.shields.io/badge/Terraform-IaC-7B42BC?logo=terraform)](https://terraform.io)
[![Stripe](https://img.shields.io/badge/Stripe-Billing-635BFF?logo=stripe)](https://stripe.com)

---

## 11. Funding & Sponsorship

RemoteAI Jobs is open-core and community-funded. Sponsors get their logo in this README, priority feature requests, and public recognition.

| Tier | Amount | Benefits |
|------|--------|---------|
| Coffee | $5/mo | Name in CONTRIBUTORS |
| Supporter | $25/mo | Logo in README (sm) |
| Partner | $100/mo | Logo in README (lg) + Discord badge |
| Enterprise | Custom | Case study + dedicated support |

**Sponsor us:**
- [GitHub Sponsors](https://github.com/sponsors/remoteaijobs)
- [Open Collective](https://opencollective.com/remoteai-jobs)
- [Ko-fi](https://ko-fi.com/remoteaijobs)
- [Patreon](https://patreon.com/remoteaijobs)

Configuration: [`.github/FUNDING.yml`](.github/FUNDING.yml)

---

## 12. Issue & PR Templates

| Template | File |
|----------|------|
| Bug Report | [`.github/ISSUE_TEMPLATE/bug_report.md`](.github/ISSUE_TEMPLATE/bug_report.md) |
| Feature Request | [`.github/ISSUE_TEMPLATE/feature_request.md`](.github/ISSUE_TEMPLATE/feature_request.md) |
| Pull Request | [`.github/PULL_REQUEST_TEMPLATE.md`](.github/PULL_REQUEST_TEMPLATE.md) |

---

## 13. Codeowners

Code ownership is defined in [`.github/CODEOWNERS`](.github/CODEOWNERS).

| Path | Owner(s) |
|------|---------|
| `*` | `@remoteaijobs/core-team` |
| `/infra/` | `@remoteaijobs/devops` |
| `/apps/web/` | `@remoteaijobs/frontend` |
| `/apps/api/` | `@remoteaijobs/backend` |
| `/services/` | `@remoteaijobs/ai-team` |
| `/SECURITY.md` | `@remoteaijobs/security` |

---

## 14. Release Notes

Release notes template: [`RELEASE.md`](RELEASE.md)

Releases follow [Semantic Versioning](https://semver.org/). Each GitHub Release includes:
- Highlights (user-facing)
- Breaking changes + migration guide
- Upgrade instructions
- Contributor credits
- Full diff link

Create a release: `make release VERSION=x.y.z`

---

## 15. Freemium SaaS Model

### Plans

| Feature | Free | Starter $9/mo | Pro $29/mo | Teams $99/mo | Enterprise |
|---------|------|--------------|------------|-------------|------------|
| AI Job Matches | 5/day | 50/day | Unlimited | Unlimited | Unlimited |
| Resume Upload | 1 | 1 | 5 | 10 | Unlimited |
| AI Chat | 10 msg/day | 50/day | Unlimited | Unlimited | Unlimited |
| Cover Letters | — | 10/mo | Unlimited | Unlimited | Unlimited |
| Auto-Apply | — | — | ✅ | ✅ | ✅ |
| Interview Simulator | — | — | ✅ | ✅ | ✅ |
| ATS Score | — | ✅ | ✅ | ✅ | ✅ |
| Salary Predictions | — | — | ✅ | ✅ | ✅ |
| Recruiter Analytics | — | — | — | ✅ | ✅ |
| SSO | — | — | — | — | ✅ |
| AI Model | Llama 3.3 / DeepSeek | Mistral | GPT-4.1 | GPT-4.1 | Custom |
| Queue Priority | Low | Normal | High | High | Dedicated |
| Export Watermark | Yes | No | No | No | No |
| Analytics | Basic | Basic | Advanced | Advanced | BI Export |

### Authentication

- **Supabase Auth** (default): email/password, magic links, Google/GitHub OAuth, row-level security
- **Clerk** (optional): drop-in replacement for enterprise SSO, SAML, and advanced session management
- **RBAC**: user · recruiter · admin · enterprise — enforced at DB (RLS) and API middleware levels

### Billing

Powered by **Stripe**:
- Monthly and annual subscriptions (annual saves 20%)
- 14-day free trial on all paid plans (no credit card required)
- Proration on plan upgrades/downgrades
- Team billing (seats model for Teams plan)
- Coupon codes, referral credits
- Invoice PDF downloads via Stripe Customer Portal
- Webhook-driven plan synchronization (checkout.session.completed, subscription.deleted, payment_failed)

### Design Principles

- **Dark mode first** — zinc-950 base, violet accent system
- **Glassmorphism** — frosted glass cards with soft depth
- **Soft shadows + ambient glow** — violet glow on interactive elements
- **Minimal, AI-centered UX** — match scores, health indicators, AI explanation cards
- **Smooth animations** — Framer Motion page transitions and staggered list entrances
- **No emoji in UI** — clean, professional presentation

### Infrastructure Stack

| Layer | Tool | Purpose |
|-------|------|---------|
| Frontend | Next.js 15 + Vercel | SSR/ISR, Edge Functions, global CDN |
| API | Express 5 + GCP Cloud Run | Autoscaling 1–20 instances |
| Database | Supabase PostgreSQL + pgvector | Primary store + vector search |
| Cache/Queue | Upstash Redis | Task queues, rate limiting, sessions |
| AI Gateway | OpenRouter | Unified LLM access (GPT-4.1, Claude, Llama) |
| Monitoring | Datadog + Sentry | Metrics, APM, error tracking |
| CI/CD | GitHub Actions | Lint, test, build, deploy |
| IaC | Terraform | Cloud Run, Datadog, GCP Secrets |
| CDN/WAF | Cloudflare | DDoS protection, edge caching |
| Containers | Docker + Compose | Local dev + worker deployment |

### Cost Model

| Stage | Monthly Cost | Notes |
|-------|-------------|-------|
| MVP | ~$0 | Supabase free, Vercel hobby, OpenRouter free credits |
| Growth (1k–5k users) | $50–$300 | Supabase Pro, Cloud Run minimal, Upstash pay-as-you-go |
| Scale (10k+ users) | Monetized by premium | Premium revenue covers infra; free tier cost is capped by model selection |

### Business Model

| Tier | Target | Revenue Driver |
|------|--------|---------------|
| Free | Acquisition | Viral growth, community |
| Pro | Job seekers | Primary B2C revenue |
| Recruiter/Teams | Hiring managers | High-value B2B revenue |
| Enterprise | Staffing agencies | Custom deals, white-label |

---

## 16. Getting Started

### Prerequisites

- Node.js ≥ 22, pnpm ≥ 9
- Python ≥ 3.12
- Docker + Docker Compose
- A [Supabase](https://supabase.com) project (free tier works)
- An [OpenRouter](https://openrouter.ai) API key (free tier available)

### Local Development

```bash
# 1. Clone
git clone https://github.com/remoteaijobs/remoteai-jobs.git
cd remoteai-jobs

# 2. Configure environment
cp .env.example .env
# Edit .env — minimum required:
#   SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, OPENROUTER_API_KEY, REDIS_URL

# 3. Install dependencies
make install

# 4. Start Redis
docker compose up redis -d

# 5. Start all services (web + API + worker)
make dev

# ── or run individually ──
make dev-web      # Next.js on :3000
make dev-api      # Express on :4000
```

App available at:
- Web: http://localhost:3000
- API: http://localhost:4000
- Flower (queue monitor): http://localhost:5555

### Production Deploy

```bash
# Full pipeline (requires all env vars set in CI)
make deploy

# Or step by step:
make test          # Run all tests
make docker-build  # Build images
make infra         # Apply Terraform
make deploy-web    # Deploy to Vercel
make deploy-api    # Deploy to Cloud Run
```

Or simply run: `python main.py pipeline`

---

## 17. Project Structure

```
remoteai-jobs/
├── main.py                    # Autonomous orchestration script
├── requirements.txt           # Python dependencies
├── .env.example               # Environment variable template
├── Dockerfile                 # Multi-stage build (web + api + worker)
├── docker-compose.yml         # Local orchestration
├── Makefile                   # Developer commands
│
├── apps/
│   ├── web/                   # Next.js 15 frontend
│   │   └── src/app/           # App Router pages
│   └── api/                   # Express 5 backend
│       └── src/
│           ├── routes/        # jobs, resume, billing, chat, profile
│           └── middleware/    # auth, rateLimit, planLimit, errorHandler
│
├── services/                  # Python Celery workers
│   ├── celery_app.py          # Queue config + Beat schedule
│   ├── resume-processor/      # PDF/DOCX parse + embed
│   ├── job-ingestion/         # Multi-source scraper
│   ├── scoring/               # Match scoring + LLM rerank
│   ├── verification/          # Company + remote validation
│   └── chat-assistant/        # FastAPI streaming chat
│
├── infra/
│   ├── monitoring.tf          # Datadog monitors + dashboard
│   └── autoscaling.tf         # Cloud Run + GCP Secrets
│
├── tests/
│   ├── conftest.py            # Shared fixtures
│   ├── unit/                  # Fast unit tests (no external deps)
│   ├── api/                   # API integration tests
│   └── e2e/                   # Playwright end-to-end tests
│
├── docs/
│   ├── architecture.md        # System architecture overview
│   ├── api_reference.md       # Complete API docs
│   ├── usage.md               # User guide
│   └── diagram.png            # Architecture diagram
│
└── .github/
    ├── workflows/ci.yml       # GitHub Actions pipeline
    ├── FUNDING.yml            # Sponsorship config
    ├── CODEOWNERS             # Code ownership
    ├── PULL_REQUEST_TEMPLATE.md
    └── ISSUE_TEMPLATE/
        ├── bug_report.md
        └── feature_request.md
```

---

## 18. Stack

### Frontend (`apps/web`)

| Technology | Version | Purpose |
|-----------|---------|---------|
| Next.js | 15 | App Router, SSR/ISR, Edge Functions |
| TypeScript | 5.x | Type safety |
| Tailwind CSS | 3.x | Utility-first styling |
| shadcn/ui | Latest | Accessible component primitives |
| Framer Motion | 11 | Animations and page transitions |
| Lucide Icons | 0.454 | Icon system |
| TanStack Query | 5 | Server state, caching, optimistic updates |
| Clerk | 6 | Authentication (OAuth, magic links, SSO) |
| Stripe.js | 4 | Payment UI |

### Backend (`apps/api`)

| Technology | Version | Purpose |
|-----------|---------|---------|
| Express | 5 | HTTP API framework |
| TypeScript | 5.x | Type safety |
| Drizzle ORM | Latest | Type-safe SQL, migrations |
| Supabase | 2.x | Auth + PostgreSQL client |
| Stripe | 17 | Billing SDK |
| Zod | 3.x | Request/response validation |
| Pino | 10 | Structured logging |
| Sentry | 8 | Error tracking |

### AI Workers (`services/`)

| Technology | Version | Purpose |
|-----------|---------|---------|
| Python | 3.12 | Worker runtime |
| Celery | 5.4 | Distributed task queue |
| FastAPI | 0.115 | Chat assistant HTTP server |
| OpenRouter | API | LLM gateway (GPT-4.1, Claude, Llama, Mistral) |
| sentence-transformers | 3.3 | Local embeddings (fallback) |
| httpx | 0.28 | Async HTTP client |
| Pydantic | 2.x | Data validation |
| Sentry SDK | 2.18 | Error tracking |

---

## 19. AI Services

### Models by Plan

| Feature | Free | Pro/Teams |
|---------|------|-----------|
| Job matching embedding | text-embedding-ada-002 | text-embedding-3-small |
| LLM reranking | DeepSeek-R1 / Mistral-7B | GPT-4.1 / GPT-4.1-mini |
| Resume parsing | Mistral-7B-Instruct | GPT-4.1-mini |
| Chat assistant | Llama 3.3 70B | GPT-4.1 |
| Cover letters | — | GPT-4.1 |
| Interview sim | — | Claude 3.5 Sonnet |

### Worker Schedule (Celery Beat)

| Task | Schedule | Queue |
|------|----------|-------|
| Job ingestion | Every 15 min | `ingestion` |
| Reset daily usage | Midnight UTC | `default` |
| Cleanup expired sessions | 2:00 AM UTC | `default` |

### Prompt Engineering

All prompts live in the corresponding worker files. Key design choices:
- JSON-mode responses for structured extraction (resume parsing, scoring)
- Low temperature (0.1) for factual tasks, higher (0.7) for creative (cover letters)
- Context injection: resume summary + job description for personalized scoring
- Explicit token budgets per plan tier

---

## 20. Infrastructure & DevOps

### Deployment Pipeline

```
git push → GitHub Actions CI
    ├── Lint (ruff, black, eslint, tsc)
    ├── Unit tests (pytest)
    ├── API tests (pytest + Redis)
    ├── Build Docker images → ghcr.io
    ├── Deploy web → Vercel
    ├── Deploy API → Cloud Run
    └── Apply Terraform (on release only)
```

### Monitoring

- **Datadog**: 4 production monitors (API error rate, P95 latency, Celery queue depth, Redis memory), main platform dashboard
- **Sentry**: Error tracking for API (Node) and workers (Python), performance monitoring
- **Cloud Run logs**: Structured JSON via pino/pino-http, forwarded to Datadog

### Autoscaling

Cloud Run: min 1 → max 20 instances, startup CPU boost enabled, liveness/readiness probes on `/health`

### Secrets Management

All secrets stored in GCP Secret Manager in production. Never in `.env` files or source code in production. Local dev uses `.env` (gitignored).

---

## 21. Contributing

We welcome all contributions. Read [`CONTRIBUTING.md`](CONTRIBUTING.md) for:
- Development setup
- Commit conventions (Conventional Commits)
- Coding standards (black + ruff for Python, ESLint + Prettier for TypeScript)
- Testing requirements (≥80% coverage on new code)
- PR process

Good first issues are labeled [`good first issue`](https://github.com/remoteaijobs/remoteai-jobs/labels/good%20first%20issue).

---

## 22. Support

| Channel | Response Time | Availability |
|---------|--------------|--------------|
| GitHub Issues | Best effort | Public |
| Discord `#support` | Community | Public |
| Email (free users) | 5 business days | support@remoteaijobs.com |
| Email (Pro/Teams) | 1 business day | support@remoteaijobs.com |
| Priority Support | < 4 hours | Teams/Enterprise only |
| Enterprise SLA | Custom | enterprise@remoteaijobs.com |

For billing issues: [Stripe Customer Portal](https://remoteaijobs.com/billing)  
For security issues: **security@remoteaijobs.com** (see [SECURITY.md](SECURITY.md))  
For business inquiries: **hello@remoteaijobs.com**

---

*Built with care by the RemoteAI Jobs team and our amazing community of contributors.*
