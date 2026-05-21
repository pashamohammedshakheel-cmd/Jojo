#!/usr/bin/env python3
"""
RemoteAI Jobs — Autonomous Orchestration CLI
============================================
Single entry point for managing the full platform lifecycle.

Usage:
    python main.py <command> [options]

Commands:
    pipeline   Run the full ingest → verify → score → notify pipeline
    ingest     Pull new jobs from all configured sources
    score      Compute AI match scores for all active users
    verify     Run remote/company/salary verification on unverified jobs
    notify     Send job alert digests (daily/weekly)
    seed       Seed the database with sample jobs and test users (dev only)
    reset      Reset daily usage counters (runs automatically at midnight UTC)
    status     Print platform health and live metrics
    deploy     Trigger a production deployment (web + api)
    migrate    Apply all pending Supabase migrations
    shell      Drop into an interactive psql shell
    logs       Open Celery Flower queue monitor
    workers    Start all Celery workers (dev mode)
    check-env  Validate required environment variables

Options:
    --dry-run     Log what would happen without making changes
    --verbose     Enable debug-level output
    --quiet       Suppress all output except errors
    --plan PLAN   Limit operations to users on this plan
    --limit N     Process at most N records
    --env ENV     Target environment: local | staging | prod  (default: local)
"""

from __future__ import annotations

import argparse
import asyncio
import json
import logging
import os
import subprocess
import sys
import textwrap
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

# Optional: load dotenv if available
try:
    from dotenv import load_dotenv
    load_dotenv()
except ImportError:
    pass

# Optional: httpx for async HTTP calls to Supabase/API
try:
    import httpx
    HAS_HTTPX = True
except ImportError:
    HAS_HTTPX = False

# ── Constants ─────────────────────────────────────────────────────────────────

ROOT = Path(__file__).parent

REQUIRED_ENV = [
    "SUPABASE_URL",
    "SUPABASE_SERVICE_ROLE_KEY",
    "OPENROUTER_API_KEY",
    "STRIPE_SECRET_KEY",
    "REDIS_URL",
]

LOG_FORMAT = "%(asctime)s  %(levelname)-8s  %(name)s  %(message)s"

# ── Terminal colours ──────────────────────────────────────────────────────────

RESET  = "\033[0m"
BOLD   = "\033[1m"
GREEN  = "\033[32m"
YELLOW = "\033[33m"
RED    = "\033[31m"
CYAN   = "\033[36m"
GREY   = "\033[90m"


def _c(text: str, colour: str) -> str:
    return f"{colour}{text}{RESET}" if sys.stdout.isatty() else text


def ok(msg: str)   -> None: print(_c(f"  ✓  {msg}", GREEN))
def warn(msg: str) -> None: print(_c(f"  ⚠  {msg}", YELLOW))
def err(msg: str)  -> None: print(_c(f"  ✗  {msg}", RED), file=sys.stderr)
def info(msg: str) -> None: print(_c(f"  ·  {msg}", GREY))
def head(msg: str) -> None: print(_c(f"\n{BOLD}{msg}{RESET}", CYAN))
def rule()         -> None: print(_c("─" * 60, GREY))


# ── Environment helpers ───────────────────────────────────────────────────────

def get_env(key: str, fallback: str = "") -> str:
    val = os.environ.get(key, fallback)
    if not val and not fallback:
        err(f"Required environment variable {key!r} is not set.")
        err("Copy .env.example → .env and fill in the values.")
        sys.exit(1)
    return val


def require_supabase() -> tuple[str, str]:
    return get_env("SUPABASE_URL"), get_env("SUPABASE_SERVICE_ROLE_KEY")


def api_base(env: str) -> str:
    mapping = {
        "local":   os.environ.get("API_URL_LOCAL",   "http://localhost:4000"),
        "staging": os.environ.get("API_URL_STAGING",  ""),
        "prod":    os.environ.get("API_URL_PROD",      ""),
    }
    return mapping.get(env, mapping["local"])


# ── Supabase REST client ──────────────────────────────────────────────────────

class SupabaseClient:
    """Minimal async Supabase REST client — no SDK dependency."""

    def __init__(self, base_url: str, service_key: str) -> None:
        self.base_url    = base_url.rstrip("/")
        self.service_key = service_key
        self._headers    = {
            "apikey":        service_key,
            "Authorization": f"Bearer {service_key}",
            "Content-Type":  "application/json",
            "Prefer":        "return=representation",
        }

    async def rpc(self, fn: str, params: dict[str, Any] | None = None) -> Any:
        import httpx
        async with httpx.AsyncClient(timeout=30) as client:
            r = await client.post(
                f"{self.base_url}/rest/v1/rpc/{fn}",
                headers=self._headers,
                json=params or {},
            )
            r.raise_for_status()
            return r.json()

    async def select(self, table: str, columns: str = "*", qs: str = "") -> list[dict]:
        import httpx
        url = f"{self.base_url}/rest/v1/{table}?select={columns}"
        if qs:
            url += f"&{qs}"
        async with httpx.AsyncClient(timeout=30) as client:
            r = await client.get(url, headers=self._headers)
            r.raise_for_status()
            return r.json()


# ── Step context manager ──────────────────────────────────────────────────────

class Step:
    def __init__(self, name: str, dry_run: bool = False) -> None:
        self.name    = name
        self.dry_run = dry_run
        self._t0     = 0.0

    def __enter__(self) -> "Step":
        self._t0 = time.monotonic()
        tag = _c("[dry-run] ", YELLOW) if self.dry_run else ""
        print(f"\n{tag}{_c(self.name, BOLD)}")
        return self

    def __exit__(self, exc_type, exc_val, _tb) -> bool:
        elapsed = time.monotonic() - self._t0
        if exc_type is None:
            ok(f"Done in {elapsed:.1f}s")
        else:
            err(f"Failed after {elapsed:.1f}s — {exc_val}")
        return False


# ── Celery dispatch helper ────────────────────────────────────────────────────

def celery_call(task: str, kwargs: dict[str, Any]) -> subprocess.CompletedProcess:
    return subprocess.run(
        [
            "celery", "-A", "services.celery_app", "call", task,
            "--kwargs", json.dumps(kwargs),
        ],
        capture_output=True, text=True, cwd=str(ROOT),
    )


# ── Commands ──────────────────────────────────────────────────────────────────

async def cmd_check_env(args: argparse.Namespace) -> int:
    head("Environment Check")
    rule()

    missing = []
    optional = ["OPENAI_API_KEY", "SENTRY_DSN", "DATADOG_API_KEY", "FLOWER_URL"]

    for key in REQUIRED_ENV:
        val = os.environ.get(key, "")
        if val:
            ok(f"{key:<40} set")
        else:
            err(f"{key:<40} MISSING")
            missing.append(key)

    print()
    for key in optional:
        val = os.environ.get(key, "")
        status = _c("set", GREEN) if val else _c("not set (optional)", GREY)
        print(f"  ·  {key:<40} {status}")

    rule()
    if missing:
        err(f"{len(missing)} required variable(s) missing. Copy .env.example → .env")
        return 1

    ok("All required environment variables are present.")
    return 0


async def cmd_status(args: argparse.Namespace) -> int:
    head("Platform Status")
    rule()

    checks: list[tuple[str, str, str]] = []

    # ── API health check ──────────────────────────────────────────────────────
    if HAS_HTTPX:
        import httpx
        try:
            async with httpx.AsyncClient(timeout=5) as client:
                r = await client.get(f"{api_base(args.env)}/health")
                data = r.json()
            for svc, s in data.get("checks", {}).items():
                checks.append((svc.title(), s, "ok" if s == "ok" else "error"))
            checks.insert(0, ("API Server", data.get("status", "?"), data.get("status", "error")))
        except Exception as e:
            checks.append(("API Server", "unreachable", "error"))
            warn(f"API unreachable at {api_base(args.env)}: {e}")
    else:
        warn("httpx not installed — skipping API health check. Run: pip install httpx")

    # ── Supabase metrics ──────────────────────────────────────────────────────
    try:
        sb_url, sb_key = require_supabase()
        sb = SupabaseClient(sb_url, sb_key)
        stats = await sb.rpc("get_platform_stats")
        checks.append(("Database", "ok", "ok"))

        head("Platform Metrics")
        metrics = {
            "Active Jobs":       stats.get("total_jobs", 0),
            "Companies":         stats.get("total_companies", 0),
            "Total Users":       stats.get("total_users", 0),
            "Paid Users":        stats.get("paid_users", 0),
            "Verified Remote":   stats.get("verified_jobs", 0),
            "Matches Computed":  stats.get("matches_computed", 0),
            "Resumes Processed": stats.get("resumes_processed", 0),
        }
        width = max(len(k) for k in metrics) + 2
        for k, v in metrics.items():
            print(f"  {_c(k.ljust(width), GREY)} {_c(str(v), BOLD)}")
    except Exception as e:
        checks.append(("Database", "error", "error"))
        warn(f"Could not reach Supabase: {e}")

    # ── Redis ping ────────────────────────────────────────────────────────────
    redis_url = os.environ.get("REDIS_URL", "redis://localhost:6379")
    try:
        proc = subprocess.run(
            ["redis-cli", "-u", redis_url, "ping"],
            capture_output=True, text=True, timeout=5,
        )
        lvl = "ok" if proc.stdout.strip() == "PONG" else "error"
        checks.append(("Redis", proc.stdout.strip() or "no response", lvl))
    except FileNotFoundError:
        checks.append(("Redis", "redis-cli not found", "warn"))
    except Exception as e:
        checks.append(("Redis", str(e)[:60], "error"))

    # ── Render checks ─────────────────────────────────────────────────────────
    head("Service Checks")
    rule()
    for name, message, level in checks:
        icon   = "✓" if level == "ok" else "⚠" if level == "warn" else "✗"
        colour = GREEN if level == "ok" else YELLOW if level == "warn" else RED
        print(f"  {_c(icon, colour)}  {name:<22} {_c(message, colour)}")
    rule()

    all_ok = all(lvl == "ok" for _, _, lvl in checks)
    print(f"\n  Status: {_c('HEALTHY', GREEN) if all_ok else _c('DEGRADED', YELLOW)}")
    print(f"  Env:    {args.env}")
    print(f"  Time:   {datetime.now(timezone.utc).isoformat()}\n")
    return 0 if all_ok else 1


async def cmd_ingest(args: argparse.Namespace) -> int:
    head("Job Ingestion")
    rule()

    sources = ["remotive", "remoteok", "weworkremotely", "hnhiring"]
    info(f"Sources:  {', '.join(sources)}")
    info(f"Dry run:  {args.dry_run}")
    if args.limit:
        info(f"Limit:    {args.limit} jobs per source")

    with Step("Dispatching ingestion tasks to Celery", args.dry_run):
        if args.dry_run:
            for src in sources:
                info(f"  Would dispatch: ingest_source({src!r})")
            return 0

        result = celery_call(
            "services.job-ingestion.worker.ingest_all_sources",
            {"dry_run": False, "limit": args.limit, "sources": sources},
        )
        if result.returncode != 0:
            raise RuntimeError(result.stderr.strip() or "celery call failed")
        task_id = result.stdout.strip()
        ok(f"Task ID: {task_id}")

    return 0


async def cmd_verify(args: argparse.Namespace) -> int:
    head("Job Verification")
    rule()

    sb_url, sb_key = require_supabase()
    sb = SupabaseClient(sb_url, sb_key)

    qs = f"verification_status=eq.pending&status=eq.active"
    if args.limit:
        qs += f"&limit={args.limit}"
    else:
        qs += "&limit=200"

    info("Fetching unverified jobs...")
    jobs = await sb.select("jobs", "id,title,company,apply_url", qs)
    info(f"Unverified jobs: {len(jobs)}")

    with Step(f"Dispatching verification for {len(jobs)} jobs", args.dry_run):
        if args.dry_run:
            for j in jobs[:5]:
                info(f"  Would verify: {j['title']} @ {j['company']}")
            if len(jobs) > 5:
                info(f"  … and {len(jobs) - 5} more")
            return 0

        result = celery_call(
            "services.verification.worker.verify_batch",
            {"job_ids": [j["id"] for j in jobs]},
        )
        if result.returncode != 0:
            raise RuntimeError(result.stderr.strip())
        ok(f"Verification batch dispatched — {len(jobs)} jobs")

    return 0


async def cmd_score(args: argparse.Namespace) -> int:
    head("AI Match Scoring")
    rule()

    sb_url, sb_key = require_supabase()
    sb = SupabaseClient(sb_url, sb_key)

    qs = "plan=eq." + (args.plan or "free")
    if args.limit:
        qs += f"&limit={args.limit}"

    info(f"Fetching users (plan={args.plan or 'free'})...")
    users = await sb.select("users", "id,email,plan", qs)
    info(f"Users to score: {len(users)}")

    with Step(f"Dispatching scoring tasks ({len(users)} users)", args.dry_run):
        if args.dry_run:
            for u in users[:5]:
                info(f"  Would score: {u['email']} (plan={u['plan']})")
            if len(users) > 5:
                info(f"  … and {len(users) - 5} more")
            return 0

        result = celery_call(
            "services.scoring.worker.score_all_users",
            {"user_ids": [u["id"] for u in users], "dry_run": False},
        )
        if result.returncode != 0:
            warn(f"Celery dispatch warning: {result.stderr.strip()}")
        else:
            ok(f"Scoring dispatched for {len(users)} users")

    return 0


async def cmd_notify(args: argparse.Namespace) -> int:
    head("Alert Notifications")
    rule()

    sb_url, sb_key = require_supabase()
    sb = SupabaseClient(sb_url, sb_key)

    alerts = await sb.select("job_alerts", "id,user_id,name,frequency,last_sent_at", "is_active=eq.true")
    now    = datetime.now(timezone.utc)

    due: list[dict] = []
    for alert in alerts:
        freq      = alert["frequency"]
        last_sent = alert.get("last_sent_at")
        if last_sent is None:
            due.append(alert)
            continue
        last_dt = datetime.fromisoformat(last_sent.replace("Z", "+00:00"))
        delta   = (now - last_dt).total_seconds()
        if (freq == "immediate") or (freq == "daily" and delta >= 86_400) or (freq == "weekly" and delta >= 604_800):
            due.append(alert)

    info(f"Total alerts: {len(alerts)}")
    info(f"Due to send:  {len(due)}")

    with Step(f"Sending {len(due)} alert notification(s)", args.dry_run):
        if args.dry_run:
            for a in due[:5]:
                info(f"  Would send: {a['name']} ({a['frequency']})")
            return 0

        if not due:
            info("No alerts due — nothing to send.")
            return 0

        result = celery_call(
            "services.job-ingestion.worker.send_alert_digests",
            {"alert_ids": [a["id"] for a in due]},
        )
        if result.returncode != 0:
            warn(result.stderr.strip())
        else:
            ok(f"Dispatched {len(due)} alert sends")

    return 0


async def cmd_pipeline(args: argparse.Namespace) -> int:
    """Run the full ingest → verify → score → notify pipeline."""
    head("Full Pipeline")
    rule()
    info(f"Env:     {args.env}")
    info(f"Dry run: {args.dry_run}")
    info(f"Started: {datetime.now(timezone.utc).isoformat()}")

    pipeline_steps: list[tuple[str, Any]] = [
        ("ingest", cmd_ingest),
        ("verify", cmd_verify),
        ("score",  cmd_score),
        ("notify", cmd_notify),
    ]

    total_start = time.monotonic()
    for step_name, fn in pipeline_steps:
        head(f"Pipeline Step: {step_name.upper()}")
        t0  = time.monotonic()
        rc  = await fn(args)
        elapsed = time.monotonic() - t0
        if rc != 0:
            err(f"Step '{step_name}' failed (exit {rc}) — pipeline aborted.")
            return rc
        ok(f"Step '{step_name}' complete ({elapsed:.1f}s)")

    total = time.monotonic() - total_start
    head("Pipeline Complete")
    ok(f"All 4 steps finished in {total:.1f}s.")
    return 0


async def cmd_seed(args: argparse.Namespace) -> int:
    head("Database Seed")
    rule()

    if args.env == "prod":
        err("Seeding is not allowed in production. Use --env local or --env staging.")
        return 1

    seed_file = ROOT / "supabase" / "migrations" / "008_seed_data.sql"
    if not seed_file.exists():
        err(f"Seed file not found: {seed_file}")
        return 1

    db_url = os.environ.get("DATABASE_URL", "")
    if not db_url:
        err("DATABASE_URL is not set — cannot run psql.")
        return 1

    warn("This will insert sample jobs and test users into your database.")
    info(f"Seed file: {seed_file.name}")

    with Step("Applying seed SQL via psql", args.dry_run):
        if args.dry_run:
            info(f"Would run: psql $DATABASE_URL -f {seed_file.name}")
            return 0

        result = subprocess.run(
            ["psql", db_url, "-f", str(seed_file)],
            capture_output=True, text=True,
        )
        if result.returncode != 0:
            raise RuntimeError(result.stderr.strip()[:500])

        # Print summary rows from the SELECT at end of seed file
        for line in result.stdout.splitlines():
            if any(w in line.lower() for w in ("status", "count", "seed")):
                info(line.strip())

    return 0


async def cmd_reset(args: argparse.Namespace) -> int:
    head("Reset Daily Usage Counters")
    rule()

    sb_url, sb_key = require_supabase()
    sb = SupabaseClient(sb_url, sb_key)

    with Step("Calling reset_daily_usage()", args.dry_run):
        if args.dry_run:
            info("Would call: SELECT reset_daily_usage()")
            return 0

        result = await sb.rpc("reset_daily_usage")
        ok(f"Reset {result} usage rows")

    return 0


async def cmd_migrate(args: argparse.Namespace) -> int:
    head("Database Migrations")
    rule()

    migrations_dir = ROOT / "supabase" / "migrations"
    all_files = sorted(migrations_dir.glob("*.sql"))

    if not all_files:
        warn("No migration files found in supabase/migrations/")
        return 0

    # Skip seed in production
    files = [
        f for f in all_files
        if args.env != "prod" or "seed" not in f.name
    ]
    if args.env == "prod":
        info("Production mode: skipping seed migration")

    info(f"Migrations to apply: {len(files)}")
    for f in files:
        info(f"  {f.name}")

    db_url = os.environ.get("DATABASE_URL", "")

    if not db_url:
        # Fall back to supabase CLI
        warn("DATABASE_URL not set — trying `supabase db push`")
        with Step("supabase db push", args.dry_run):
            if args.dry_run:
                info("Would run: supabase db push")
                return 0
            result = subprocess.run(["supabase", "db", "push"], cwd=str(ROOT))
            return result.returncode
        return 0

    for migration in files:
        with Step(f"Applying {migration.name}", args.dry_run):
            if args.dry_run:
                info(f"Would run: psql $DATABASE_URL -f {migration.name}")
                continue
            result = subprocess.run(
                ["psql", db_url, "-f", str(migration)],
                capture_output=True, text=True,
            )
            if result.returncode != 0:
                raise RuntimeError(result.stderr.strip()[:500])

    ok("All migrations applied.")
    return 0


async def cmd_deploy(args: argparse.Namespace) -> int:
    head("Production Deployment")
    rule()

    if args.env not in ("staging", "prod"):
        err("Deploy requires --env staging or --env prod")
        return 1

    steps = [
        ("pnpm run build",                                                          "TypeScript build"),
        ("vercel --prod --yes",                                                     "Web → Vercel"),
        (
            "gcloud run deploy remoteai-jobs-api "
            "--image gcr.io/remoteai-jobs/api:latest "
            "--region us-central1 --allow-unauthenticated",
            "API → Cloud Run",
        ),
    ]

    for cmd_str, label in steps:
        with Step(label, args.dry_run):
            if args.dry_run:
                info(f"Would run: {cmd_str}")
                continue
            result = subprocess.run(cmd_str, shell=True, cwd=str(ROOT))
            if result.returncode != 0:
                raise RuntimeError(f"Command failed: {cmd_str}")

    ok("Deployment complete.")
    return 0


async def cmd_workers(args: argparse.Namespace) -> int:
    head("Starting Celery Workers (dev mode)")
    rule()

    queues = "default,ingestion,scoring,verification,chat"
    info(f"Queues: {queues}")
    info("Press Ctrl+C to stop")

    proc = subprocess.Popen(
        [
            "celery", "-A", "services.celery_app", "worker",
            "--loglevel=info",
            "--queues", queues,
            "--concurrency", "4",
        ],
        cwd=str(ROOT),
    )
    try:
        proc.wait()
    except KeyboardInterrupt:
        proc.terminate()
        ok("Workers stopped.")

    return proc.returncode or 0


async def cmd_logs(args: argparse.Namespace) -> int:
    head("Celery Flower — Queue Monitor")
    rule()

    flower_url = os.environ.get("FLOWER_URL", "http://localhost:5555")
    broker     = os.environ.get("REDIS_URL", "redis://localhost:6379")
    info(f"Flower URL: {flower_url}")
    info("Press Ctrl+C to stop")

    proc = subprocess.Popen(
        ["celery", "-A", "services.celery_app", "flower", "--port=5555", f"--broker={broker}"],
        cwd=str(ROOT),
    )
    try:
        proc.wait()
    except KeyboardInterrupt:
        proc.terminate()

    return 0


async def cmd_shell(args: argparse.Namespace) -> int:
    head("Database Shell")
    rule()

    db_url = os.environ.get("DATABASE_URL", "")
    if not db_url:
        err("DATABASE_URL is not set.")
        return 1

    info(f"Connecting to database ({args.env}) — type \\q to exit\n")
    return subprocess.run(["psql", db_url], cwd=str(ROOT)).returncode


# ── Argument parser ───────────────────────────────────────────────────────────

def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="python main.py",
        description=textwrap.dedent("""\
            RemoteAI Jobs — Platform Orchestration CLI

            Manage the full AI-powered remote job matching platform:
            job ingestion, AI scoring, verification, billing, and deployment.
        """),
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=textwrap.dedent("""\
            examples:
              python main.py status
              python main.py pipeline --dry-run
              python main.py ingest --limit 100
              python main.py score --plan free
              python main.py verify --limit 50
              python main.py notify
              python main.py migrate --env staging
              python main.py seed
              python main.py deploy --env prod
              python main.py workers
              python main.py shell
        """),
    )

    # Global flags
    parser.add_argument("--dry-run",  action="store_true", help="Log actions without making changes")
    parser.add_argument("--verbose",  action="store_true", help="Enable debug logging")
    parser.add_argument("--quiet",    action="store_true", help="Suppress output except errors")
    parser.add_argument("--env",      default="local",  choices=["local", "staging", "prod"],
                        help="Target environment (default: local)")
    parser.add_argument("--plan",     choices=["free", "starter", "pro", "teams", "enterprise"],
                        help="Filter operations to users on this plan")
    parser.add_argument("--limit",    type=int, metavar="N",
                        help="Maximum number of records to process")

    subs = parser.add_subparsers(dest="command", metavar="COMMAND")
    subs.required = True

    subs.add_parser("pipeline",  help="Run full ingest → verify → score → notify pipeline")
    subs.add_parser("ingest",    help="Ingest new jobs from all sources")
    subs.add_parser("score",     help="Compute AI match scores for users")
    subs.add_parser("verify",    help="Verify unverified job listings")
    subs.add_parser("notify",    help="Send job alert digests")
    subs.add_parser("seed",      help="Seed dev database with sample data (non-prod only)")
    subs.add_parser("reset",     help="Reset daily usage counters")
    subs.add_parser("migrate",   help="Apply all pending DB migrations")
    subs.add_parser("deploy",    help="Trigger production deployment")
    subs.add_parser("workers",   help="Start Celery workers (dev mode)")
    subs.add_parser("logs",      help="Open Celery Flower queue monitor")
    subs.add_parser("shell",     help="Open interactive psql shell")
    subs.add_parser("status",    help="Print platform health and live metrics")
    subs.add_parser("check-env", help="Validate required environment variables")

    return parser


# ── Dispatch table ────────────────────────────────────────────────────────────

COMMANDS: dict[str, Any] = {
    "pipeline":  cmd_pipeline,
    "ingest":    cmd_ingest,
    "score":     cmd_score,
    "verify":    cmd_verify,
    "notify":    cmd_notify,
    "seed":      cmd_seed,
    "reset":     cmd_reset,
    "migrate":   cmd_migrate,
    "deploy":    cmd_deploy,
    "workers":   cmd_workers,
    "logs":      cmd_logs,
    "shell":     cmd_shell,
    "status":    cmd_status,
    "check-env": cmd_check_env,
}


# ── Entry point ───────────────────────────────────────────────────────────────

def main() -> int:
    parser = build_parser()
    args   = parser.parse_args()

    level = logging.DEBUG if args.verbose else logging.WARNING if args.quiet else logging.INFO
    logging.basicConfig(level=level, format=LOG_FORMAT)

    fn = COMMANDS.get(args.command)
    if fn is None:
        err(f"Unknown command: {args.command}")
        parser.print_help()
        return 1

    try:
        return asyncio.run(fn(args))
    except KeyboardInterrupt:
        print()
        warn("Interrupted.")
        return 130
    except Exception as e:
        err(f"Unexpected error: {e}")
        if getattr(args, "verbose", False):
            import traceback
            traceback.print_exc()
        return 1


if __name__ == "__main__":
    sys.exit(main())
