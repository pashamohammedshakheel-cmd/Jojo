# Contributing to RemoteAI Jobs

Thank you for your interest in contributing! RemoteAI Jobs is an open-core project and we welcome contributions of all kinds — bug fixes, features, documentation, tests, and community support.

## Table of Contents

1. [Code of Conduct](#code-of-conduct)
2. [Getting Started](#getting-started)
3. [Development Setup](#development-setup)
4. [How to Contribute](#how-to-contribute)
5. [Pull Request Process](#pull-request-process)
6. [Commit Convention](#commit-convention)
7. [Coding Standards](#coding-standards)
8. [Testing](#testing)
9. [Documentation](#documentation)
10. [Community](#community)

---

## Code of Conduct

This project adheres to our [Code of Conduct](CODE_OF_CONDUCT.md). By participating, you agree to uphold these standards.

---

## Getting Started

1. **Fork** this repository on GitHub.
2. **Clone** your fork: `git clone https://github.com/YOUR_USERNAME/remoteai-jobs.git`
3. **Add upstream**: `git remote add upstream https://github.com/remoteaijobs/remoteai-jobs.git`
4. **Create a branch**: `git checkout -b feat/your-feature-name`

---

## Development Setup

### Prerequisites

- Node.js ≥ 22, pnpm ≥ 9
- Python ≥ 3.12, pip
- Docker + Docker Compose
- Redis (or use Docker)
- A Supabase project (free tier works for development)

### Installation

```bash
# Copy environment variables
cp .env.example .env
# Edit .env with your local credentials

# Install all dependencies
make install

# Start Redis and services
make docker-up redis

# Start web + API in dev mode
make dev
```

### Verifying your setup

```bash
make test-unit   # fast, no external dependencies
```

---

## How to Contribute

### Reporting Bugs

Open a [Bug Report](.github/ISSUE_TEMPLATE/bug_report.md) with full reproduction steps, environment details, and any relevant logs.

### Requesting Features

Open a [Feature Request](.github/ISSUE_TEMPLATE/feature_request.md). Describe the problem it solves and the target audience (free, pro, recruiter, enterprise).

### Picking Issues

- Issues labeled **`good first issue`** are well-scoped for new contributors.
- Issues labeled **`help wanted`** are open to community PRs.
- Comment on the issue before starting to avoid duplicate work.

### AI / Prompt Contributions

If you're improving AI prompts or model configurations in `services/`:
- Include example inputs and outputs in the PR description.
- Document token usage impact.
- Do not commit API keys or model credentials.

---

## Pull Request Process

1. Keep PRs focused — one logical change per PR.
2. Use the [PR template](.github/PULL_REQUEST_TEMPLATE.md).
3. Ensure all CI checks pass before requesting review.
4. Address review feedback promptly; PRs inactive for 14 days may be closed.
5. A maintainer will merge once approved. Do not merge your own PRs.

---

## Commit Convention

We follow [Conventional Commits](https://www.conventionalcommits.org/):

```
<type>(<scope>): <description>

[optional body]

[optional footer(s)]
```

**Types:** `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `chore`, `ci`, `build`

**Scopes:** `web`, `api`, `services`, `infra`, `docs`, `billing`, `auth`

**Examples:**
```
feat(api): add resume scoring endpoint
fix(billing): handle Stripe webhook signature mismatch
docs(api): document /jobs/match endpoint
chore(infra): update Terraform provider versions
```

---

## Coding Standards

### Python (services/)

- Formatter: `black` (line length 100)
- Linter: `ruff`
- Type hints required on all public functions
- Run: `make format && make lint`

### TypeScript (apps/)

- Formatter: Prettier
- Linter: ESLint (configured per app)
- Strict mode enabled
- Run: `pnpm --dir apps/web lint` / `pnpm --dir apps/api lint`

### General

- No secrets, API keys, or credentials in code
- No `console.log` in production code (use structured logging)
- All new routes require input validation (Zod for API, Pydantic for Python)
- New DB schema changes require a Supabase migration file

---

## Testing

```bash
make test-unit    # unit tests (fast, no external deps)
make test-api     # API integration tests (requires Redis)
make test-e2e     # end-to-end (requires full stack)
```

- Every new feature should include unit tests.
- Bug fixes should include a regression test.
- Aim for ≥ 80% coverage on new code.

---

## Documentation

- Update `docs/api_reference.md` for new or changed API endpoints.
- Update `docs/usage.md` for user-facing feature changes.
- Update `CHANGELOG.md` with a concise entry under `[Unreleased]`.
- Complex architectural decisions → `docs/architecture.md`.

---

## Community

- **Discord**: [discord.gg/remoteaijobs](https://discord.gg/remoteaijobs)
- **Discussions**: [GitHub Discussions](https://github.com/remoteaijobs/remoteai-jobs/discussions)
- **Twitter/X**: [@RemoteAIJobs](https://twitter.com/RemoteAIJobs)

---

Thank you for making RemoteAI Jobs better for everyone.
