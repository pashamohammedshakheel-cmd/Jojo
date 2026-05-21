.PHONY: help install dev build test lint format docker-build docker-up docker-down infra deploy clean

SHELL := /bin/bash
export COMPOSE_FILE := docker-compose.yml

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-20s\033[0m %s\n", $$1, $$2}'

# ── Dependencies ───────────────────────────────────────────────────────────────
install: ## Install all dependencies
	pip install -r requirements.txt
	pnpm install --dir apps/web
	pnpm install --dir apps/api

# ── Development ────────────────────────────────────────────────────────────────
dev: ## Start all services in development mode
	docker compose up redis -d
	concurrently \
		"pnpm --dir apps/web dev" \
		"pnpm --dir apps/api dev" \
		"celery -A services.celery_app worker --loglevel=info"

dev-web: ## Start Next.js dev server only
	pnpm --dir apps/web dev

dev-api: ## Start Express API dev server only
	pnpm --dir apps/api dev

# ── Build ──────────────────────────────────────────────────────────────────────
build: ## Build all apps
	pnpm --dir apps/web build
	pnpm --dir apps/api build

# ── Testing ────────────────────────────────────────────────────────────────────
test: ## Run all tests
	python main.py test

test-unit: ## Run unit tests only
	pytest tests/unit -v --tb=short

test-api: ## Run API tests only
	pytest tests/api -v --tb=short

test-e2e: ## Run E2E tests only
	pytest tests/e2e -v --tb=short

test-watch: ## Run tests in watch mode
	pytest-watch tests/unit

# ── Code Quality ───────────────────────────────────────────────────────────────
lint: ## Run linters
	ruff check .
	mypy services/ --ignore-missing-imports
	pnpm --dir apps/web lint
	pnpm --dir apps/api lint

format: ## Format code
	black .
	ruff check . --fix
	pnpm --dir apps/web format
	pnpm --dir apps/api format

# ── Docker ─────────────────────────────────────────────────────────────────────
docker-build: ## Build Docker images
	docker compose build --parallel

docker-up: ## Start Docker services
	docker compose up -d

docker-down: ## Stop Docker services
	docker compose down

docker-logs: ## Tail Docker logs
	docker compose logs -f

docker-restart: ## Restart all Docker services
	docker compose restart

docker-shell-api: ## Shell into API container
	docker compose exec api sh

docker-shell-web: ## Shell into web container
	docker compose exec web sh

# ── Infrastructure ─────────────────────────────────────────────────────────────
infra-init: ## Initialize Terraform
	terraform init -input=false infra/

infra-plan: ## Plan infrastructure changes
	terraform plan -input=false infra/

infra: ## Apply infrastructure
	terraform apply -auto-approve -input=false infra/

infra-destroy: ## Destroy infrastructure (DANGEROUS)
	terraform destroy -auto-approve -input=false infra/

# ── Database ───────────────────────────────────────────────────────────────────
db-push: ## Push schema to Supabase
	supabase db push

db-migrate: ## Run pending migrations
	supabase migration up

db-reset: ## Reset database (DANGEROUS)
	supabase db reset

db-studio: ## Open Supabase Studio
	supabase studio

# ── Deploy ─────────────────────────────────────────────────────────────────────
deploy: ## Full production deploy pipeline
	python main.py pipeline

deploy-web: ## Deploy web to Vercel only
	vercel --prod --yes --cwd apps/web

deploy-api: ## Deploy API to Cloud Run only
	gcloud run deploy remoteai-api \
		--source apps/api \
		--region us-central1 \
		--allow-unauthenticated

# ── Cleanup ────────────────────────────────────────────────────────────────────
clean: ## Clean build artifacts
	find . -type d -name __pycache__ -exec rm -rf {} + 2>/dev/null || true
	find . -type d -name .pytest_cache -exec rm -rf {} + 2>/dev/null || true
	find . -type d -name node_modules -maxdepth 3 -exec rm -rf {} + 2>/dev/null || true
	find . -name "*.pyc" -delete 2>/dev/null || true
	docker compose down -v --remove-orphans 2>/dev/null || true

# ── Release ────────────────────────────────────────────────────────────────────
release: ## Create a new release (usage: make release VERSION=1.2.0)
	@if [ -z "$(VERSION)" ]; then echo "Usage: make release VERSION=x.y.z"; exit 1; fi
	git tag -a v$(VERSION) -m "Release v$(VERSION)"
	git push origin v$(VERSION)
	gh release create v$(VERSION) --generate-notes
