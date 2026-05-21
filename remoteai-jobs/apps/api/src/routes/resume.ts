import { Router } from "express";
import multer from "multer";
import { z } from "zod";
import { createClient } from "@supabase/supabase-js";
import { requireAuth } from "../middleware/auth";

export const resumeRouter = Router();
const upload = multer({ storage: multer.memoryStorage(), limits: { fileSize: 5 * 1024 * 1024 } });

const resumeIdSchema = z.object({ id: z.string().uuid() });

resumeRouter.post("/upload", requireAuth, upload.single("file"), async (req, res, next) => {
  try {
    const user = (req as any).user;
    if (!req.file) {
      res.status(400).json({ error: { code: "NO_FILE", message: "No file uploaded" } });
      return;
    }

    const allowed = ["application/pdf", "application/vnd.openxmlformats-officedocument.wordprocessingml.document"];
    if (!allowed.includes(req.file.mimetype)) {
      res.status(400).json({ error: { code: "INVALID_FORMAT", message: "Only PDF and DOCX files are accepted" } });
      return;
    }

    const supabase = createClient(process.env.SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!);

    const { data: resume, error } = await supabase
      .from("resumes")
      .insert({
        user_id: user.id,
        filename: req.file.originalname,
        status: "processing",
        label: req.body.label ?? "My Resume",
        set_primary: req.body.set_primary === "true",
      })
      .select("id")
      .single();

    if (error) throw error;

    const { data: storageData, error: storageError } = await supabase.storage
      .from("resumes")
      .upload(`${user.id}/${resume.id}/${req.file.originalname}`, req.file.buffer, {
        contentType: req.file.mimetype,
        upsert: true,
      });

    if (storageError) throw storageError;

    res.status(202).json({
      resume_id: resume.id,
      status: "processing",
      message: "Your resume is being analyzed. Check back in ~30 seconds.",
    });
  } catch (err) {
    next(err);
  }
});

resumeRouter.get("/primary", requireAuth, async (req, res, next) => {
  try {
    const user = (req as any).user;
    const supabase = createClient(process.env.SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!);

    const { data, error } = await supabase
      .from("resumes")
      .select("id, label, status, health_score, skills, experience_years, education, suggestions, created_at")
      .eq("user_id", user.id)
      .eq("is_primary", true)
      .single();

    if (error || !data) {
      res.status(404).json({ error: { code: "NOT_FOUND", message: "No primary resume found" } });
      return;
    }

    res.json(data);
  } catch (err) {
    next(err);
  }
});

resumeRouter.get("/:id", requireAuth, async (req, res, next) => {
  try {
    const { id } = resumeIdSchema.parse(req.params);
    const user = (req as any).user;
    const supabase = createClient(process.env.SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!);

    const { data, error } = await supabase
      .from("resumes")
      .select("id, label, status, health_score, skills, experience_years, education, job_titles, summary, suggestions, created_at")
      .eq("id", id)
      .eq("user_id", user.id)
      .single();

    if (error || !data) {
      res.status(404).json({ error: { code: "NOT_FOUND", message: "Resume not found" } });
      return;
    }

    res.json(data);
  } catch (err) {
    next(err);
  }
});
