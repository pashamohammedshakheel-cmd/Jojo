import { Router } from "express";
import { z } from "zod";
import { createClient } from "@supabase/supabase-js";
import { requireAuth } from "../middleware/auth";
import { checkPlanLimit } from "../middleware/planLimit";

export const jobsRouter = Router();

const listJobsSchema = z.object({
  q: z.string().optional(),
  remote: z.coerce.boolean().default(true),
  category: z.string().optional(),
  salary_min: z.coerce.number().int().positive().optional(),
  limit: z.coerce.number().int().min(1).max(100).default(20),
  offset: z.coerce.number().int().min(0).default(0),
});

const jobIdSchema = z.object({
  id: z.string().uuid("Job ID must be a valid UUID"),
});

jobsRouter.get("/", async (req, res, next) => {
  try {
    const query = listJobsSchema.parse(req.query);
    const supabase = createClient(
      process.env.SUPABASE_URL!,
      process.env.SUPABASE_SERVICE_ROLE_KEY!
    );

    let builder = supabase
      .from("jobs")
      .select("id, title, company, location, salary_min, salary_max, currency, tags, remote_verified, posted_at", { count: "exact" })
      .eq("status", "active")
      .order("posted_at", { ascending: false })
      .range(query.offset, query.offset + query.limit - 1);

    if (query.q) builder = builder.textSearch("title", query.q, { type: "websearch" });
    if (query.remote) builder = builder.eq("remote_verified", true);
    if (query.category) builder = builder.eq("category", query.category);
    if (query.salary_min) builder = builder.gte("salary_min", query.salary_min);

    const { data, error, count } = await builder;
    if (error) throw error;

    res.json({
      jobs: data?.map((j) => ({
        ...j,
        salary_range: j.salary_min ? { min: j.salary_min, max: j.salary_max, currency: j.currency } : null,
      })) ?? [],
      total: count ?? 0,
      limit: query.limit,
      offset: query.offset,
    });
  } catch (err) {
    next(err);
  }
});

jobsRouter.get("/matches", requireAuth, checkPlanLimit("job_matches"), async (req, res, next) => {
  try {
    const user = (req as any).user;
    const supabase = createClient(
      process.env.SUPABASE_URL!,
      process.env.SUPABASE_SERVICE_ROLE_KEY!
    );

    const dailyLimit = user.plan === "free" ? 5 : 10000;

    const { data: matches, error } = await supabase
      .from("job_matches")
      .select("score, highlights, skill_gaps, computed_at, jobs(id, title, company, location, salary_min, salary_max, currency, tags, remote_verified)")
      .eq("user_id", user.id)
      .order("score", { ascending: false })
      .limit(dailyLimit);

    if (error) throw error;

    const { data: usageData } = await supabase
      .from("user_usage")
      .select("daily_matches_viewed")
      .eq("user_id", user.id)
      .single();

    res.json({
      matches: matches?.map((m) => ({
        job: m.jobs,
        score: m.score,
        highlights: m.highlights,
        skill_gaps: m.skill_gaps,
        computed_at: m.computed_at,
      })) ?? [],
      daily_limit: {
        used: usageData?.daily_matches_viewed ?? 0,
        max: user.plan === "free" ? 5 : null,
      },
      plan: user.plan,
    });
  } catch (err) {
    next(err);
  }
});

jobsRouter.get("/:id", async (req, res, next) => {
  try {
    const { id } = jobIdSchema.parse(req.params);
    const supabase = createClient(
      process.env.SUPABASE_URL!,
      process.env.SUPABASE_SERVICE_ROLE_KEY!
    );

    const { data, error } = await supabase
      .from("jobs")
      .select("*")
      .eq("id", id)
      .single();

    if (error || !data) {
      res.status(404).json({ error: { code: "NOT_FOUND", message: "Job not found" } });
      return;
    }

    res.json(data);
  } catch (err) {
    next(err);
  }
});
