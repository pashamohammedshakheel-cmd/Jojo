-- ─────────────────────────────────────────────────────────────────────────────
-- 004_subscriptions.sql
-- Stripe subscriptions, billing history, and plan enforcement
-- ─────────────────────────────────────────────────────────────────────────────

-- ── ENUMS ────────────────────────────────────────────────────────────────────

CREATE TYPE subscription_status AS ENUM (
  'trialing',
  'active',
  'past_due',
  'canceled',
  'unpaid',
  'paused'
);

CREATE TYPE billing_cycle AS ENUM ('monthly', 'yearly');

-- ── SUBSCRIPTIONS ────────────────────────────────────────────────────────────

CREATE TABLE subscriptions (
  id                      UUID                PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id                 UUID                NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
  plan_id                 user_plan           NOT NULL DEFAULT 'free',
  status                  subscription_status NOT NULL DEFAULT 'active',
  billing_cycle           billing_cycle       NOT NULL DEFAULT 'monthly',

  -- Stripe identifiers
  stripe_customer_id      TEXT                UNIQUE,
  stripe_subscription_id  TEXT                UNIQUE,
  stripe_price_id         TEXT,

  -- Dates
  trial_start             TIMESTAMPTZ,
  trial_end               TIMESTAMPTZ,
  current_period_start    TIMESTAMPTZ,
  current_period_end      TIMESTAMPTZ,
  canceled_at             TIMESTAMPTZ,

  -- Seats (Teams plan)
  seat_count              INTEGER             NOT NULL DEFAULT 1 CHECK (seat_count >= 1),

  created_at              TIMESTAMPTZ         NOT NULL DEFAULT NOW(),
  updated_at              TIMESTAMPTZ         NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE  subscriptions                    IS 'One subscription record per user; free users have implicit free subscription';
COMMENT ON COLUMN subscriptions.stripe_customer_id IS 'Stripe Customer ID (cus_xxx); NULL for free users';
COMMENT ON COLUMN subscriptions.seat_count         IS 'Only relevant for Teams plan; default 1 for individuals';

-- ── BILLING EVENTS ───────────────────────────────────────────────────────────

CREATE TABLE billing_events (
  id               UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id          UUID        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  stripe_event_id  TEXT        NOT NULL UNIQUE,     -- Stripe event ID for idempotency
  event_type       TEXT        NOT NULL,             -- e.g. 'invoice.paid'
  amount_cents     INTEGER,
  currency         TEXT        DEFAULT 'usd',
  metadata         JSONB       NOT NULL DEFAULT '{}',
  processed_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE  billing_events                  IS 'Audit log of Stripe webhook events; used for idempotency and billing history';
COMMENT ON COLUMN billing_events.stripe_event_id  IS 'Checked before processing to prevent double-handling';

-- ── INDEXES ──────────────────────────────────────────────────────────────────

CREATE INDEX idx_subscriptions_user_id            ON subscriptions(user_id);
CREATE INDEX idx_subscriptions_stripe_customer    ON subscriptions(stripe_customer_id);
CREATE INDEX idx_subscriptions_stripe_sub         ON subscriptions(stripe_subscription_id);
CREATE INDEX idx_subscriptions_status             ON subscriptions(status);
CREATE INDEX idx_billing_events_user_id           ON billing_events(user_id);
CREATE INDEX idx_billing_events_stripe_event_id   ON billing_events(stripe_event_id);
CREATE INDEX idx_billing_events_processed_at      ON billing_events(processed_at DESC);

-- ── TRIGGERS ─────────────────────────────────────────────────────────────────

CREATE TRIGGER trg_subscriptions_updated_at
  BEFORE UPDATE ON subscriptions
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Sync plan on users table when subscription plan changes
CREATE OR REPLACE FUNCTION sync_user_plan()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  IF NEW.plan_id IS DISTINCT FROM OLD.plan_id OR NEW.status IS DISTINCT FROM OLD.status THEN
    UPDATE users
    SET    plan = CASE
                   WHEN NEW.status IN ('active', 'trialing') THEN NEW.plan_id
                   ELSE 'free'
                 END
    WHERE  id = NEW.user_id;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_sync_user_plan
  AFTER UPDATE ON subscriptions
  FOR EACH ROW EXECUTE FUNCTION sync_user_plan();

-- ── RLS: subscriptions ───────────────────────────────────────────────────────

ALTER TABLE subscriptions ENABLE ROW LEVEL SECURITY;

CREATE POLICY "subscriptions_select_own"
  ON subscriptions FOR SELECT
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

-- All writes come from service role (Stripe webhook handler)

-- ── RLS: billing_events ──────────────────────────────────────────────────────

ALTER TABLE billing_events ENABLE ROW LEVEL SECURITY;

CREATE POLICY "billing_events_select_own"
  ON billing_events FOR SELECT
  USING (user_id IN (SELECT id FROM users WHERE auth_id = auth.uid()));

-- Admins can view all billing events
CREATE POLICY "billing_events_admin_select"
  ON billing_events FOR SELECT
  USING (
    EXISTS (SELECT 1 FROM users u WHERE u.auth_id = auth.uid() AND u.role = 'admin')
  );

-- ── FUNCTION: get_active_plan ─────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION get_user_plan(p_user_id UUID)
RETURNS user_plan
LANGUAGE SQL STABLE SECURITY DEFINER AS $$
  SELECT COALESCE(
    (
      SELECT s.plan_id
      FROM   subscriptions s
      WHERE  s.user_id = p_user_id
      AND    s.status IN ('active', 'trialing')
      LIMIT  1
    ),
    'free'::user_plan
  );
$$;
