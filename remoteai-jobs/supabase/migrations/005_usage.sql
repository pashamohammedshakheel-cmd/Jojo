-- ─────────────────────────────────────────────────────────────────────────────
-- 005_usage.sql
-- Per-user daily and monthly usage tracking for plan limit enforcement
-- ─────────────────────────────────────────────────────────────────────────────

-- ── USER_USAGE ───────────────────────────────────────────────────────────────

CREATE TABLE user_usage (
  id                    UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id               UUID        NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
  plan                  user_plan   NOT NULL DEFAULT 'free',

  -- Daily counters (reset at midnight UTC by Celery Beat task)
  daily_job_matches     INTEGER     NOT NULL DEFAULT 0 CHECK (daily_job_matches >= 0),
  daily_chat_messages   INTEGER     NOT NULL DEFAULT 0 CHECK (daily_chat_messages >= 0),
  daily_cover_letters   INTEGER     NOT NULL DEFAULT 0 CHECK (daily_cover_letters >= 0),
  daily_matches_viewed  INTEGER     NOT NULL DEFAULT 0 CHECK (daily_matches_viewed >= 0),
  daily_auto_applies    INTEGER     NOT NULL DEFAULT 0 CHECK (daily_auto_applies >= 0),

  -- Monthly counters (reset on billing cycle)
  monthly_tokens        INTEGER     NOT NULL DEFAULT 0 CHECK (monthly_tokens >= 0),
  monthly_cover_letters INTEGER     NOT NULL DEFAULT 0 CHECK (monthly_cover_letters >= 0),
  monthly_api_calls     INTEGER     NOT NULL DEFAULT 0 CHECK (monthly_api_calls >= 0),

  -- Lifetime counters (never reset)
  total_matches_viewed  INTEGER     NOT NULL DEFAULT 0,
  total_resumes_uploaded INTEGER    NOT NULL DEFAULT 0,
  total_applications    INTEGER     NOT NULL DEFAULT 0,

  last_reset_daily      DATE        NOT NULL DEFAULT CURRENT_DATE,
  last_reset_monthly    DATE        NOT NULL DEFAULT date_trunc('month', CURRENT_DATE)::DATE,
  updated_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE  user_usage                  IS 'Daily/monthly usage counters per user; enforces free-tier limits';
COMMENT ON COLUMN user_usage.daily_job_matches IS 'Incremented each time a match is revealed; free tier limit = 5';
COMMENT ON COLUMN user_usage.monthly_tokens    IS 'LLM tokens consumed this month; soft limit on free tier';
COMMENT ON COLUMN user_usage.last_reset_daily  IS 'Date of last daily counter reset; used by reset task to detect missed resets';

-- ── PLAN LIMITS REFERENCE TABLE ───────────────────────────────────────────────

CREATE TABLE plan_limits (
  plan                 user_plan PRIMARY KEY,
  daily_job_matches    INTEGER   NOT NULL,   -- -1 = unlimited
  daily_chat_messages  INTEGER   NOT NULL,
  daily_cover_letters  INTEGER   NOT NULL,
  monthly_tokens       INTEGER   NOT NULL,   -- -1 = unlimited
  resume_upload_max    INTEGER   NOT NULL,
  auto_apply           BOOLEAN   NOT NULL DEFAULT FALSE,
  interview_simulator  BOOLEAN   NOT NULL DEFAULT FALSE,
  salary_predictions   BOOLEAN   NOT NULL DEFAULT FALSE,
  recruiter_access     BOOLEAN   NOT NULL DEFAULT FALSE
);

INSERT INTO plan_limits VALUES
  ('free',       5,   10,  0,    100000,  1,  FALSE, FALSE, FALSE, FALSE),
  ('starter',    50,  50,  10,   500000,  1,  FALSE, FALSE, FALSE, FALSE),
  ('pro',        -1,  -1,  -1,   -1,      5,  TRUE,  TRUE,  TRUE,  FALSE),
  ('teams',      -1,  -1,  -1,   -1,      10, TRUE,  TRUE,  TRUE,  TRUE),
  ('enterprise', -1,  -1,  -1,   -1,      -1, TRUE,  TRUE,  TRUE,  TRUE);

COMMENT ON TABLE  plan_limits              IS 'Source-of-truth for feature flags and limits per plan; read by API middleware';
COMMENT ON COLUMN plan_limits.daily_job_matches IS '-1 means unlimited; positive integer is the daily ceiling';

-- ── INDEXES ──────────────────────────────────────────────────────────────────

CREATE INDEX idx_user_usage_user_id ON user_usage(user_id);
CREATE INDEX idx_user_usage_plan    ON user_usage(plan);

-- ── TRIGGERS ─────────────────────────────────────────────────────────────────

CREATE TRIGGER trg_user_usage_updated_at
  BEFORE UPDATE ON user_usage
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Auto-create usage row when a user is created
CREATE OR REPLACE FUNCTION create_usage_for_user()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  INSERT INTO user_usage (user_id, plan)
  VALUES (NEW.id, NEW.plan)
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_create_usage
  AFTER INSERT ON users
  FOR EACH ROW EXECUTE FUNCTION create_usage_for_user();

-- Sync plan column in usage table when user plan changes
CREATE OR REPLACE FUNCTION sync_usage_plan()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  IF NEW.plan IS DISTINCT FROM OLD.plan THEN
    UPDATE user_usage SET plan = NEW.plan WHERE user_id = NEW.id;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_sync_usage_plan
  AFTER UPDATE OF plan ON users
  FOR EACH ROW EXECUTE FUNCTION sync_usage_plan();

-- ── RLS ──────────────────────────────────────────────────────────────────────

ALTER TABLE user_usage  ENABLE ROW LEVEL SECURITY;
ALTER TABLE plan_limits ENABLE ROW LEVEL SECURITY;

CREATE POLICY "usage_select_own"
  ON user_usage FOR SELECT
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

-- plan_limits is public (read-only reference table)
CREATE POLICY "plan_limits_public_select"
  ON plan_limits FOR SELECT
  USING (TRUE);

-- ── FUNCTIONS: usage helpers ──────────────────────────────────────────────────

-- Increment daily chat message count; called by chat API after successful response
CREATE OR REPLACE FUNCTION increment_chat_usage(p_user_id UUID)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  INSERT INTO user_usage (user_id, daily_chat_messages, total_matches_viewed)
  VALUES (p_user_id, 1, 0)
  ON CONFLICT (user_id) DO UPDATE
    SET daily_chat_messages = user_usage.daily_chat_messages + 1,
        updated_at = NOW();
END;
$$;

-- Increment daily match view count; called when user reveals a match
CREATE OR REPLACE FUNCTION increment_match_view(p_user_id UUID)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  INSERT INTO user_usage (user_id, daily_matches_viewed, total_matches_viewed)
  VALUES (p_user_id, 1, 1)
  ON CONFLICT (user_id) DO UPDATE
    SET daily_matches_viewed = user_usage.daily_matches_viewed + 1,
        total_matches_viewed = user_usage.total_matches_viewed + 1,
        updated_at = NOW();
END;
$$;

-- Reset all daily counters; called by Celery Beat at midnight UTC
CREATE OR REPLACE FUNCTION reset_daily_usage()
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
  rows_updated INTEGER;
BEGIN
  UPDATE user_usage
  SET
    daily_job_matches     = 0,
    daily_chat_messages   = 0,
    daily_cover_letters   = 0,
    daily_matches_viewed  = 0,
    daily_auto_applies    = 0,
    last_reset_daily      = CURRENT_DATE,
    updated_at            = NOW()
  WHERE last_reset_daily < CURRENT_DATE;

  GET DIAGNOSTICS rows_updated = ROW_COUNT;
  RETURN rows_updated;
END;
$$;

-- Check if a user is within plan limits for a given feature
CREATE OR REPLACE FUNCTION check_plan_limit(
  p_user_id UUID,
  p_feature TEXT   -- 'job_matches' | 'chat_messages' | 'cover_letters'
)
RETURNS JSONB LANGUAGE plpgsql STABLE SECURITY DEFINER AS $$
DECLARE
  v_usage     user_usage%ROWTYPE;
  v_limits    plan_limits%ROWTYPE;
  v_used      INTEGER;
  v_limit     INTEGER;
  v_allowed   BOOLEAN;
BEGIN
  SELECT * INTO v_usage  FROM user_usage  WHERE user_id = p_user_id;
  SELECT * INTO v_limits FROM plan_limits WHERE plan    = v_usage.plan;

  CASE p_feature
    WHEN 'job_matches'    THEN v_used := v_usage.daily_job_matches;   v_limit := v_limits.daily_job_matches;
    WHEN 'chat_messages'  THEN v_used := v_usage.daily_chat_messages; v_limit := v_limits.daily_chat_messages;
    WHEN 'cover_letters'  THEN v_used := v_usage.daily_cover_letters; v_limit := v_limits.daily_cover_letters;
    ELSE RETURN jsonb_build_object('allowed', TRUE, 'reason', 'unknown_feature');
  END CASE;

  v_allowed := (v_limit = -1) OR (v_used < v_limit);

  RETURN jsonb_build_object(
    'allowed', v_allowed,
    'used',    v_used,
    'limit',   v_limit,
    'plan',    v_usage.plan
  );
END;
$$;
