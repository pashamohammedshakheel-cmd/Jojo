# Supabase Database Schema

This directory contains all Supabase migrations for RemoteAI Jobs.

## Running Migrations

### Local (Supabase CLI)

```bash
# Install Supabase CLI
brew install supabase/tap/supabase   # macOS
# or: npm install -g supabase

# Link to your project
supabase link --project-ref <your-project-ref>

# Apply all migrations (in numeric order)
supabase db push

# Or run a single migration manually
supabase db execute < supabase/migrations/001_users.sql
```

### Using Make

```bash
make db-migrate    # Applies all pending migrations
make db-seed       # Runs 008_seed_data.sql (dev only)
make db-reset      # ⚠️ Drops and recreates from scratch (dev only)
```

### Via psql directly

```bash
export DATABASE_URL="postgresql://postgres:[password]@db.[ref].supabase.co:5432/postgres"

for f in supabase/migrations/*.sql; do
  echo "Applying $f..."
  psql "$DATABASE_URL" -f "$f"
done
```

---

## Migration Order

| # | File | Description |
|---|------|-------------|
| 001 | `001_users.sql` | Users table, profiles, RBAC roles, auto-create triggers |
| 002 | `002_jobs.sql` | Job listings, pgvector embeddings, FTS, HNSW index |
| 003 | `003_resumes.sql` | Resumes, job matches, vector similarity function |
| 004 | `004_subscriptions.sql` | Stripe subscriptions, billing events, plan sync trigger |
| 005 | `005_usage.sql` | Daily/monthly usage counters, plan limits table, helper functions |
| 006 | `006_chat_sessions.sql` | Chat sessions, messages, saved AI outputs |
| 007 | `007_alerts_notifications.sql` | Job alerts, notifications, recruiter searches + shortlists |
| 008 | `008_seed_data.sql` | Dev seed data (10 sample jobs, 4 test users) |
| 009 | `009_storage_rls.sql` | Supabase Storage buckets + RLS (resumes, avatars) |
| 010 | `010_indexes_and_views.sql` | Composite indexes, materialized views, helper views |

---

## Schema Overview

```
users                 ← Core accounts, plan, role
  └── profiles        ← Public-facing info (username, skills, open-to-work)
  └── resumes         ← Uploaded + parsed resumes (pgvector embeddings)
  └── subscriptions   ← Stripe subscription data
  └── user_usage      ← Daily/monthly usage counters
  └── chat_sessions   ← AI chat history
      └── chat_messages
  └── saved_outputs   ← Cover letters, interview scripts
  └── job_alerts      ← Alert preferences
  └── job_applications ← Application tracker

jobs                  ← Aggregated listings (pgvector embeddings, FTS)
  └── job_matches     ← Pre-computed user ↔ job match scores

recruiter_searches    ← Saved candidate searches (Teams/Enterprise)
recruiter_shortlists  ← Candidate shortlists
notifications         ← In-app + email notification log
billing_events        ← Stripe webhook audit log
plan_limits           ← Feature flags + limits per plan (reference table)
```

---

## Key Decisions

### pgvector for embeddings
Both `jobs.embedding` and `resumes.embedding` use `vector(1536)` (text-embedding-ada-002 / text-embedding-3-small dimensions). An HNSW index (`vector_cosine_ops`) gives sub-millisecond approximate nearest neighbor search at MVP scale, avoiding the cost and complexity of a dedicated vector DB.

### Row Level Security (RLS)
Every table has RLS enabled. The key patterns:

| Pattern | Tables |
|---------|--------|
| "Own data only" | users, resumes, applications, chat_sessions, job_alerts |
| "Public when flagged" | profiles (`is_public = TRUE`), jobs (`status = 'active'`) |
| "Role-gated" | recruiter_searches, recruiter_shortlists → `role IN ('recruiter', 'admin')` |
| "Plan-gated" | recruiter access → `plan IN ('teams', 'enterprise')` |
| "Service role only" | job_matches writes, billing_events writes |

### Triggers
| Trigger | Effect |
|---------|--------|
| `set_updated_at` | Auto-updates `updated_at` on every UPDATE |
| `create_profile_for_user` | Auto-creates an empty profile row on user INSERT |
| `create_usage_for_user` | Auto-creates a usage row on user INSERT |
| `enforce_single_primary_resume` | Ensures only one primary resume per user |
| `sync_user_plan` | Mirrors `subscriptions.plan_id` → `users.plan` on change |
| `sync_usage_plan` | Mirrors `users.plan` → `user_usage.plan` on change |
| `on_message_insert` | Updates `chat_sessions.updated_at` + accumulates token usage |

### Plan Enforcement
- **Application layer**: API middleware calls `check_plan_limit()` before gated endpoints
- **Database layer**: `plan_limits` table stores authoritative limits; `check_plan_limit()` PL/pgSQL function returns `{allowed, used, limit, plan}` — API validates before serving
- **Queue layer**: Celery worker queues separate Pro vs Free tasks with 10× priority ratio

---

## Required Extensions

| Extension | Purpose |
|-----------|---------|
| `uuid-ossp` | UUID generation (`gen_random_uuid()`) |
| `pgcrypto` | `md5()` for content hashing |
| `vector` | pgvector for embedding storage + similarity search |

Enable via Supabase Dashboard → Extensions, or they are created in migrations automatically.

---

## Applying to Production

```bash
# ⚠️ NEVER run 008_seed_data.sql in production — it has a guard, but be careful
supabase db push --linked

# Or apply selectively (skip seed):
for f in supabase/migrations/00{1..7}_*.sql supabase/migrations/009_*.sql supabase/migrations/010_*.sql; do
  psql "$PROD_DATABASE_URL" -f "$f"
done
```

See also: [`docs/architecture.md`](../docs/architecture.md)
