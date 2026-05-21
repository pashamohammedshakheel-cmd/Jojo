import { Request, Response, NextFunction, Router } from "express";
import { createClient } from "@supabase/supabase-js";

export const authRouter = Router();

declare global {
  namespace Express {
    interface Request {
      user?: {
        id: string;
        email: string;
        plan: string;
      };
    }
  }
}

export async function requireAuth(req: Request, res: Response, next: NextFunction): Promise<void> {
  const authHeader = req.headers.authorization;
  if (!authHeader?.startsWith("Bearer ")) {
    res.status(401).json({ error: { code: "UNAUTHORIZED", message: "Missing or invalid authorization header" } });
    return;
  }

  const token = authHeader.slice(7);
  const supabase = createClient(
    process.env.SUPABASE_URL!,
    process.env.SUPABASE_ANON_KEY!
  );

  try {
    const { data: { user }, error } = await supabase.auth.getUser(token);
    if (error || !user) {
      res.status(401).json({ error: { code: "UNAUTHORIZED", message: "Invalid or expired token" } });
      return;
    }

    const { data: profile } = await createClient(
      process.env.SUPABASE_URL!,
      process.env.SUPABASE_SERVICE_ROLE_KEY!
    ).from("users").select("plan").eq("id", user.id).single();

    req.user = {
      id: user.id,
      email: user.email ?? "",
      plan: profile?.plan ?? "free",
    };

    next();
  } catch {
    res.status(401).json({ error: { code: "UNAUTHORIZED", message: "Token verification failed" } });
  }
}

export function requirePlan(minPlan: string) {
  const planOrder = ["free", "starter", "pro", "teams", "enterprise"];

  return (req: Request, res: Response, next: NextFunction): void => {
    const userPlanIndex = planOrder.indexOf(req.user?.plan ?? "free");
    const requiredPlanIndex = planOrder.indexOf(minPlan);

    if (userPlanIndex < requiredPlanIndex) {
      res.status(403).json({
        error: {
          code: "FORBIDDEN",
          message: `This feature requires the ${minPlan} plan or higher.`,
          upgrade_url: "/billing",
        },
      });
      return;
    }

    next();
  };
}

export const authMiddleware = authRouter;
