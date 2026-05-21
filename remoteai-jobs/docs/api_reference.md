# API Reference

**Base URL:** `https://api.remoteaijobs.com` (production) | `http://localhost:4000` (local)

**Authentication:** All authenticated endpoints require a `Bearer` token in the `Authorization` header.

```
Authorization: Bearer <supabase_or_clerk_jwt>
```

**Rate Limits:**
- Free: 60 req/min
- Pro/Teams: 300 req/min
- Enterprise: 1000 req/min

---

## Health

### `GET /health`

Check API health status.

**Response `200`:**
```json
{
  "status": "ok",
  "version": "1.0.0",
  "timestamp": "2025-07-01T12:00:00Z"
}
```

---

## Auth

### `POST /api/auth/signup`

Create a new user account.

**Body:**
```json
{
  "email": "user@example.com",
  "password": "string (min 8 chars)",
  "name": "Jane Doe"
}
```

**Response `201`:**
```json
{
  "user": { "id": "uuid", "email": "user@example.com", "name": "Jane Doe" },
  "session": { "access_token": "jwt", "refresh_token": "jwt" }
}
```

---

### `POST /api/auth/login`

Authenticate with email + password.

**Body:**
```json
{ "email": "user@example.com", "password": "string" }
```

**Response `200`:**
```json
{
  "user": { "id": "uuid", "email": "...", "plan": "free" },
  "session": { "access_token": "jwt", "refresh_token": "jwt", "expires_at": 1751000000 }
}
```

---

## Jobs

### `GET /api/jobs`

List and search job listings.

**Query params:**
| Param | Type | Default | Description |
|-------|------|---------|-------------|
| `q` | string | — | Full-text search query |
| `remote` | boolean | true | Remote-only jobs |
| `category` | string | — | e.g. `engineering`, `design`, `marketing` |
| `salary_min` | integer | — | Minimum annual salary (USD) |
| `limit` | integer | 20 | Results per page (max 100) |
| `offset` | integer | 0 | Pagination offset |

**Response `200`:**
```json
{
  "jobs": [
    {
      "id": "uuid",
      "title": "Senior AI Engineer",
      "company": "Acme Corp",
      "location": "Remote",
      "salary_range": { "min": 140000, "max": 190000, "currency": "USD" },
      "posted_at": "2025-06-30T10:00:00Z",
      "tags": ["python", "llm", "fastapi"],
      "remote_verified": true
    }
  ],
  "total": 1234,
  "limit": 20,
  "offset": 0
}
```

---

### `GET /api/jobs/:id`

Get a single job listing.

**Response `200`:**
```json
{
  "id": "uuid",
  "title": "Senior AI Engineer",
  "company": "Acme Corp",
  "description": "...",
  "requirements": ["5+ years Python", "LLM experience"],
  "benefits": ["Unlimited PTO", "Remote stipend"],
  "salary_range": { "min": 140000, "max": 190000, "currency": "USD" },
  "apply_url": "https://...",
  "ats_score": 78,
  "posted_at": "2025-06-30T10:00:00Z"
}
```

---

### `GET /api/jobs/matches` 🔒

Get AI-matched jobs for the authenticated user.

**Headers:** `Authorization: Bearer <token>`

**Query params:**
| Param | Type | Default | Description |
|-------|------|---------|-------------|
| `limit` | integer | 5 (free) / 50 (pro) | Results per page |
| `min_score` | float | 0.0 | Minimum match score (0–1) |

**Response `200`:**
```json
{
  "matches": [
    {
      "job": { "id": "uuid", "title": "...", "company": "..." },
      "score": 0.94,
      "highlights": ["Strong Python match", "Remote experience aligns"],
      "skill_gaps": ["Kubernetes", "Rust"],
      "computed_at": "2025-07-01T11:00:00Z"
    }
  ],
  "daily_limit": { "used": 3, "max": 5 },
  "plan": "free"
}
```

**Errors:**
- `403` — Daily limit reached (free tier)
- `401` — Not authenticated

---

## Resume

### `POST /api/resume/upload` 🔒

Upload a resume file (PDF or DOCX).

**Content-Type:** `multipart/form-data`

**Form fields:**
| Field | Type | Required | Description |
|-------|------|---------|-------------|
| `file` | File | Yes | PDF or DOCX, max 5MB |
| `label` | string | No | e.g. "Engineering Resume" |
| `set_primary` | boolean | No | Set as primary resume |

**Response `202`:**
```json
{
  "resume_id": "uuid",
  "status": "processing",
  "task_id": "celery-task-uuid",
  "message": "Your resume is being analyzed. Check back in ~30 seconds."
}
```

---

### `GET /api/resume/:id` 🔒

Get parsed resume data and health score.

**Response `200`:**
```json
{
  "id": "uuid",
  "label": "Engineering Resume",
  "status": "ready",
  "health_score": 82,
  "skills": ["Python", "FastAPI", "PostgreSQL", "Docker"],
  "experience_years": 6,
  "education": [{ "degree": "BS Computer Science", "institution": "MIT", "year": 2019 }],
  "suggestions": [
    "Add quantified achievements (e.g. 'reduced latency by 40%')",
    "Include a LinkedIn URL"
  ],
  "created_at": "2025-07-01T09:00:00Z"
}
```

---

## Billing

### `GET /api/billing/plans`

List all available plans and pricing.

**Response `200`:**
```json
{
  "plans": [
    { "id": "free", "name": "Free", "price_monthly": 0, "features": ["5 matches/day", "Resume upload", "Community board"] },
    { "id": "starter", "name": "Starter", "price_monthly": 9, "price_yearly": 90, "features": ["50 matches/day", "AI cover letters", "ATS score"] },
    { "id": "pro", "name": "Pro", "price_monthly": 29, "price_yearly": 290, "features": ["Unlimited matches", "Auto-apply", "Interview simulator", "GPT-4.1"] },
    { "id": "teams", "name": "Teams", "price_monthly": 99, "seats": 5, "features": ["Everything in Pro", "Recruiter analytics", "Team billing", "SSO"] }
  ]
}
```

---

### `POST /api/billing/checkout` 🔒

Create a Stripe checkout session.

**Body:**
```json
{ "plan_id": "pro", "billing_cycle": "monthly" }
```

**Response `200`:**
```json
{ "checkout_url": "https://checkout.stripe.com/pay/cs_..." }
```

---

### `POST /api/billing/portal` 🔒

Create a Stripe Customer Portal session (manage subscription, invoices, cancel).

**Response `200`:**
```json
{ "portal_url": "https://billing.stripe.com/session/..." }
```

---

### `POST /api/billing/webhook`

Stripe webhook receiver. Validates `Stripe-Signature` header.

**Events handled:**
- `checkout.session.completed`
- `customer.subscription.updated`
- `customer.subscription.deleted`
- `invoice.payment_failed`

---

## Chat

### `POST /api/chat` 🔒

Send a message to the AI career assistant.

**Body:**
```json
{
  "message": "How should I negotiate a salary increase?",
  "context": "resume" | "job" | "general",
  "context_id": "uuid (optional)"
}
```

**Response `200` (streaming):**
```
data: {"delta": "Here"}
data: {"delta": " are"}
data: {"delta": " five"}
...
data: {"done": true, "tokens_used": 412, "remaining_tokens": 5588}
```

**Rate limits:**
- Free: 10 messages/day, 100k tokens/month (Llama 3.3)
- Pro: unlimited (GPT-4.1)

---

## Profile

### `GET /api/profile/:username`

Get a public candidate profile.

**Response `200`:**
```json
{
  "username": "jane-doe",
  "name": "Jane Doe",
  "title": "Senior AI Engineer",
  "skills": ["Python", "LLMs", "FastAPI"],
  "open_to_work": true,
  "public_resume": true,
  "linkedin": "https://linkedin.com/in/janedoe"
}
```

---

## Error Responses

All errors follow this format:

```json
{
  "error": {
    "code": "PLAN_LIMIT_EXCEEDED",
    "message": "You've reached your daily match limit on the Free plan.",
    "details": { "limit": 5, "used": 5, "resets_at": "2025-07-02T00:00:00Z" },
    "upgrade_url": "/billing"
  }
}
```

**Common error codes:**
| Code | HTTP | Description |
|------|------|-------------|
| `UNAUTHORIZED` | 401 | Missing or invalid token |
| `FORBIDDEN` | 403 | Action not allowed for current plan |
| `NOT_FOUND` | 404 | Resource not found |
| `VALIDATION_ERROR` | 422 | Request body failed Zod validation |
| `PLAN_LIMIT_EXCEEDED` | 429 | Free tier limit reached |
| `RATE_LIMITED` | 429 | Too many requests |
| `INTERNAL_ERROR` | 500 | Unexpected server error |
