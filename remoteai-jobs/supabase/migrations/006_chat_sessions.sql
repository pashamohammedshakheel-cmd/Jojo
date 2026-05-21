-- ─────────────────────────────────────────────────────────────────────────────
-- 006_chat_sessions.sql
-- AI chat session history and saved outputs (cover letters, interview scripts)
-- ─────────────────────────────────────────────────────────────────────────────

-- ── CHAT SESSIONS ────────────────────────────────────────────────────────────

CREATE TYPE chat_context AS ENUM ('general', 'resume', 'job', 'interview', 'negotiation');
CREATE TYPE chat_role    AS ENUM ('user', 'assistant', 'system');

CREATE TABLE chat_sessions (
  id          UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID         NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  title       TEXT         NOT NULL DEFAULT 'New Chat',
  context     chat_context NOT NULL DEFAULT 'general',
  context_id  UUID,                                  -- Resume ID or Job ID providing context
  model_used  TEXT,                                  -- Last model used in this session
  archived    BOOLEAN      NOT NULL DEFAULT FALSE,
  created_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

-- ── CHAT MESSAGES ─────────────────────────────────────────────────────────────

CREATE TABLE chat_messages (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id   UUID        NOT NULL REFERENCES chat_sessions(id) ON DELETE CASCADE,
  user_id      UUID        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role         chat_role   NOT NULL,
  content      TEXT        NOT NULL,
  tokens_used  INTEGER     NOT NULL DEFAULT 0,
  model        TEXT,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE  chat_messages              IS 'Individual messages in a chat session';
COMMENT ON COLUMN chat_messages.tokens_used  IS 'Token count for this message; accumulated for monthly usage tracking';

-- ── SAVED AI OUTPUTS ─────────────────────────────────────────────────────────

CREATE TYPE saved_output_type AS ENUM (
  'cover_letter',
  'resume_suggestion',
  'interview_answer',
  'negotiation_script',
  'skill_plan'
);

CREATE TABLE saved_outputs (
  id          UUID              PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID              NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  type        saved_output_type NOT NULL,
  title       TEXT              NOT NULL,
  content     TEXT              NOT NULL,
  job_id      UUID              REFERENCES jobs(id) ON DELETE SET NULL,
  session_id  UUID              REFERENCES chat_sessions(id) ON DELETE SET NULL,
  created_at  TIMESTAMPTZ       NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ       NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE saved_outputs IS 'AI-generated content saved by the user — cover letters, interview answers, etc.';

-- ── INDEXES ──────────────────────────────────────────────────────────────────

CREATE INDEX idx_sessions_user_id   ON chat_sessions(user_id, created_at DESC);
CREATE INDEX idx_sessions_archived  ON chat_sessions(user_id, archived) WHERE archived = FALSE;
CREATE INDEX idx_messages_session   ON chat_messages(session_id, created_at ASC);
CREATE INDEX idx_messages_user_id   ON chat_messages(user_id);
CREATE INDEX idx_saved_outputs_user ON saved_outputs(user_id, type, created_at DESC);
CREATE INDEX idx_saved_outputs_job  ON saved_outputs(job_id) WHERE job_id IS NOT NULL;

-- ── TRIGGERS ─────────────────────────────────────────────────────────────────

CREATE TRIGGER trg_sessions_updated_at
  BEFORE UPDATE ON chat_sessions
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_saved_outputs_updated_at
  BEFORE UPDATE ON saved_outputs
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Update session updated_at and accumulate tokens on new message
CREATE OR REPLACE FUNCTION on_message_insert()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  UPDATE chat_sessions SET updated_at = NOW() WHERE id = NEW.session_id;

  -- Accumulate token usage for monthly tracking
  IF NEW.tokens_used > 0 THEN
    UPDATE user_usage
    SET    monthly_tokens = monthly_tokens + NEW.tokens_used,
           updated_at     = NOW()
    WHERE  user_id = NEW.user_id;
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_on_message_insert
  AFTER INSERT ON chat_messages
  FOR EACH ROW EXECUTE FUNCTION on_message_insert();

-- ── RLS ──────────────────────────────────────────────────────────────────────

ALTER TABLE chat_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE chat_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE saved_outputs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "sessions_select_own"
  ON chat_sessions FOR SELECT
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "sessions_insert_own"
  ON chat_sessions FOR INSERT
  WITH CHECK (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "sessions_update_own"
  ON chat_sessions FOR UPDATE
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()))
  WITH CHECK (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "sessions_delete_own"
  ON chat_sessions FOR DELETE
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "messages_select_own"
  ON chat_messages FOR SELECT
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "messages_insert_own"
  ON chat_messages FOR INSERT
  WITH CHECK (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

CREATE POLICY "saved_outputs_all_own"
  ON saved_outputs FOR ALL
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()))
  WITH CHECK (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));
