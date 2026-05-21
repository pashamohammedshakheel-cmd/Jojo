# Changelog

All notable changes to RemoteAI Jobs are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [Unreleased]

### Added
- Nothing yet — see the [Roadmap](ROADMAP.md) for what's coming next.

---

## [1.0.0] — 2025-07-01

### Added
- **Platform launch** — RemoteAI Jobs is live at remoteaijobs.com.
- **AI Job Matching** — semantic search powered by OpenRouter (Llama 3.3, DeepSeek-R1, Mistral) for free users; GPT-4.1 + Claude for Pro.
- **Resume Processor** — PDF/DOCX parsing, skills extraction, FAISS embedding index.
- **Job Ingestion Worker** — scheduled scraping + deduplication pipeline (Celery + Redis).
- **Scoring Engine** — vector similarity + LLM-reranking for job-resume match scoring.
- **Verification Service** — company existence checks, remote policy validation, salary range normalization.
- **AI Chat Assistant** — career Q&A, job advice, cover letter drafting (rate-limited on free tier).
- **Freemium Model** — Free, Starter ($9/mo), Pro ($29/mo), Teams ($99/mo), Enterprise (custom).
- **Stripe Billing** — subscriptions, 14-day free trial, annual discount, team billing, invoice portal.
- **Supabase Auth** — email/password, magic link, Google OAuth, GitHub OAuth.
- **RBAC** — user, recruiter, admin, enterprise roles enforced via RLS.
- **Dashboard** — job feed, match scores, application tracker, resume health score.
- **Recruiter Portal** — candidate search, saved searches, contact credits.
- **Public Profiles** — shareable candidate profiles with optional anonymization.
- **Email Alerts** — daily digest, new match notifications, application status updates.
- **Dark Mode** — default dark theme with glassmorphism design language.
- **CI/CD** — GitHub Actions pipeline with lint, unit, API, E2E tests, Docker build, Vercel + Cloud Run deploy.
- **Infrastructure-as-Code** — Terraform for Cloud Run autoscaling and Datadog/Sentry monitoring.
- **Monitoring** — Datadog dashboards + 4 production monitors; Sentry for error tracking.

### Infrastructure
- Next.js 15 (App Router) + Tailwind CSS + shadcn/ui + Framer Motion
- Express 5 + Drizzle ORM + Supabase PostgreSQL
- Celery + Upstash Redis for async task queues
- Cloud Run autoscaling (1–20 instances) with startup CPU boost
- Vercel for web (edge-optimized, ISR)
- Cloudflare for CDN + DDoS protection

---

## [0.9.0-beta] — 2025-05-15

### Added
- Beta launch to 500 invited users.
- Core job matching and resume upload.
- Stripe test-mode billing.

### Fixed
- Resume parsing failure on multi-column PDFs.
- Match score occasionally returning NaN for empty skill sections.

---

## [0.1.0-alpha] — 2025-03-01

### Added
- Initial project scaffold — Next.js, Express, Supabase, Celery.
- Basic job ingestion pipeline (LinkedIn, Remotive, We Work Remotely).
- Proof-of-concept resume embedding with `all-MiniLM-L6-v2`.

[Unreleased]: https://github.com/remoteaijobs/remoteai-jobs/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/remoteaijobs/remoteai-jobs/compare/v0.9.0-beta...v1.0.0
[0.9.0-beta]: https://github.com/remoteaijobs/remoteai-jobs/compare/v0.1.0-alpha...v0.9.0-beta
[0.1.0-alpha]: https://github.com/remoteaijobs/remoteai-jobs/releases/tag/v0.1.0-alpha
