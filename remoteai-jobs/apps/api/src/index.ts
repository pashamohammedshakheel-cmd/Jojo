import express from "express";
import cors from "cors";
import helmet from "helmet";
import pino from "pino-http";
import * as Sentry from "@sentry/node";
import { healthRouter } from "./routes/health";
import { jobsRouter } from "./routes/jobs";
import { resumeRouter } from "./routes/resume";
import { billingRouter } from "./routes/billing";
import { chatRouter } from "./routes/chat";
import { profileRouter } from "./routes/profile";
import { authMiddleware } from "./middleware/auth";
import { rateLimitMiddleware } from "./middleware/rateLimit";
import { errorHandler } from "./middleware/errorHandler";

Sentry.init({
  dsn: process.env.SENTRY_DSN,
  environment: process.env.NODE_ENV ?? "development",
  tracesSampleRate: 0.1,
});

const app = express();
const PORT = process.env.PORT ?? 4000;

app.use(Sentry.Handlers.requestHandler());
app.use(helmet());
app.use(cors({
  origin: process.env.NEXT_PUBLIC_APP_URL ?? "http://localhost:3000",
  credentials: true,
}));
app.use(express.json({ limit: "10mb" }));
app.use(express.urlencoded({ extended: true }));
app.use(pino()());
app.use(rateLimitMiddleware);

app.use("/health", healthRouter);
app.use("/api/auth", authMiddleware);
app.use("/api/jobs", jobsRouter);
app.use("/api/resume", resumeRouter);
app.use("/api/billing", billingRouter);
app.use("/api/chat", chatRouter);
app.use("/api/profile", profileRouter);

app.use(Sentry.Handlers.errorHandler());
app.use(errorHandler);

app.listen(PORT, () => {
  console.log(`RemoteAI Jobs API running on port ${PORT}`);
});

export default app;
