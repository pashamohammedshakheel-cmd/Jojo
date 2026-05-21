"""
Scoring Worker
Computes AI match scores between resumes and job listings.
"""

from __future__ import annotations

import logging
import math
import os
from typing import Any

import httpx
from celery import shared_task

log = logging.getLogger(__name__)

FREE_DAILY_LIMIT = 5
PRO_DAILY_LIMIT = 10_000


@shared_task(
    name="scoring.score_matches_for_user",
    bind=True,
    max_retries=2,
    default_retry_delay=15,
    queue="scoring-pro",
)
def score_matches_for_user(self, user_id: str, resume_id: str, user_plan: str) -> dict:
    """
    Compute match scores for a user against all recent active jobs.

    Args:
        user_id: Supabase user UUID.
        resume_id: UUID of the primary resume.
        user_plan: "free" | "starter" | "pro" | "teams" | "enterprise"
    """
    log.info(f"Scoring matches for user={user_id} resume={resume_id} plan={user_plan}")

    try:
        resume_embedding = get_resume_embedding(resume_id)
        if not resume_embedding:
            log.warning(f"Resume {resume_id} not yet embedded, skipping")
            return {"status": "no_embedding"}

        job_count = 500 if user_plan in ("pro", "teams", "enterprise") else 100
        jobs = get_recent_jobs(limit=job_count)

        scored = []
        for job in jobs:
            if not job.get("embedding"):
                continue
            score = cosine_similarity(resume_embedding, job["embedding"])
            scored.append({"job_id": job["id"], "raw_score": score})

        scored.sort(key=lambda x: x["raw_score"], reverse=True)
        top_k = 50 if user_plan in ("pro", "teams", "enterprise") else 10

        if user_plan in ("pro", "teams", "enterprise"):
            top_scored = llm_rerank(scored[:top_k], resume_id, user_plan)
        else:
            top_scored = enrich_basic(scored[:top_k], resume_id)

        store_match_scores(user_id, top_scored)

        log.info(f"Stored {len(top_scored)} match scores for user={user_id}")
        return {"status": "ok", "matches": len(top_scored)}

    except Exception as exc:
        log.error(f"Scoring failed for user {user_id}: {exc}", exc_info=True)
        raise self.retry(exc=exc)


def cosine_similarity(a: list[float], b: list[float]) -> float:
    dot = sum(x * y for x, y in zip(a, b))
    norm_a = math.sqrt(sum(x ** 2 for x in a))
    norm_b = math.sqrt(sum(x ** 2 for x in b))
    if norm_a == 0 or norm_b == 0:
        return 0.0
    return dot / (norm_a * norm_b)


def get_resume_embedding(resume_id: str) -> list[float] | None:
    from supabase import create_client
    client = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    result = client.table("resumes").select("embedding, skills").eq("id", resume_id).single().execute()
    return result.data.get("embedding") if result.data else None


def get_recent_jobs(limit: int = 200) -> list[dict[str, Any]]:
    from supabase import create_client
    client = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    result = client.table("jobs") \
        .select("id, title, company, tags, embedding") \
        .eq("status", "active") \
        .order("posted_at", desc=True) \
        .limit(limit) \
        .execute()
    return result.data or []


def enrich_basic(scored: list[dict], resume_id: str) -> list[dict]:
    """Add minimal metadata for free-tier matches."""
    return [
        {
            **item,
            "score": round(item["raw_score"] * 100, 1),
            "highlights": [],
            "skill_gaps": [],
            "tier": "basic",
        }
        for item in scored
    ]


def llm_rerank(scored: list[dict], resume_id: str, user_plan: str) -> list[dict]:
    """
    LLM-powered reranking with highlights and skill gap analysis.
    Uses GPT-4.1 mini for Pro, GPT-4.1 for Teams/Enterprise.
    """
    model = "openai/gpt-4.1" if user_plan in ("teams", "enterprise") else "openai/gpt-4.1-mini"

    from supabase import create_client
    client = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])

    resume = client.table("resumes").select("skills, summary, experience_years").eq("id", resume_id).single().execute()
    resume_data = resume.data or {}

    enriched = []
    for item in scored:
        job = client.table("jobs").select("title, company, tags, description").eq("id", item["job_id"]).single().execute()
        if not job.data:
            continue

        job_data = job.data
        prompt = f"""Given this candidate and job, provide match analysis.

Candidate:
- Skills: {', '.join(resume_data.get('skills', []))}
- Experience: {resume_data.get('experience_years', 0)} years
- Summary: {resume_data.get('summary', '')}

Job: {job_data['title']} at {job_data['company']}
Tags: {', '.join(job_data.get('tags', []))}
Description (excerpt): {(job_data.get('description') or '')[:1000]}

Respond with JSON:
{{
  "adjusted_score": 85,
  "highlights": ["2-3 specific reasons this candidate is strong"],
  "skill_gaps": ["missing skills, if any"]
}}
adjusted_score is 0-100. Be precise. Highlights should reference actual skills."""

        try:
            resp = httpx.post(
                "https://openrouter.ai/api/v1/chat/completions",
                headers={"Authorization": f"Bearer {os.environ['OPENROUTER_API_KEY']}"},
                json={
                    "model": model,
                    "messages": [{"role": "user", "content": prompt}],
                    "response_format": {"type": "json_object"},
                    "temperature": 0.1,
                    "max_tokens": 300,
                },
                timeout=20,
            )
            analysis = resp.json()["choices"][0]["message"]["content"]
            import json
            parsed = json.loads(analysis)
        except Exception:
            parsed = {"adjusted_score": round(item["raw_score"] * 100, 1), "highlights": [], "skill_gaps": []}

        enriched.append({
            "job_id": item["job_id"],
            "raw_score": item["raw_score"],
            "score": parsed.get("adjusted_score", round(item["raw_score"] * 100, 1)),
            "highlights": parsed.get("highlights", []),
            "skill_gaps": parsed.get("skill_gaps", []),
            "tier": "llm",
        })

    enriched.sort(key=lambda x: x["score"], reverse=True)
    return enriched


def store_match_scores(user_id: str, matches: list[dict]) -> None:
    from supabase import create_client
    from datetime import datetime, timezone

    client = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])

    rows = [
        {
            "user_id": user_id,
            "job_id": m["job_id"],
            "score": m["score"],
            "highlights": m.get("highlights", []),
            "skill_gaps": m.get("skill_gaps", []),
            "computed_at": datetime.now(timezone.utc).isoformat(),
        }
        for m in matches
    ]

    client.table("job_matches").upsert(rows, on_conflict="user_id,job_id").execute()
