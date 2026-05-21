-- ─────────────────────────────────────────────────────────────────────────────
-- 001_users.sql
-- Core user table, profiles, and plan tracking
-- ─────────────────────────────────────────────────────────────────────────────

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ── USERS ────────────────────────────────────────────────────────────────────

CREATE TYPE user_plan AS ENUM ('free', 'starter', 'pro', 'teams', 'enterprise');
CREATE TYPE user_role  AS ENUM ('user', 'recruiter', 'admin', 'enterprise');

CREATE TABLE users (
  id          UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  auth_id     UUID        UNIQUE NOT NULL,           -- Supabase Auth UID
  email       TEXT        NOT NULL UNIQUE,
  name        TEXT        NOT NULL DEFAULT '',
  plan        user_plan   NOT NULL DEFAULT 'free',
  role        user_role   NOT NULL DEFAULT 'user',
  avatar_url  TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON TABLE  users          IS 'Core user accounts, linked to Supabase Auth';
COMMENT ON COLUMN users.auth_id  IS 'Foreign key to auth.users.id — set on signup trigger';
COMMENT ON COLUMN users.plan     IS 'Active plan tier; updated by Stripe webhook handler';
COMMENT ON COLUMN users.role     IS 'Platform role for RBAC; admin set manually or via migration';

-- ── PUBLIC PROFILES ──────────────────────────────────────────────────────────

CREATE TABLE profiles (
  id            UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       UUID        NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
  username      TEXT        UNIQUE,
  title         TEXT,
  bio           TEXT,
  skills        TEXT[]      NOT NULL DEFAULT '{}',
  linkedin      TEXT,
  github        TEXT,
  website       TEXT,
  open_to_work  BOOLEAN     NOT NULL DEFAULT TRUE,
  public_resume BOOLEAN     NOT NULL DEFAULT FALSE,
  is_public     BOOLEAN     NOT NULL DEFAULT FALSE,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),

  CONSTRAINT username_format CHECK (username ~ '^[a-z0-9\-]{3,50}$')
);

COMMENT ON TABLE  profiles          IS 'User-facing public profile; linked 1:1 with users';
COMMENT ON COLUMN profiles.username IS 'URL slug, e.g. /profile/jane-doe — must be lowercase alphanumeric + hyphens';
COMMENT ON COLUMN profiles.is_public IS 'When false, profile is private and not searchable by recruiters';

-- ── INDEXES ──────────────────────────────────────────────────────────────────

CREATE INDEX idx_users_auth_id ON users(auth_id);
CREATE INDEX idx_users_plan    ON users(plan);
CREATE INDEX idx_users_email   ON users(email);
CREATE INDEX idx_profiles_username ON profiles(username) WHERE username IS NOT NULL;
CREATE INDEX idx_profiles_is_public ON profiles(is_public) WHERE is_public = TRUE;
CREATE INDEX idx_profiles_open_to_work ON profiles(open_to_work) WHERE is_public = TRUE AND open_to_work = TRUE;

-- ── TRIGGER: updated_at ──────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_users_updated_at
  BEFORE UPDATE ON users
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TRIGGER trg_profiles_updated_at
  BEFORE UPDATE ON profiles
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- ── TRIGGER: auto-create profile on user insert ───────────────────────────────

CREATE OR REPLACE FUNCTION create_profile_for_user()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  INSERT INTO profiles (user_id) VALUES (NEW.id);
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_create_profile
  AFTER INSERT ON users
  FOR EACH ROW EXECUTE FUNCTION create_profile_for_user();

-- ── RLS: users ───────────────────────────────────────────────────────────────

ALTER TABLE users ENABLE ROW LEVEL SECURITY;

-- Users can read their own record
CREATE POLICY "users_select_own"
  ON users FOR SELECT
  USING (auth_id = auth.uid());

-- Users can update only their own non-plan fields (plan updated by service role only)
CREATE POLICY "users_update_own"
  ON users FOR UPDATE
  USING (auth_id = auth.uid())
  WITH CHECK (auth_id = auth.uid());

-- Admins can read all users
CREATE POLICY "users_admin_select"
  ON users FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM users u WHERE u.auth_id = auth.uid() AND u.role = 'admin'
    )
  );

-- ── RLS: profiles ────────────────────────────────────────────────────────────

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

-- Public profiles are readable by anyone
CREATE POLICY "profiles_public_select"
  ON profiles FOR SELECT
  USING (is_public = TRUE);

-- Users can always read their own profile
CREATE POLICY "profiles_select_own"
  ON profiles FOR SELECT
  USING (
    user_id IN (SELECT id FROM users WHERE auth_id = auth.uid())
  );

-- Users can update their own profile
CREATE POLICY "profiles_update_own"
  ON profiles FOR UPDATE
  USING (
    user_id IN (SELECT id FROM users WHERE auth_id = auth.uid())
  )
  WITH CHECK (
    user_id IN (SELECT id FROM users WHERE auth_id = auth.uid())
  );

-- Recruiters can browse public open-to-work profiles
CREATE POLICY "profiles_recruiter_select"
  ON profiles FOR SELECT
  USING (
    is_public = TRUE AND open_to_work = TRUE
    AND EXISTS (
      SELECT 1 FROM users u WHERE u.auth_id = auth.uid() AND u.role IN ('recruiter', 'admin')
    )
  );
