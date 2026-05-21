# ═══════════════════════════════════════════════════════════════════════════════
# RemoteAI Jobs — Makefile
# All platform operations in one place. Run `make` to see available commands.
# ═══════════════════════════════════════════════════════════════════════════════

SHELL     := /bin/bash
PYTHON    := python3
CLI       := $(PYTHON) main.py
ENV       ?= local

export COMPOSE_FILE := docker-compose.yml

# ── Default: print help ────────────────────────────────────────────────────────

.DEFAULT_GOAL := help

.PHONY: help
help: ## Show this help message
	@echo ""
	@echo "  \033[1mRemoteAI Jobs\033[0m — Platform Operations"
	@echo ""
	@awk 'BEGIN {FS = ":.*?## "; section=""} \
	  /^# ──/ { \
	    gsub(/^# ── | ─+$$/, "", $$0); \
	    printf "\n  \033[36m%s\033[0m\n", $$0; next \
	  } \
	  /^[a-zA-Z_-]+:.*?## / { \
	    printf "    \033[33m%-26s\033[0m %s\n", $$1, $$2 \
	  }' $(MAKEFILE_LIST)
	@echo ""
	@echo "  Options: ENV=local|staging|prod   PLAN=free|pro|teams   LIMIT=N"
	@echo ""


# ── Setup & Dependencies ───────────────────────────────────────────────────────

.PHONY: install install-py install-node check-env

install: install-py install-node ## Install all Python + Node dependencies
	@echo ""
	@echo "  \033[32m✓\033[0m All dependencies installed."

install-py: ## Install Python dependencies
	$(PYTHON) -m pip install -r requirements.txt -q

install-node: ## Install Node dependencies (web + api)
	pnpm install --dir apps/web
	pnpm install --dir apps/api

check-env: ## Validate required environment variables
	$(CLI) check-env


# ── Development ────────────────────────────────────────────────────────────────

.PHONY: dev dev-web dev-api dev-workers dev-all

dev: ## Start Redis + web + api + workers concurrently (full local stack)
	docker compose up redis -d
	npx concurrently --names "web,api,worker" --prefix-colors "cyan,yellow,magenta" \
		"pnpm --dir apps/web dev" \
		"pnpm --dir apps/api dev" \
		"$(PYTHON) main.py workers"

dev-web: ## Start Next.js dev server only (port 3000)
	pnpm --dir apps/web dev

dev-api: ## Start Express API dev server only (port 4000)
	pnpm --dir apps/api dev

dev-workers: ## Start Celery workers in dev mode (all queues)
	$(CLI) workers

dev-all: dev ## Alias for `make dev`


# ── Pipeline & Orchestration ──────────────────────────────────────────────────

.PHONY: pipeline ingest verify score notify reset

pipeline: ## Run full ingest → verify → score → notify pipeline
	$(CLI) --env $(ENV) pipeline

pipeline-dry: ## Dry-run the full pipeline (no changes made)
	$(CLI) --env $(ENV) pipeline --dry-run

ingest: ## Ingest new jobs from all sources
	$(CLI) --env $(ENV) ingest $(if $(LIMIT),--limit $(LIMIT),)

ingest-dry: ## Dry-run job ingestion
	$(CLI) --env $(ENV) ingest --dry-run $(if $(LIMIT),--limit $(LIMIT),)

verify: ## Verify unverified job listings
	$(CLI) --env $(ENV) verify $(if $(LIMIT),--limit $(LIMIT),)

verify-dry: ## Dry-run verification
	$(CLI) --env $(ENV) verify --dry-run

score: ## Compute AI match scores for all users
	$(CLI) --env $(ENV) score $(if $(PLAN),--plan $(PLAN),) $(if $(LIMIT),--limit $(LIMIT),)

score-free: ## Score free-plan users only
	$(CLI) --env $(ENV) score --plan free

score-pro: ## Score pro-plan users only
	$(CLI) --env $(ENV) score --plan pro

score-dry: ## Dry-run scoring
	$(CLI) --env $(ENV) score --dry-run

notify: ## Send job alert digests (daily + weekly)
	$(CLI) --env $(ENV) notify

notify-dry: ## Dry-run notifications
	$(CLI) --env $(ENV) notify --dry-run

reset: ## Reset daily usage counters
	$(CLI) --env $(ENV) reset

reset-dry: ## Dry-run daily reset
	$(CLI) --env $(ENV) reset --dry-run


# ── Status & Monitoring ────────────────────────────────────────────────────────

.PHONY: status logs flower

status: ## Show platform health + live metrics
	$(CLI) --env $(ENV) status

status-prod: ## Show production platform health
	$(CLI) --env prod status

logs: ## Open Celery Flower queue monitor (http://localhost:5555)
	$(CLI) logs

flower: logs ## Alias for `make logs`


# ── Database ──────────────────────────────────────────────────────────────────

.PHONY: migrate migrate-prod seed seed-reset shell db-push db-reset db-studio

migrate: ## Apply all pending migrations (local)
	$(CLI) --env local migrate

migrate-staging: ## Apply migrations to staging
	$(CLI) --env staging migrate

migrate-prod: ## Apply migrations to production (skips seed)
	$(CLI) --env prod migrate

seed: ## Seed dev database with sample jobs + test users
	$(CLI) --env local seed

seed-reset: ## Reset and re-seed the local database
	$(MAKE) db-reset
	$(MAKE) migrate
	$(MAKE) seed

shell: ## Open interactive psql shell
	$(CLI) --env $(ENV) shell

db-push: ## Push schema via Supabase CLI
	supabase db push

db-reset: ## ⚠ Reset local database (DESTRUCTIVE)
	@echo "\033[31m  ⚠  This will drop and recreate the local database.\033[0m"
	@read -p "  Type 'yes' to confirm: " confirm; \
	  [ "$$confirm" = "yes" ] && supabase db reset || echo "Aborted."

db-studio: ## Open Supabase Studio (local)
	supabase studio


# ── Code Quality ──────────────────────────────────────────────────────────────

.PHONY: lint lint-py lint-node format format-py format-node typecheck

lint: lint-py lint-node ## Run all linters (Python + Node)

lint-py: ## Lint Python with ruff + mypy
	ruff check services/ tests/ main.py
	mypy services/ tests/ --ignore-missing-imports --no-error-summary

lint-node: ## Lint TypeScript with ESLint
	pnpm --dir apps/web lint
	pnpm --dir apps/api lint

format: format-py format-node ## Format all code (Python + Node)

format-py: ## Format Python with black + ruff --fix
	black services/ tests/ main.py
	ruff check services/ tests/ main.py --fix

format-node: ## Format TypeScript with Prettier
	pnpm --dir apps/web format
	pnpm --dir apps/api format

typecheck: ## Run TypeScript type-checking across all packages
	pnpm --dir apps/web typecheck
	pnpm --dir apps/api typecheck


# ── Testing ───────────────────────────────────────────────────────────────────

.PHONY: test test-unit test-api test-e2e test-watch test-cov

test: ## Run all tests (unit + api + e2e)
	pytest tests/ -v --tb=short

test-unit: ## Run unit tests only (fast, no external deps)
	pytest tests/unit -v --tb=short -m unit

test-api: ## Run API integration tests (requires Redis)
	pytest tests/api -v --tb=short -m api

test-e2e: ## Run Playwright end-to-end tests (requires full stack)
	pytest tests/e2e -v --tb=short -m e2e

test-watch: ## Run unit tests in watch mode
	pytest-watch tests/unit -- -v --tb=short

test-cov: ## Run tests with coverage report
	pytest tests/unit tests/api \
		--cov=services \
		--cov-report=term-missing \
		--cov-report=html:coverage/ \
		--cov-fail-under=80


# ── Docker ────────────────────────────────────────────────────────────────────

.PHONY: docker-build docker-up docker-down docker-logs docker-restart \
        docker-shell-api docker-shell-web docker-prune

docker-build: ## Build all Docker images (parallel)
	docker compose build --parallel

docker-up: ## Start all Docker services (detached)
	docker compose up -d

docker-down: ## Stop all Docker services
	docker compose down

docker-logs: ## Tail all Docker container logs
	docker compose logs -f

docker-logs-api: ## Tail API container logs only
	docker compose logs -f api

docker-logs-worker: ## Tail worker container logs only
	docker compose logs -f worker

docker-restart: ## Restart all Docker services
	docker compose restart

docker-shell-api: ## Open shell in API container
	docker compose exec api sh

docker-shell-web: ## Open shell in web container
	docker compose exec web sh

docker-shell-worker: ## Open shell in worker container
	docker compose exec worker bash

docker-prune: ## Remove stopped containers and dangling images
	docker compose down --remove-orphans
	docker image prune -f


# ── Infrastructure (Terraform) ────────────────────────────────────────────────

.PHONY: infra-init infra-plan infra infra-destroy

infra-init: ## Initialize Terraform providers
	terraform init -input=false infra/

infra-plan: ## Preview infrastructure changes
	terraform plan -input=false infra/

infra: ## Apply infrastructure changes (Cloud Run, Datadog, Secrets)
	terraform apply -auto-approve -input=false infra/

infra-destroy: ## ⚠ Destroy all infrastructure (DESTRUCTIVE)
	@echo "\033[31m  ⚠  This will DESTROY all cloud infrastructure.\033[0m"
	@read -p "  Type 'destroy' to confirm: " confirm; \
	  [ "$$confirm" = "destroy" ] && terraform destroy -auto-approve -input=false infra/ || echo "Aborted."


# ── Deployment ────────────────────────────────────────────────────────────────

.PHONY: deploy deploy-staging deploy-prod deploy-web deploy-api

deploy: deploy-staging ## Deploy to staging (default)

deploy-staging: ## Deploy web + api to staging
	$(CLI) --env staging deploy

deploy-prod: ## ⚠ Deploy to production
	@echo "\033[31m  ⚠  Deploying to PRODUCTION.\033[0m"
	@read -p "  Type 'prod' to confirm: " confirm; \
	  [ "$$confirm" = "prod" ] && $(CLI) --env prod deploy || echo "Aborted."

deploy-web: ## Deploy web to Vercel only
	vercel --prod --yes --cwd apps/web

deploy-api: ## Deploy API to Cloud Run only
	gcloud run deploy remoteai-jobs-api \
		--image gcr.io/remoteai-jobs/api:latest \
		--region us-central1 \
		--allow-unauthenticated \
		--min-instances 1 \
		--max-instances 20


# ── Release ───────────────────────────────────────────────────────────────────

.PHONY: release release-dry

release: ## Create a new release tag (usage: make release VERSION=1.2.0)
	@if [ -z "$(VERSION)" ]; then \
	  echo "  Usage: make release VERSION=x.y.z"; exit 1; fi
	@echo "  Creating release v$(VERSION)..."
	git tag -a v$(VERSION) -m "Release v$(VERSION)"
	git push origin v$(VERSION)
	gh release create v$(VERSION) --generate-notes
	@echo "\033[32m  ✓  Released v$(VERSION)\033[0m"

release-dry: ## Preview what a release would do
	@if [ -z "$(VERSION)" ]; then \
	  echo "  Usage: make release-dry VERSION=x.y.z"; exit 1; fi
	@echo "  Would create: git tag v$(VERSION)"
	@echo "  Would run:    git push origin v$(VERSION)"
	@echo "  Would run:    gh release create v$(VERSION) --generate-notes"


# ── Cleanup ───────────────────────────────────────────────────────────────────

.PHONY: clean clean-py clean-node clean-all

clean: clean-py ## Remove Python build artifacts and caches
	@echo "\033[32m  ✓  Cleaned.\033[0m"

clean-py: ## Remove __pycache__, .pytest_cache, .mypy_cache
	find . -type d -name "__pycache__"  -not -path "./.git/*" -exec rm -rf {} + 2>/dev/null || true
	find . -type d -name ".pytest_cache" -not -path "./.git/*" -exec rm -rf {} + 2>/dev/null || true
	find . -type d -name ".mypy_cache"  -not -path "./.git/*" -exec rm -rf {} + 2>/dev/null || true
	find . -type d -name ".ruff_cache"  -not -path "./.git/*" -exec rm -rf {} + 2>/dev/null || true
	find . -name "*.pyc" -delete 2>/dev/null || true
	find . -name "*.pyo" -delete 2>/dev/null || true

clean-node: ## Remove node_modules (web + api)
	rm -rf apps/web/node_modules apps/api/node_modules

clean-all: clean-py clean-node ## Remove everything (Python + Node + Docker volumes)
	docker compose down -v --remove-orphans 2>/dev/null || true
	rm -rf coverage/ .coverage
	@echo "\033[32m  ✓  Full clean complete.\033[0m"


# ── Convenience Aliases ────────────────────────────────────────────────────────

.PHONY: up down ps

up:  docker-up   ## Alias: start Docker services
down: docker-down ## Alias: stop Docker services
ps:               ## Show running Docker containers
	docker compose ps
