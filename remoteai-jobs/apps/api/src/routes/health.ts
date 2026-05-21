import { Router } from "express";
import { createClient } from "@supabase/supabase-js";
import Redis from "ioredis";

export const healthRouter = Router();

healthRouter.get("/", async (_req, res) => {
  const checks: Record<string, string> = {};

  try {
    const supabase = createClient(
      process.env.SUPABASE_URL!,
      process.env.SUPABASE_SERVICE_ROLE_KEY!
    );
    await supabase.from("jobs").select("id").limit(1);
    checks.database = "ok";
  } catch {
    checks.database = "error";
  }

  try {
    const redis = new Redis(process.env.REDIS_URL ?? "redis://localhost:6379");
    await redis.ping();
    redis.disconnect();
    checks.redis = "ok";
  } catch {
    checks.redis = "error";
  }

  const allOk = Object.values(checks).every((v) => v === "ok");

  res.status(allOk ? 200 : 503).json({
    status: allOk ? "ok" : "degraded",
    version: process.env.npm_package_version ?? "1.0.0",
    timestamp: new Date().toISOString(),
    checks,
  });
});
