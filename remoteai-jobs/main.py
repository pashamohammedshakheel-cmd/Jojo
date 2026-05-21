#!/usr/bin/env python3
"""
RemoteAI Jobs — Autonomous Orchestration Script
Bootstraps, validates, and coordinates all platform services.
"""

import os
import sys
import subprocess
import logging
import argparse
import time
from pathlib import Path
from typing import Optional

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
    handlers=[logging.StreamHandler(sys.stdout)],
)
log = logging.getLogger("remoteai")

ROOT = Path(__file__).parent


def run(cmd: str, cwd: Optional[Path] = None, check: bool = True) -> subprocess.CompletedProcess:
    log.info(f"$ {cmd}")
    return subprocess.run(cmd, shell=True, cwd=cwd or ROOT, check=check)


def check_env() -> None:
    required = [
        "SUPABASE_URL",
        "SUPABASE_SERVICE_ROLE_KEY",
        "OPENROUTER_API_KEY",
        "STRIPE_SECRET_KEY",
        "REDIS_URL",
    ]
    missing = [k for k in required if not os.getenv(k)]
    if missing:
        log.error(f"Missing required environment variables: {', '.join(missing)}")
        log.info("Copy .env.example → .env and fill in your values.")
        sys.exit(1)
    log.info("Environment check passed.")


def install_deps() -> None:
    log.info("Installing Python dependencies...")
    run("pip install -r requirements.txt -q")
    log.info("Installing Node dependencies...")
    run("pnpm install", cwd=ROOT / "apps" / "web")
    run("pnpm install", cwd=ROOT / "apps" / "api")


def run_tests() -> None:
    log.info("Running unit tests...")
    run("pytest tests/unit -v --tb=short")
    log.info("Running API tests...")
    run("pytest tests/api -v --tb=short")
    log.info("Running E2E tests...")
    run("pytest tests/e2e -v --tb=short", check=False)


def build_containers() -> None:
    log.info("Building Docker images...")
    run("docker compose build --parallel")


def apply_infra() -> None:
    log.info("Applying Terraform infrastructure...")
    run("terraform init -input=false", cwd=ROOT / "infra")
    run("terraform apply -auto-approve -input=false", cwd=ROOT / "infra")


def deploy() -> None:
    log.info("Deploying web app to Vercel...")
    run("vercel --prod --yes", cwd=ROOT / "apps" / "web")
    log.info("Running Supabase migrations...")
    run("supabase db push", cwd=ROOT / "apps" / "api")


def start_services() -> None:
    log.info("Starting all services via Docker Compose...")
    run("docker compose up -d")
    time.sleep(3)
    run("docker compose ps")


def pipeline() -> None:
    log.info("=== RemoteAI Jobs — Full Deploy Pipeline ===")
    check_env()
    run_tests()
    build_containers()
    apply_infra()
    deploy()
    start_services()
    log.info("=== Pipeline complete. RemoteAI Jobs is live! ===")


def main() -> None:
    parser = argparse.ArgumentParser(description="RemoteAI Jobs orchestration script")
    sub = parser.add_subparsers(dest="command")

    sub.add_parser("check-env", help="Validate required environment variables")
    sub.add_parser("install", help="Install all dependencies")
    sub.add_parser("test", help="Run all test suites")
    sub.add_parser("build", help="Build Docker containers")
    sub.add_parser("infra", help="Apply Terraform infrastructure")
    sub.add_parser("deploy", help="Deploy to Vercel + Supabase")
    sub.add_parser("start", help="Start services via Docker Compose")
    sub.add_parser("pipeline", help="Run full CI/CD pipeline (make deploy equivalent)")

    args = parser.parse_args()

    actions = {
        "check-env": check_env,
        "install": install_deps,
        "test": run_tests,
        "build": build_containers,
        "infra": apply_infra,
        "deploy": deploy,
        "start": start_services,
        "pipeline": pipeline,
    }

    if args.command in actions:
        actions[args.command]()
    else:
        parser.print_help()


if __name__ == "__main__":
    main()
