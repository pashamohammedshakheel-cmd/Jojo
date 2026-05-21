import { Request, Response, NextFunction } from "express";
import Redis from "ioredis";

const redis = new Redis(process.env.REDIS_URL ?? "redis://localhost:6379");

const PLAN_LIMITS: Record<string, number> = {
  free: 60,
  starter: 120,
  pro: 300,
  teams: 600,
  enterprise: 1000,
};

export async function rateLimitMiddleware(req: Request, res: Response, next: NextFunction): Promise<void> {
  const plan = req.user?.plan ?? "free";
  const identifier = req.user?.id ?? req.ip ?? "anonymous";
  const limit = PLAN_LIMITS[plan] ?? 60;

  const key = `rate:${identifier}:${Math.floor(Date.now() / 60000)}`;

  try {
    const current = await redis.incr(key);
    if (current === 1) {
      await redis.expire(key, 60);
    }

    res.setHeader("X-RateLimit-Limit", limit);
    res.setHeader("X-RateLimit-Remaining", Math.max(0, limit - current));

    if (current > limit) {
      res.status(429).json({
        error: {
          code: "RATE_LIMITED",
          message: "Too many requests. Please slow down.",
          retry_after: 60,
        },
      });
      return;
    }

    next();
  } catch {
    next();
  }
}
