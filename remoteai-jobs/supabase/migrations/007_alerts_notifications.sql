-- ─────────────────────────────────────────────────────────────────────────────
-- 007_alerts_notifications.sql
-- Job alert preferences, notification log, and recruiter saved searches
-- ─────────────────────────────────────────────────────────────────────────────

-- ── JOB ALERTS ───────────────────────────────────────────────────────────────

CREATE TYPE alert_frequency AS ENUM ('immediate', 'daily', 'weekly');
CREATE TYPE alert_channel   AS ENUM ('email', 'slack', 'discord', 'webhook');

CREATE TABLE job_alerts (
  id           UUID            PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      UUID            NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  name         TEXT            NOT NULL DEFAULT 'My Alert',
  keywords     TEXT[]          NOT NULL DEFAULT '{}',
  categories   TEXT[]          NOT NULL DEFAULT '{}',
  salary_min   INTEGER,
  tags         TEXT[]          NOT NULL DEFAULT '{}',
  frequency    alert_frequency NOT NULL DEFAULT 'daily',
  channel      alert_channel   NOT NULL DEFAULT 'email',
  webhook_url  TEXT,                                  -- For Slack/Discord/custom webhooks (Pro+)
  is_active    BOOLEAN         NOT NULL DEFAULT TRUE,
  last_sent_at TIMESTAMPTZ,
  created_at   TIMESTAMPTZ     NOT NULL DEFAULT NOW(),
  updated_at   TIMESTAMPTZ     NOT NULL DEFAULT NOW(),

  CONSTRAINT webhook_requires_url CHECK (
    channel != 'webhook' OR webhook_url IS NOT NULL
  ),
  CONSTRAINT immediate_requires_pro CHECK (
    -- Enforced at application layer; here for documentation
    TRUE
  )
);

COMMENT ON TABLE  job_alerts           IS 'User-configured job alert subscriptions';
COMMENT ON COLUMN job_alerts.frequency IS 'immediate requires Pro/Teams plan; daily/weekly available to all';
COMMENT ON COLUMN job_alerts.webhook_url IS 'Slack/Discord/custom webhook URL; Pro+ only';

-- ── NOTIFICATIONS ────────────────────────────────────────────────────────────

CREATE TYPE notification_type AS ENUM (
  'new_matches',
  'alert_digest',
  'application_status',
  'plan_upgraded',
  'plan_canceled',
  'trial_ending',
  'resume_processed',
  'score_updated',
  'system'
);

CREATE TABLE notifications (
  id          UUID              PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID              NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  type        notification_type NOT NULL,
  title       TEXT              NOT NULL,
  body        TEXT              NOT NULL,
  action_url  TEXT,
  read        BOOLEAN           NOT NULL DEFAULT FALSE,
  sent_email  BOOLEAN           NOT NULL DEFAULT FALSE,
  metadata    JSONB             NOT NULL DEFAULT '{}',
  created_at  TIMESTAMPTZ       NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE notifications IS 'In-app and email notification log';

-- ── RECRUITER SAVED SEARCHES ─────────────────────────────────────────────────

CREATE TABLE recruiter_searches (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  recruiter_id UUID        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  name         TEXT        NOT NULL,
  filters      JSONB       NOT NULL DEFAULT '{}',    -- {skills, min_exp, salary_min, ...}
  result_count INTEGER     NOT NULL DEFAULT 0,
  last_run_at  TIMESTAMPTZ,
  is_shared    BOOLEAN     NOT NULL DEFAULT FALSE,   -- Shared with team (Teams plan)
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE recruiter_searches IS 'Saved candidate search filters for recruiters (Teams/Enterprise)';

-- ── RECRUITER SHORTLISTS ──────────────────────────────────────────────────────

CREATE TABLE recruiter_shortlists (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  recruiter_id UUID        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  candidate_id UUID        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  search_id    UUID        REFERENCES recruiter_searches(id) ON DELETE SET NULL,
  notes        TEXT,
  contacted    BOOLEAN     NOT NULL DEFAULT FALSE,
  contacted_at TIMESTAMPTZ,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),

  UNIQUE (recruiter_id, candidate_id)
);

-- ── INDEXES ──────────────────────────────────────────────────────────────────

CREATE INDEX idx_alerts_user_id   ON job_alerts(user_id);
CREATE INDEX idx_alerts_active    ON job_alerts(user_id, is_active) WHERE is_active = TRUE;
CREATE INDEX idx_alerts_frequency ON job_alerts(frequency, last_sent_at);

CREATE INDEX idx_notifications_user   ON notifications(user_id, read, created_at DESC);
CREATE INDEX idx_notifications_unread ON notifications(user_id) WHERE read = FALSE;
CREATE INDEX idx_notifications_type   ON notifications(type, created_at DESC);

CREATE INDEX idx_recruiter_searches_id ON recruiter_searches(recruiter_id);
CREATE INDEX idx_shortlists_recruiter  ON recruiter_shortlists(recruiter_id);
CREATE INDEX idx_shortlists_candidate  ON recruiter_shortlists(candidate_id);

-- ── TRIGGERS ─────────────────────────────────────────────────────────────────

CREATE TRIGGER trg_alerts_updated_at
  BEFORE UPDATE ON job_alerts
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_searches_updated_at
  BEFORE UPDATE ON recruiter_searches
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- ── RLS ──────────────────────────────────────────────────────────────────────

ALTER TABLE job_alerts          ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications       ENABLE ROW LEVEL SECURITY;
ALTER TABLE recruiter_searches  ENABLE ROW LEVEL SECURITY;
ALTER TABLE recruiter_shortlists ENABLE ROW LEVEL SECURITY;

CREATE POLICY "alerts_all_own"
  ON job_alerts FOR ALL
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()))
  WITH CHECK (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "notifications_select_own"
  ON notifications FOR SELECT
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "notifications_update_own"
  ON notifications FOR UPDATE
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()))
  WITH CHECK (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "searches_own"
  ON recruiter_searches FOR ALL
  USING (recruiter_id IN (SELECT id FROM users WHERE auth_id = auth.uid()))
  WITH CHECK (recruiter_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

-- Team members can view shared searches within the same org (simplified: same plan + recruiter role)
CREATE POLICY "searches_team_select"
  ON recruiter_searches FOR SELECT
  USING (
    is_shared = TRUE
    AND EXISTS (
      SELECT 1 FROM users u
      WHERE u.auth_id = auth.uid()
      AND   u.role IN ('recruiter', 'admin')
      AND   u.plan IN ('teams', 'enterprise')
    )
  );

CREATE POLICY "shortlists_own"
  ON recruiter_shortlists FOR ALL
  USING (recruiter_id IN (SELECT id FROM users WHERE auth_id = auth.uid()))
  WITH CHECK (recruiter_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));
