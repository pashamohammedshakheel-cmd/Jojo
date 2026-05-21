import { Request, Response, NextFunction } from "express";
import { createClient } from "@supabase/supabase-js";

type LimitableFeature = "job_matches" | "resume_upload" | "ai_chat" | "cover_letters";

const FREE_LIMITS: Record<LimitableFeature, number> = {
  job_matches: 5,
  resume_upload: 1,
  ai_chat: 10,
  cover_letters: 0,
};

export function checkPlanLimit(feature: LimitableFeature) {
  return async (req: Request, res: Response, next: NextFunction): Promise<void> => {
    const user = req.user;
    if (!user || user.plan !== "free") {
      next();
      return;
    }

    const limit = FREE_LIMITS[feature];
    if (limit === undefined) {
      next();
      return;
    }

    const supabase = createClient(
      process.env.SUPABASE_URL!,
      process.env.SUPABASE_SERVICE_ROLE_KEY!
    );

    const column = `daily_${feature}`;
    const { data } = await supabase
      .from("user_usage")
      .select(column)
      .eq("user_id", user.id)
      .single();

    const used = (data as any)?.[column] ?? 0;

    if (used >= limit) {
      res.status(429).json({
        error: {
          code: "PLAN_LIMIT_EXCEEDED",
          message: `You've reached your daily limit of ${limit} on the Free plan.`,
          details: { limit, used, feature },
          upgrade_url: "/billing",
        },
      });
      return;
    }

    next();
  };
}
