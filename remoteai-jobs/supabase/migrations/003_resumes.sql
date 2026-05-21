-- ─────────────────────────────────────────────────────────────────────────────
-- 003_resumes.sql
-- Resume uploads, parsed data, embeddings, and AI match results
-- ─────────────────────────────────────────────────────────────────────────────

-- ── ENUMS ────────────────────────────────────────────────────────────────────

CREATE TYPE resume_status AS ENUM ('uploading', 'processing', 'ready', 'error');

-- ── RESUMES ──────────────────────────────────────────────────────────────────

CREATE TABLE resumes (
  id               UUID          PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id          UUID          NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  label            TEXT          NOT NULL DEFAULT 'My Resume',
  filename         TEXT          NOT NULL,
  storage_path     TEXT,                                -- Supabase Storage path
  status           resume_status NOT NULL DEFAULT 'uploading',
  is_primary       BOOLEAN       NOT NULL DEFAULT FALSE,

  -- Parsed fields (populated by resume-processor worker)
  raw_text         TEXT,
  skills           TEXT[]        NOT NULL DEFAULT '{}',
  experience_years FLOAT,
  education        JSONB         NOT NULL DEFAULT '[]',  -- [{degree, institution, year}]
  job_titles       TEXT[]        NOT NULL DEFAULT '{}',
  summary          TEXT,

  -- AI-generated quality metrics
  health_score     INTEGER CHECK (health_score BETWEEN 0 AND 100),
  suggestions      TEXT[]        NOT NULL DEFAULT '{}',

  -- Embedding for semantic matching
  embedding        vector(1536),

  error_message    TEXT,
  created_at       TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
  updated_at       TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE  resumes              IS 'Uploaded resumes; up to 1 for free users, 5 for Pro';
COMMENT ON COLUMN resumes.is_primary   IS 'Determines which resume is used for AI matching; max 1 per user';
COMMENT ON COLUMN resumes.health_score IS '0–100 AI-generated quality score; NULL until processing completes';
COMMENT ON COLUMN resumes.embedding    IS 'vector(1536) populated by resume-processor worker';

-- ── CONSTRAINT: plan-aware resume limit enforced at application layer ─────────
-- (SQL check not feasible here; enforced in API middleware + DB trigger below)

-- ── JOB MATCHES ──────────────────────────────────────────────────────────────

CREATE TABLE job_matches (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      UUID        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  job_id       UUID        NOT NULL REFERENCES jobs(id) ON DELETE CASCADE,
  resume_id    UUID        REFERENCES resumes(id) ON DELETE SET NULL,
  score        FLOAT       NOT NULL CHECK (score BETWEEN 0 AND 100),
  highlights   TEXT[]      NOT NULL DEFAULT '{}',
  skill_gaps   TEXT[]      NOT NULL DEFAULT '{}',
  tier         TEXT        NOT NULL DEFAULT 'basic', -- 'basic' | 'llm'
  viewed       BOOLEAN     NOT NULL DEFAULT FALSE,
  computed_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),

  UNIQUE (user_id, job_id)
);

COMMENT ON TABLE  job_matches        IS 'Pre-computed AI match scores between users and jobs';
COMMENT ON COLUMN job_matches.score  IS '0–100 match score; higher = stronger fit';
COMMENT ON COLUMN job_matches.tier   IS 'basic = cosine-only; llm = LLM-reranked (Pro)';
COMMENT ON COLUMN job_matches.viewed IS 'TRUE when user has seen this match — used for daily limit tracking on free tier';

-- ── INDEXES ──────────────────────────────────────────────────────────────────

CREATE INDEX idx_resumes_user_id    ON resumes(user_id);
CREATE INDEX idx_resumes_status     ON resumes(status);
CREATE INDEX idx_resumes_is_primary ON resumes(user_id, is_primary) WHERE is_primary = TRUE;

-- HNSW index for resume embeddings
CREATE INDEX idx_resumes_embedding ON resumes USING hnsw (embedding vector_cosine_ops)
  WITH (m = 16, ef_construction = 64);

CREATE INDEX idx_matches_user_score  ON job_matches(user_id, score DESC);
CREATE INDEX idx_matches_job_id      ON job_matches(job_id);
CREATE INDEX idx_matches_computed_at ON job_matches(user_id, computed_at DESC);
CREATE INDEX idx_matches_unviewed    ON job_matches(user_id, viewed) WHERE viewed = FALSE;

-- ── TRIGGERS ─────────────────────────────────────────────────────────────────

CREATE TRIGGER trg_resumes_updated_at
  BEFORE UPDATE ON resumes
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Ensure only one primary resume per user
CREATE OR REPLACE FUNCTION enforce_single_primary_resume()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.is_primary = TRUE THEN
    UPDATE resumes
    SET    is_primary = FALSE
    WHERE  user_id = NEW.user_id
    AND    id != NEW.id
    AND    is_primary = TRUE;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_single_primary_resume
  BEFORE INSERT OR UPDATE ON resumes
  FOR EACH ROW
  WHEN (NEW.is_primary = TRUE)
  EXECUTE FUNCTION enforce_single_primary_resume();

-- ── RLS: resumes ─────────────────────────────────────────────────────────────

ALTER TABLE resumes ENABLE ROW LEVEL SECURITY;

CREATE POLICY "resumes_select_own"
  ON resumes FOR SELECT
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "resumes_insert_own"
  ON resumes FOR INSERT
  WITH CHECK (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "resumes_update_own"
  ON resumes FOR UPDATE
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()))
  WITH CHECK (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "resumes_delete_own"
  ON resumes FOR DELETE
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

-- Recruiters can view public resumes of open-to-work candidates (Teams+ only)
CREATE POLICY "resumes_recruiter_select"
  ON resumes FOR SELECT
  USING (
    EXISTS (
      SELECT 1
      FROM   profiles p
      JOIN   users u ON u.id = p.user_id
      WHERE  p.user_id = resumes.user_id
      AND    p.public_resume = TRUE
      AND    p.is_public = TRUE
    )
    AND EXISTS (
      SELECT 1 FROM users u2
      WHERE u2.auth_id = auth.uid()
      AND   u2.role IN ('recruiter', 'admin')
      AND   u2.plan IN ('teams', 'enterprise')
    )
  );

-- ── RLS: job_matches ─────────────────────────────────────────────────────────

ALTER TABLE job_matches ENABLE ROW LEVEL SECURITY;

CREATE POLICY "matches_select_own"
  ON job_matches FOR SELECT
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

-- Service role handles all writes (worker inserts scores via service role key)

-- ── FUNCTION: match_resume_to_jobs ───────────────────────────────────────────

CREATE OR REPLACE FUNCTION match_resume_to_jobs(
  p_resume_id     UUID,
  match_threshold FLOAT DEFAULT 0.5,
  match_count     INT   DEFAULT 50
)
RETURNS TABLE (
  job_id   UUID,
  title    TEXT,
  company  TEXT,
  score    FLOAT
)
LANGUAGE SQL STABLE SECURITY DEFINER AS $$
  SELECT
    j.id     AS job_id,
    j.title,
    j.company,
    1 - (j.embedding <=> r.embedding) AS score
  FROM  jobs    j,
        resumes r
  WHERE r.id = p_resume_id
    AND j.status    = 'active'
    AND j.embedding IS NOT NULL
    AND r.embedding IS NOT NULL
    AND 1 - (j.embedding <=> r.embedding) > match_threshold
  ORDER BY j.embedding <=> r.embedding
  LIMIT match_count;
$$;
