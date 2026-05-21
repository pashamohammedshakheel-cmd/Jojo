-- ─────────────────────────────────────────────────────────────────────────────
-- 002_jobs.sql
-- Job listings, sources, categories, and pgvector embeddings
-- ─────────────────────────────────────────────────────────────────────────────

-- Enable pgvector for semantic search
CREATE EXTENSION IF NOT EXISTS vector;

-- ── ENUMS ────────────────────────────────────────────────────────────────────

CREATE TYPE job_status AS ENUM ('active', 'expired', 'draft', 'removed');
CREATE TYPE job_source AS ENUM ('remotive', 'remoteok', 'weworkremotely', 'hnhiring', 'manual', 'api', 'other');

-- ── JOBS ─────────────────────────────────────────────────────────────────────

CREATE TABLE jobs (
  id                  UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  title               TEXT        NOT NULL,
  company             TEXT        NOT NULL,
  location            TEXT        NOT NULL DEFAULT 'Remote',
  description         TEXT        NOT NULL DEFAULT '',
  apply_url           TEXT        NOT NULL,
  content_hash        TEXT        NOT NULL UNIQUE,     -- SHA-256 of title|company|url
  source              job_source  NOT NULL DEFAULT 'other',
  status              job_status  NOT NULL DEFAULT 'active',
  remote_verified     BOOLEAN     NOT NULL DEFAULT FALSE,
  verification_status TEXT        NOT NULL DEFAULT 'pending',
  salary_min          INTEGER,                          -- Annual USD
  salary_max          INTEGER,
  currency            TEXT        NOT NULL DEFAULT 'USD',
  tags                TEXT[]      NOT NULL DEFAULT '{}',
  category            TEXT,
  embedding           vector(1536),                     -- text-embedding-ada-002 / 3-small
  posted_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at          TIMESTAMPTZ,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),

  CONSTRAINT salary_range_valid CHECK (
    salary_min IS NULL OR salary_max IS NULL OR salary_min <= salary_max
  ),
  CONSTRAINT salary_positive CHECK (
    (salary_min IS NULL OR salary_min > 0) AND
    (salary_max IS NULL OR salary_max > 0)
  )
);

COMMENT ON TABLE  jobs             IS 'Aggregated remote job listings from multiple sources';
COMMENT ON COLUMN jobs.content_hash IS 'Dedup key; prevents re-ingesting the same listing';
COMMENT ON COLUMN jobs.embedding    IS 'vector(1536) for pgvector similarity search; NULL until embed_job worker runs';
COMMENT ON COLUMN jobs.remote_verified IS 'True after verification worker confirms genuinely remote';

-- ── JOB APPLICATIONS (user-submitted) ────────────────────────────────────────

CREATE TYPE application_status AS ENUM ('saved', 'applied', 'interviewing', 'offer', 'rejected', 'withdrawn');

CREATE TABLE job_applications (
  id          UUID               PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID               NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  job_id      UUID               NOT NULL REFERENCES jobs(id) ON DELETE SET NULL,
  status      application_status NOT NULL DEFAULT 'saved',
  notes       TEXT,
  applied_at  TIMESTAMPTZ,
  created_at  TIMESTAMPTZ        NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ        NOT NULL DEFAULT NOW(),

  UNIQUE (user_id, job_id)
);

-- ── INDEXES ──────────────────────────────────────────────────────────────────

CREATE INDEX idx_jobs_status      ON jobs(status);
CREATE INDEX idx_jobs_posted_at   ON jobs(posted_at DESC) WHERE status = 'active';
CREATE INDEX idx_jobs_remote      ON jobs(remote_verified) WHERE status = 'active' AND remote_verified = TRUE;
CREATE INDEX idx_jobs_source      ON jobs(source);
CREATE INDEX idx_jobs_tags        ON jobs USING GIN(tags);
CREATE INDEX idx_jobs_category    ON jobs(category) WHERE category IS NOT NULL;
CREATE INDEX idx_jobs_salary      ON jobs(salary_min, salary_max) WHERE salary_min IS NOT NULL;
CREATE INDEX idx_jobs_content_hash ON jobs(content_hash);

-- HNSW index for fast approximate nearest neighbor search on embeddings
CREATE INDEX idx_jobs_embedding ON jobs USING hnsw (embedding vector_cosine_ops)
  WITH (m = 16, ef_construction = 64);

CREATE INDEX idx_applications_user ON job_applications(user_id);
CREATE INDEX idx_applications_job  ON job_applications(job_id);
CREATE INDEX idx_applications_status ON job_applications(user_id, status);

-- ── FTS: full-text search on job title + company ──────────────────────────────

ALTER TABLE jobs ADD COLUMN IF NOT EXISTS search_tsv tsvector
  GENERATED ALWAYS AS (
    to_tsvector('english', coalesce(title, '') || ' ' || coalesce(company, '') || ' ' || coalesce(description, ''))
  ) STORED;

CREATE INDEX idx_jobs_fts ON jobs USING GIN(search_tsv);

-- ── TRIGGERS ─────────────────────────────────────────────────────────────────

CREATE TRIGGER trg_jobs_updated_at
  BEFORE UPDATE ON jobs
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_applications_updated_at
  BEFORE UPDATE ON job_applications
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- ── RLS: jobs ────────────────────────────────────────────────────────────────

ALTER TABLE jobs ENABLE ROW LEVEL SECURITY;

-- Everyone can read active jobs
CREATE POLICY "jobs_public_select"
  ON jobs FOR SELECT
  USING (status = 'active');

-- Service role (workers) can insert/update jobs
-- (No RLS policy needed — service role bypasses RLS)

-- ── RLS: job_applications ────────────────────────────────────────────────────

ALTER TABLE job_applications ENABLE ROW LEVEL SECURITY;

CREATE POLICY "applications_select_own"
  ON job_applications FOR SELECT
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "applications_insert_own"
  ON job_applications FOR INSERT
  WITH CHECK (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "applications_update_own"
  ON job_applications FOR UPDATE
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()))
  WITH CHECK (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "applications_delete_own"
  ON job_applications FOR DELETE
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

-- ── FUNCTION: vector similarity search ───────────────────────────────────────

CREATE OR REPLACE FUNCTION match_jobs(
  query_embedding vector(1536),
  match_threshold FLOAT DEFAULT 0.5,
  match_count     INT   DEFAULT 50
)
RETURNS TABLE (
  id       UUID,
  title    TEXT,
  company  TEXT,
  tags     TEXT[],
  score    FLOAT
)
LANGUAGE SQL STABLE AS $$
  SELECT
    j.id,
    j.title,
    j.company,
    j.tags,
    1 - (j.embedding <=> query_embedding) AS score
  FROM jobs j
  WHERE
    j.status = 'active'
    AND j.embedding IS NOT NULL
    AND 1 - (j.embedding <=> query_embedding) > match_threshold
  ORDER BY j.embedding <=> query_embedding
  LIMIT match_count;
$$;

COMMENT ON FUNCTION match_jobs IS 'Cosine similarity search over job embeddings using pgvector';
