# Release Notes Template

Use this template when drafting a new GitHub Release. Copy, fill in the blanks, and post as the release body.

---

## RemoteAI Jobs v{VERSION} — {RELEASE_DATE}

> {ONE_LINE_SUMMARY — what's the headline of this release?}

---

### Highlights

{2–4 sentences describing the most important changes. Write for a non-technical audience. Focus on user value, not implementation details.}

---

### What's New

#### Features

- **{Feature Name}** — {description of what it does and who it helps}
- **{Feature Name}** — {description}

#### Improvements

- {Improvement description}
- {Improvement description}

#### Bug Fixes

- Fixed: {brief description of the bug and the fix}
- Fixed: {brief description}

---

### Breaking Changes

> ⚠️ If there are no breaking changes, remove this section.

| Area | Change | Migration |
|------|--------|-----------|
| {API route / config / env var} | {What changed} | {How to update} |

---

### Upgrade Guide

```bash
# Pull latest changes
git pull origin main

# Update dependencies
make install

# Apply database migrations
make db-migrate

# Rebuild containers (if self-hosted)
make docker-build
make docker-up
```

If you are on the hosted cloud version (remoteaijobs.com), no action is required — the update is automatic.

---

### Known Issues

- {Description of known issue, workaround if available}
- None — if clean release

---

### Stats

| Metric | Count |
|--------|-------|
| Commits since last release | {N} |
| Files changed | {N} |
| Contributors | {N} |
| Issues closed | {N} |
| PRs merged | {N} |

---

### Contributors

Thank you to everyone who contributed to this release:

{@username} {contribution summary}
{@username} {contribution summary}

---

### Full Changelog

https://github.com/remoteaijobs/remoteai-jobs/compare/v{PREV_VERSION}...v{VERSION}

---

### Support

- 📖 [Documentation](https://docs.remoteaijobs.com)
- 💬 [Discord](https://discord.gg/remoteaijobs)
- 🐛 [Report a Bug](.github/ISSUE_TEMPLATE/bug_report.md)
- ✨ [Request a Feature](.github/ISSUE_TEMPLATE/feature_request.md)
