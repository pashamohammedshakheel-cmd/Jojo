# Security Policy

## Supported Versions

We actively support and patch security vulnerabilities in the following versions:

| Version | Supported |
|---------|-----------|
| 1.x (latest) | ✅ Active support |
| 0.x | ❌ End of life |

We strongly recommend always running the latest stable release.

---

## Reporting a Vulnerability

**Please do not open a public GitHub issue for security vulnerabilities.**

### Preferred Method — GitHub Private Security Advisories

1. Navigate to the [Security tab](https://github.com/remoteaijobs/remoteai-jobs/security/advisories/new) of this repository.
2. Click **"New draft security advisory"**.
3. Fill in the details using the template below.
4. Submit the advisory — only maintainers can see it.

### Alternative — Encrypted Email

Send a PGP-encrypted report to **security@remoteaijobs.com**.

Our PGP key fingerprint:
```
XXXX XXXX XXXX XXXX XXXX  XXXX XXXX XXXX XXXX XXXX
```
Public key: https://remoteaijobs.com/.well-known/security.txt

### Report Template

```
Summary:
  [One-line description]

Severity:
  [Critical / High / Medium / Low]

CVSS Score (if known):
  [e.g. 9.1 (Critical)]

Affected Component:
  [e.g. apps/api/src/routes/auth.ts, services/resume-processor]

Attack Vector:
  [How can this be exploited? Remote? Local? Authenticated?]

Steps to Reproduce:
  1.
  2.
  3.

Impact:
  [What can an attacker achieve? Data leak? RCE? Account takeover?]

Proof of Concept (if applicable):
  [Minimal exploit code or steps]

Suggested Fix (optional):
  [If you have a recommendation]
```

---

## Response SLA

| Severity | Acknowledgement | Fix Target |
|----------|----------------|-----------|
| Critical | 24 hours | 72 hours |
| High | 48 hours | 7 days |
| Medium | 5 business days | 30 days |
| Low | 10 business days | Next release cycle |

---

## Responsible Disclosure Policy

- We will acknowledge your report within the SLA above.
- We will keep you informed of our progress.
- We will notify you before we disclose the issue publicly.
- We will credit you in the security advisory (unless you prefer to remain anonymous).
- We ask that you give us reasonable time to fix the issue before public disclosure.

---

## Bug Bounty

RemoteAI Jobs does not currently operate a formal bug bounty program. However, we may offer recognition (public credit, swag, or Pro plan access) for significant vulnerability disclosures at our discretion. Contact **security@remoteaijobs.com** to inquire.

---

## Scope

**In scope:**
- Authentication and authorization bypasses
- SQL injection, XSS, SSRF, CSRF
- Privilege escalation (free → paid tier access)
- Data exposure (PII, resume data, API keys)
- Stripe/billing manipulation
- Remote code execution
- Dependency vulnerabilities with demonstrated impact

**Out of scope:**
- Self-XSS
- Rate limiting (unless it enables account enumeration)
- Missing security headers without demonstrated impact
- Social engineering attacks
- Physical attacks
- Attacks requiring physical access to a user's device

---

## Security Best Practices for Self-Hosted Deployments

If you are running RemoteAI Jobs yourself:

1. Never commit `.env` to version control — use secrets managers.
2. Rotate `SECRET_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, and `STRIPE_SECRET_KEY` immediately if exposed.
3. Keep Docker images and Node/Python dependencies updated.
4. Enable Sentry and Datadog alerting for anomalous behavior.
5. Restrict Cloud Run / Supabase to your IP ranges in staging environments.
6. Use Supabase Row Level Security (RLS) on all user-data tables.
7. Enable Stripe Radar rules to prevent fraud.
