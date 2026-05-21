-- ─────────────────────────────────────────────────────────────────────────────
-- 008_seed_data.sql
-- Development seed data — safe to run locally, do NOT run in production
-- ─────────────────────────────────────────────────────────────────────────────

-- Guard: only runs in non-production environments
DO $$
BEGIN
  IF current_database() ILIKE '%prod%' THEN
    RAISE EXCEPTION 'Seed data must not be applied to a production database';
  END IF;
END
$$;

-- ── SEED: plan_limits (already inserted in 005, but explicit here for clarity)

-- Verify plan limits are present
DO $$
BEGIN
  ASSERT (SELECT COUNT(*) FROM plan_limits) = 5,
    'plan_limits table must have 5 rows after migration 005';
END
$$;

-- ── SEED: sample jobs ─────────────────────────────────────────────────────────

INSERT INTO jobs (title, company, location, description, apply_url, content_hash, source, status, remote_verified, salary_min, salary_max, currency, tags, category, posted_at)
VALUES

('Senior AI Engineer',
 'Anthropic',
 'Remote (USA)',
 'Build and deploy large language models at scale. You will work on safety research, model training pipelines, and production serving infrastructure. We value deep expertise in distributed systems and ML.',
 'https://www.anthropic.com/careers/senior-ai-engineer',
 md5('Senior AI Engineer|Anthropic|anthropic.com/careers/senior-ai-engineer'),
 'manual', 'active', TRUE, 160000, 220000, 'USD',
 ARRAY['python', 'pytorch', 'llm', 'distributed-systems', 'safety'],
 'engineering',
 NOW() - INTERVAL '2 days'),

('Staff Software Engineer, Backend',
 'Linear',
 'Remote (Global)',
 'Join the team building the next-generation issue tracker. You will work on our GraphQL API, real-time sync engine, and scalable infrastructure serving millions of users.',
 'https://linear.app/careers/staff-backend-engineer',
 md5('Staff Software Engineer, Backend|Linear|linear.app/careers/staff-backend-engineer'),
 'manual', 'active', TRUE, 180000, 240000, 'USD',
 ARRAY['typescript', 'node', 'postgresql', 'graphql', 'redis'],
 'engineering',
 NOW() - INTERVAL '1 day'),

('Senior Product Designer',
 'Vercel',
 'Remote (Americas)',
 'Design the future of web development tooling. Collaborate with engineering and product to ship delightful, developer-first experiences across our dashboard, CLI, and documentation.',
 'https://vercel.com/careers/senior-product-designer',
 md5('Senior Product Designer|Vercel|vercel.com/careers/senior-product-designer'),
 'manual', 'active', TRUE, 140000, 190000, 'USD',
 ARRAY['figma', 'ux', 'design-systems', 'prototyping', 'user-research'],
 'design',
 NOW() - INTERVAL '3 days'),

('ML Engineer, Inference Optimization',
 'Mistral AI',
 'Remote (Europe/Americas)',
 'Optimize model serving performance and reduce inference costs. Work on quantization, batching strategies, and custom CUDA kernels for our state-of-the-art language models.',
 'https://mistral.ai/careers/ml-engineer-inference',
 md5('ML Engineer, Inference Optimization|Mistral AI|mistral.ai/careers/ml-engineer-inference'),
 'manual', 'active', TRUE, 150000, 210000, 'USD',
 ARRAY['python', 'cuda', 'triton', 'quantization', 'mlops', 'pytorch'],
 'engineering',
 NOW() - INTERVAL '4 days'),

('Developer Relations Engineer',
 'Supabase',
 'Remote (Global)',
 'Become the bridge between our engineering team and developer community. Write tutorials, build demos, speak at conferences, and gather feedback to shape our product roadmap.',
 'https://supabase.com/careers/devrel-engineer',
 md5('Developer Relations Engineer|Supabase|supabase.com/careers/devrel-engineer'),
 'manual', 'active', TRUE, 120000, 160000, 'USD',
 ARRAY['postgresql', 'javascript', 'typescript', 'react', 'content-creation'],
 'engineering',
 NOW() - INTERVAL '5 days'),

('Head of Marketing',
 'Posthog',
 'Remote (Global)',
 'Lead demand generation, brand, and content marketing for the fastest-growing open-source product analytics platform. Own the full marketing funnel from awareness to activation.',
 'https://posthog.com/careers/head-of-marketing',
 md5('Head of Marketing|Posthog|posthog.com/careers/head-of-marketing'),
 'manual', 'active', TRUE, 130000, 180000, 'USD',
 ARRAY['marketing', 'growth', 'seo', 'content', 'demand-generation', 'b2b'],
 'marketing',
 NOW() - INTERVAL '6 days'),

('Senior Full Stack Engineer',
 'Cal.com',
 'Remote (Global)',
 'Build open-source scheduling infrastructure used by thousands of teams worldwide. Work across our Next.js frontend and tRPC/Prisma API in a fully async, remote-first culture.',
 'https://cal.com/careers/senior-full-stack',
 md5('Senior Full Stack Engineer|Cal.com|cal.com/careers/senior-full-stack'),
 'manual', 'active', TRUE, 130000, 175000, 'USD',
 ARRAY['typescript', 'nextjs', 'prisma', 'trpc', 'react', 'open-source'],
 'engineering',
 NOW() - INTERVAL '7 days'),

('Data Scientist, Growth',
 'Notion',
 'Remote (Americas)',
 'Partner with our growth and product teams to drive user acquisition, activation, and retention. Build models, run experiments, and translate data into decisions that move the business.',
 'https://notion.so/careers/data-scientist-growth',
 md5('Data Scientist, Growth|Notion|notion.so/careers/data-scientist-growth'),
 'manual', 'active', TRUE, 145000, 195000, 'USD',
 ARRAY['python', 'sql', 'statistics', 'experimentation', 'dbt', 'looker'],
 'data',
 NOW() - INTERVAL '8 days'),

('Principal Security Engineer',
 'HashiCorp',
 'Remote (USA)',
 'Drive security architecture across our product suite including Vault, Terraform, and Consul. Lead threat modeling, security reviews, and incident response for our cloud-first infrastructure.',
 'https://hashicorp.com/careers/principal-security-engineer',
 md5('Principal Security Engineer|HashiCorp|hashicorp.com/careers/principal-security-engineer'),
 'manual', 'active', TRUE, 200000, 260000, 'USD',
 ARRAY['security', 'cloud', 'terraform', 'vault', 'threat-modeling', 'go'],
 'engineering',
 NOW() - INTERVAL '9 days'),

('Customer Success Manager, Enterprise',
 'Datadog',
 'Remote (USA)',
 'Manage strategic enterprise accounts, drive adoption of our monitoring platform, and ensure customers achieve measurable value. Own NRR and expansion across a portfolio of Fortune 500 companies.',
 'https://datadoghq.com/careers/customer-success-manager',
 md5('Customer Success Manager, Enterprise|Datadog|datadoghq.com/careers/customer-success-manager'),
 'manual', 'active', TRUE, 100000, 140000, 'USD',
 ARRAY['customer-success', 'saas', 'monitoring', 'enterprise', 'account-management'],
 'customer-success',
 NOW() - INTERVAL '10 days');

-- ── SEED: test admin user (local dev only) ───────────────────────────────────

-- Note: auth_id is a placeholder; replace with real Supabase Auth UID for local testing
INSERT INTO users (auth_id, email, name, plan, role)
VALUES
  ('00000000-0000-0000-0000-000000000001', 'admin@remoteaijobs.local', 'Admin User', 'enterprise', 'admin'),
  ('00000000-0000-0000-0000-000000000002', 'prouser@remoteaijobs.local', 'Pro User', 'pro', 'user'),
  ('00000000-0000-0000-0000-000000000003', 'freeuser@remoteaijobs.local', 'Free User', 'free', 'user'),
  ('00000000-0000-0000-0000-000000000004', 'recruiter@remoteaijobs.local', 'Recruiter User', 'teams', 'recruiter')
ON CONFLICT (email) DO NOTHING;

-- ── SEED: sample plan limits validation ──────────────────────────────────────

DO $$
DECLARE
  v_free_limit INTEGER;
BEGIN
  SELECT daily_job_matches INTO v_free_limit FROM plan_limits WHERE plan = 'free';
  ASSERT v_free_limit = 5, 'Free plan daily_job_matches should be 5';
END
$$;

-- Done
SELECT
  'Seed complete' AS status,
  (SELECT COUNT(*) FROM jobs) AS job_count,
  (SELECT COUNT(*) FROM users) AS user_count,
  (SELECT COUNT(*) FROM plan_limits) AS plan_count;
