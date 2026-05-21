import { Router } from "express";
import { z } from "zod";
import { createClient } from "@supabase/supabase-js";
import { requireAuth } from "../middleware/auth";

export const profileRouter = Router();

const usernameSchema = z.object({ username: z.string().min(3).max(50).regex(/^[a-z0-9-]+$/) });

profileRouter.get("/:username", async (req, res, next) => {
  try {
    const { username } = usernameSchema.parse(req.params);
    const supabase = createClient(process.env.SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!);

    const { data, error } = await supabase
      .from("profiles")
      .select("username, name, title, skills, open_to_work, public_resume, linkedin, github, website, bio")
      .eq("username", username)
      .eq("is_public", true)
      .single();

    if (error || !data) {
      res.status(404).json({ error: { code: "NOT_FOUND", message: "Profile not found or private" } });
      return;
    }

    res.json(data);
  } catch (err) {
    next(err);
  }
});

profileRouter.patch("/me", requireAuth, async (req, res, next) => {
  try {
    const user = (req as any).user;
    const supabase = createClient(process.env.SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!);

    const updateSchema = z.object({
      name: z.string().min(1).max(100).optional(),
      title: z.string().max(100).optional(),
      bio: z.string().max(500).optional(),
      linkedin: z.string().url().optional(),
      github: z.string().url().optional(),
      website: z.string().url().optional(),
      open_to_work: z.boolean().optional(),
      public_resume: z.boolean().optional(),
      is_public: z.boolean().optional(),
    });

    const update = updateSchema.parse(req.body);
    const { data, error } = await supabase.from("profiles").update(update).eq("user_id", user.id).select().single();

    if (error) throw error;
    res.json(data);
  } catch (err) {
    next(err);
  }
});
