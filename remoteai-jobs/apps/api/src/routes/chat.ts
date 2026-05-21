import { Router } from "express";
import { z } from "zod";
import { createClient } from "@supabase/supabase-js";
import { requireAuth } from "../middleware/auth";

export const chatRouter = Router();

const chatSchema = z.object({
  message: z.string().min(1).max(2000),
  context: z.enum(["resume", "job", "general"]).default("general"),
  context_id: z.string().uuid().optional(),
});

const FREE_DAILY_LIMIT = 10;
const FREE_MODEL = "meta-llama/llama-3.3-70b-instruct";
const PRO_MODEL = "openai/gpt-4.1";

const SYSTEM_PROMPT = `You are an expert AI career coach specializing in remote work, tech careers, and AI/ML roles.
Be specific, actionable, and encouraging. Tailor responses to the user's situation.
Do not make up job listings or company facts. If uncertain, say so.`;

chatRouter.post("/", requireAuth, async (req, res, next) => {
  try {
    const body = chatSchema.parse(req.body);
    const user = (req as any).user;
    const supabase = createClient(process.env.SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!);

    if (user.plan === "free") {
      const { data: usage } = await supabase
        .from("user_usage")
        .select("daily_chat_messages")
        .eq("user_id", user.id)
        .single();

      if ((usage?.daily_chat_messages ?? 0) >= FREE_DAILY_LIMIT) {
        res.status(429).json({
          error: {
            code: "PLAN_LIMIT_EXCEEDED",
            message: `Daily chat limit of ${FREE_DAILY_LIMIT} messages reached on Free plan.`,
            upgrade_url: "/billing",
          },
        });
        return;
      }
    }

    const model = user.plan === "free" ? FREE_MODEL : PRO_MODEL;

    const response = await fetch("https://openrouter.ai/api/v1/chat/completions", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${process.env.OPENROUTER_API_KEY}`,
        "Content-Type": "application/json",
        "HTTP-Referer": "https://remoteaijobs.com",
      },
      body: JSON.stringify({
        model,
        messages: [
          { role: "system", content: SYSTEM_PROMPT },
          { role: "user", content: body.message },
        ],
        stream: true,
        max_tokens: 1500,
        temperature: 0.7,
      }),
    });

    if (!response.ok || !response.body) throw new Error("OpenRouter request failed");

    res.setHeader("Content-Type", "text/event-stream");
    res.setHeader("Cache-Control", "no-cache");
    res.setHeader("X-Accel-Buffering", "no");

    const reader = response.body.getReader();
    const decoder = new TextDecoder();

    while (true) {
      const { done, value } = await reader.read();
      if (done) break;

      const chunk = decoder.decode(value, { stream: true });
      const lines = chunk.split("\n").filter((l) => l.startsWith("data: "));

      for (const line of lines) {
        const data = line.slice(6);
        if (data === "[DONE]") {
          res.write('data: {"done": true}\n\n');
          break;
        }
        try {
          const parsed = JSON.parse(data);
          const delta = parsed.choices?.[0]?.delta?.content ?? "";
          if (delta) res.write(`data: ${JSON.stringify({ delta })}\n\n`);
        } catch {}
      }
    }

    res.end();

    await supabase.rpc("increment_chat_usage", { p_user_id: user.id }).catch(() => {});
  } catch (err) {
    next(err);
  }
});
