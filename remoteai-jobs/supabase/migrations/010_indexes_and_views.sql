-- ─────────────────────────────────────────────────────────────────────────────
-- 010_indexes_and_views.sql
-- Additional composite indexes, materialized views, and helper views
-- ─────────────────────────────────────────────────────────────────────────────

-- ── ADDITIONAL COMPOSITE INDEXES ──────────────────────────────────────────────

-- Fast dashboard load: user's top matches with job details
CREATE INDEX idx_matches_dashboard
  ON job_matches(user_id, score DESC, viewed)
  INCLUDE (job_id, highlights, skill_gaps, computed_at);

-- Job feed sorted by freshness + remote verified
CREATE INDEX idx_jobs_feed
  ON jobs(status, remote_verified, posted_at DESC)
  WHERE status = 'active';

-- Recruiter search: open-to-work public profiles with skills
CREATE INDEX idx_profiles_recruiter_search
  ON profiles USING GIN(skills)
  WHERE is_public = TRUE AND open_to_work = TRUE;

-- Alert delivery: find alerts due for sending
CREATE INDEX idx_alerts_due
  ON job_alerts(frequency, last_sent_at, is_active)
  WHERE is_active = TRUE;

-- ── VIEW: active_matches_with_jobs ────────────────────────────────────────────

CREATE OR REPLACE VIEW active_matches_with_jobs AS
SELECT
  m.id            AS match_id,
  m.user_id,
  m.score,
  m.highlights,
  m.skill_gaps,
  m.tier,
  m.viewed,
  m.computed_at,
  j.id            AS job_id,
  j.title,
  j.company,
  j.location,
  j.salary_min,
  j.salary_max,
  j.currency,
  j.tags,
  j.remote_verified,
  j.apply_url,
  j.posted_at
FROM  job_matches  m
JOIN  jobs         j ON j.id = m.job_id
WHERE j.status = 'active';

COMMENT ON VIEW active_matches_with_jobs IS 'Pre-joined view for dashboard match feed; filters out expired jobs';

-- ── VIEW: user_dashboard_summary ─────────────────────────────────────────────

CREATE OR REPLACE VIEW user_dashboard_summary AS
SELECT
  u.id,
  u.email,
  u.name,
  u.plan,
  u.role,
  p.username,
  p.title,
  p.is_public,
  p.open_to_work,
  uu.daily_job_matches,
  uu.daily_chat_messages,
  uu.total_matches_viewed,
  uu.monthly_tokens,
  r.id            AS primary_resume_id,
  r.health_score  AS resume_health_score,
  r.status        AS resume_status,
  (SELECT COUNT(*) FROM job_matches jm WHERE jm.user_id = u.id)  AS total_matches,
  (SELECT COUNT(*) FROM job_alerts  ja WHERE ja.user_id = u.id AND ja.is_active) AS active_alerts
FROM  users      u
JOIN  profiles   p  ON p.user_id = u.id
JOIN  user_usage uu ON uu.user_id = u.id
LEFT  JOIN resumes r ON r.user_id = u.id AND r.is_primary = TRUE;

COMMENT ON VIEW user_dashboard_summary IS 'One-row-per-user dashboard data; used by API /api/me endpoint';

-- ── MATERIALIZED VIEW: trending_skills ───────────────────────────────────────

CREATE MATERIALIZED VIEW trending_skills AS
SELECT
  skill,
  COUNT(*) AS job_count,
  AVG(salary_min) FILTER (WHERE salary_min IS NOT NULL) AS avg_salary_min
FROM jobs, unnest(tags) AS skill
WHERE status = 'active'
  AND posted_at > NOW() - INTERVAL '30 days'
GROUP BY skill
ORDER BY job_count DESC
LIMIT 100;

CREATE UNIQUE INDEX idx_trending_skills_skill ON trending_skills(skill);

COMMENT ON MATERIALIZED VIEW trending_skills IS 'Refreshed daily; powers "trending skills" widget on landing page';

-- ── FUNCTION: refresh trending skills ─────────────────────────────────────────

CREATE OR REPLACE FUNCTION refresh_trending_skills()
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  REFRESH MATERIALIZED VIEW CONCURRENTLY trending_skills;
END;
$$;

-- ── VIEW: admin_user_overview ────────────────────────────────────────────────

CREATE OR REPLACE VIEW admin_user_overview AS
SELECT
  u.id,
  u.email,
  u.plan,
  u.role,
  u.created_at,
  s.status                AS subscription_status,
  s.stripe_customer_id,
  s.current_period_end,
  uu.total_matches_viewed,
  uu.monthly_tokens,
  (SELECT COUNT(*) FROM resumes r WHERE r.user_id = u.id AND r.status = 'ready') AS processed_resumes
FROM  users          u
LEFT  JOIN subscriptions s  ON s.user_id = u.id
LEFT  JOIN user_usage    uu ON uu.user_id = u.id;

COMMENT ON VIEW admin_user_overview IS 'Admin-only view; enforced by RLS on underlying tables';

-- ── FUNCTION: platform_stats (admin + public) ─────────────────────────────────

CREATE OR REPLACE FUNCTION get_platform_stats()
RETURNS JSONB LANGUAGE SQL STABLE SECURITY DEFINER AS $$
  SELECT jsonb_build_object(
    'total_jobs',         (SELECT COUNT(*) FROM jobs    WHERE status = 'active'),
    'total_companies',    (SELECT COUNT(DISTINCT company) FROM jobs WHERE status = 'active'),
    'total_users',        (SELECT COUNT(*) FROM users),
    'paid_users',         (SELECT COUNT(*) FROM users WHERE plan != 'free'),
    'verified_jobs',      (SELECT COUNT(*) FROM jobs WHERE status = 'active' AND remote_verified = TRUE),
    'matches_computed',   (SELECT COUNT(*) FROM job_matches),
    'resumes_processed',  (SELECT COUNT(*) FROM resumes WHERE status = 'ready'),
    'as_of',              NOW()
  );
$$;
