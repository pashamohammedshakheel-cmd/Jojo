# Usage Guide

## Getting Started

### 1. Create Your Account

Go to [remoteaijobs.com/signup](https://remoteaijobs.com/signup). You can sign up with:
- Email + password
- Google OAuth
- GitHub OAuth
- Magic link (passwordless)

Your account starts on the **Free plan** — no credit card required.

---

### 2. Upload Your Resume

Navigate to **Profile → Resume → Upload Resume**.

Supported formats: **PDF, DOCX** (max 5MB)

After uploading, our AI will:
- Parse your skills, experience, and education
- Generate a **Resume Health Score** (0–100)
- Provide specific improvement suggestions
- Create a searchable embedding for matching

Processing takes ~15–30 seconds. You'll see a loading state and a notification when done.

**Pro users** can upload up to 5 resumes and label them (e.g. "Engineering Resume", "Management Resume") to target different roles.

---

### 3. Browse Your AI Matches

Go to **Dashboard → My Matches**.

Each match card shows:
- **Match Score** (0–100%) — how well the job fits your resume
- **Skill Highlights** — what makes you a strong candidate
- **Skill Gaps** — what you're missing (Pro: with learning suggestions)
- **Salary Range** — where available, normalized to USD/year
- **Remote Verified** — badge if we've confirmed the role is truly remote

**Free plan:** 5 AI matches per day (resets at midnight UTC).  
**Pro plan:** Unlimited matches, priority ranking, real-time updates.

---

### 4. Set Up Job Alerts

Go to **Settings → Alerts**.

Configure:
- Keywords (e.g. "AI engineer", "remote Python")
- Salary minimum
- Job categories
- Alert frequency: daily digest, or immediate (Pro only)

Alerts arrive by email. Pro users can also set up **Slack or Discord webhooks**.

---

### 5. Chat with the AI Career Assistant

Click **AI Chat** in the sidebar.

Example prompts:
- *"Write a cover letter for this job"* (paste the job description)
- *"How do I negotiate a higher salary at a startup?"*
- *"What skills should I add to get more AI engineering roles?"*
- *"Review my resume headline"*

**Free:** 10 messages/day, powered by Llama 3.3.  
**Pro:** Unlimited, powered by GPT-4.1 with your resume as context.

---

### 6. Manage Your Subscription

Go to **Settings → Billing**.

From there you can:
- Upgrade or downgrade your plan
- Download invoices
- Add a payment method
- Cancel anytime (no lock-in)
- Start a **14-day free trial** of Pro (new accounts only)

**Annual billing saves 20%** compared to monthly.

---

## Plan Features

### Free Plan

| Feature | Limit |
|---------|-------|
| AI job matches | 5/day |
| Resume upload | 1 resume |
| AI chat | 10 messages/day |
| Job search | Unlimited |
| Email alerts | Daily digest |
| Public profile | ✅ |
| Community board | ✅ |
| AI models | Llama 3.3, DeepSeek |
| Export | Watermarked PDF |

### Starter — $9/month

Everything in Free, plus:
- 50 AI matches/day
- AI-generated cover letters (10/month)
- ATS optimization score
- Faster queue priority
- No watermarks on exports
- Email + Discord alerts

### Pro — $29/month

Everything in Starter, plus:
- Unlimited AI matches
- Auto-apply workflows (with approval)
- Interview simulator (behavioral + technical)
- Resume optimization suggestions (GPT-4.1)
- Salary predictions by role + location
- Skill gap analysis with course recommendations
- AI career coach (weekly plan)
- Multi-resume management (up to 5)
- Portfolio generator
- Advanced dashboard analytics
- Priority queue (2× faster processing)
- AI models: GPT-4.1, Claude 3.5 Sonnet

### Teams — $99/month (up to 5 seats)

Everything in Pro, plus:
- Recruiter analytics portal
- Team billing + invoice
- Shared saved searches
- Candidate comparison
- Priority support (< 4h response)

### Enterprise — Custom Pricing

- Unlimited seats
- SSO (SAML/OIDC)
- Custom AI model fine-tuning
- White-label deployment
- Dedicated customer success
- SLA guarantees
- Audit logging
- GDPR/CCPA compliance tools

---

## For Recruiters

Go to **Recruiter Portal** (available on Teams/Enterprise plans).

Features:
- Search candidates by skills, experience, salary expectations
- Save candidate shortlists
- Contact candidates via platform messaging
- View anonymous profiles before unlocking (contact credits)
- Export candidate lists (CSV)
- See "open to work" status and preferred roles

---

## Frequently Asked Questions

**Q: How does the AI matching work?**  
A: We embed your resume and every job listing as high-dimensional vectors, then use cosine similarity to find the best matches. An LLM then re-ranks the top candidates based on nuanced skill and context matching.

**Q: Is my resume data private?**  
A: Yes. Your resume is private by default. You control whether your profile is public or anonymous. We do not sell your data to third parties.

**Q: What job sources do you aggregate?**  
A: We ingest from LinkedIn, Remotive, We Work Remotely, RemoteOK, HN Who's Hiring, and company career pages. New sources are added regularly.

**Q: Can I cancel anytime?**  
A: Yes. Cancel from Settings → Billing. Your plan stays active until the end of the current billing period. No questions asked.

**Q: How do auto-apply workflows work?**  
A: You set criteria (score threshold, job type, salary range). When a match meets your criteria, we draft the application and pause for your 1-click approval before submitting. You're always in control.

**Q: What's the daily match limit on Free?**  
A: 5 AI-scored matches per day. You can still browse all job listings (unsorted) — the limit applies to personalized AI scoring.
