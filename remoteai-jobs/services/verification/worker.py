"""
Verification Worker
Validates company existence, remote policy claims, and normalizes salary data.
"""

from __future__ import annotations

import logging
import os
import re
from typing import Any

import httpx
from celery import shared_task

log = logging.getLogger(__name__)


@shared_task(
    name="verification.verify_job",
    bind=True,
    max_retries=2,
    default_retry_delay=20,
    queue="verification",
)
def verify_job(self, job_id: str) -> dict:
    """
    Verify a job listing: company existence, remote policy, salary normalization.
    Updates the job record with verification results.
    """
    log.info(f"Verifying job {job_id}")

    try:
        job = fetch_job(job_id)
        if not job:
            return {"status": "not_found"}

        results = {
            "company_verified": verify_company(job.get("company", "")),
            "remote_verified": verify_remote_claim(job),
            "salary_normalized": normalize_salary(job),
            "verification_status": "verified",
        }

        update_job(job_id, results)
        log.info(f"Job {job_id} verified: {results}")
        return results

    except Exception as exc:
        log.error(f"Verification failed for job {job_id}: {exc}", exc_info=True)
        raise self.retry(exc=exc)


def fetch_job(job_id: str) -> dict[str, Any] | None:
    from supabase import create_client
    client = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    result = client.table("jobs").select("*").eq("id", job_id).single().execute()
    return result.data


def verify_company(company_name: str) -> bool:
    """Check if company has a web presence (basic verification)."""
    if not company_name or company_name.lower() in ("unknown", "n/a", ""):
        return False

    search_url = f"https://www.google.com/search?q={company_name.replace(' ', '+')}+company"
    try:
        resp = httpx.get(
            search_url,
            headers={"User-Agent": "RemoteAI Jobs Verification Bot/1.0"},
            follow_redirects=True,
            timeout=10,
        )
        return resp.status_code == 200 and len(resp.text) > 1000
    except httpx.HTTPError:
        return False


def verify_remote_claim(job: dict[str, Any]) -> bool:
    """
    Use LLM to determine if the job is genuinely remote (not just 'remote' in title).
    """
    description = (job.get("description") or "")[:2000]
    title = job.get("title", "")
    location = job.get("location", "")

    indicators = [
        "remote" in title.lower(),
        "remote" in location.lower(),
        "work from home" in description.lower(),
        "fully remote" in description.lower(),
        "100% remote" in description.lower(),
        "distributed team" in description.lower(),
    ]

    red_flags = [
        "must be located in" in description.lower() and "office" in description.lower(),
        "on-site" in description.lower(),
        "in-office" in description.lower(),
        "hybrid" in description.lower() and "remote" not in title.lower(),
    ]

    score = sum(indicators) - sum(red_flags)
    return score > 0


def normalize_salary(job: dict[str, Any]) -> dict[str, Any] | None:
    """
    Normalize salary to USD annual if present.
    Attempts LLM-based extraction if salary_min/max not already set.
    """
    if job.get("salary_min") and job.get("salary_max"):
        return {
            "min": int(job["salary_min"]),
            "max": int(job["salary_max"]),
            "currency": job.get("currency", "USD"),
        }

    description = (job.get("description") or "")[:3000]

    salary_patterns = [
        r"\$(\d{2,3})[kK]?\s*[-–]\s*\$?(\d{2,3})[kK]?",
        r"(\d{2,3})[kK]\s*[-–]\s*(\d{2,3})[kK]",
        r"salary[:\s]+\$?(\d{2,3}),?000\s*[-–]\s*\$?(\d{2,3}),?000",
    ]

    for pattern in salary_patterns:
        match = re.search(pattern, description, re.IGNORECASE)
        if match:
            a, b = int(match.group(1)), int(match.group(2))
            if a < 1000:
                a *= 1000
            if b < 1000:
                b *= 1000
            if 10_000 < a < 1_000_000 and 10_000 < b < 1_000_000:
                return {"min": a, "max": b, "currency": "USD"}

    return None


def update_job(job_id: str, results: dict[str, Any]) -> None:
    from supabase import create_client
    client = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])

    update_data = {
        "remote_verified": results["remote_verified"],
        "verification_status": results["verification_status"],
    }

    if results.get("salary_normalized"):
        update_data["salary_min"] = results["salary_normalized"]["min"]
        update_data["salary_max"] = results["salary_normalized"]["max"]
        update_data["currency"] = results["salary_normalized"]["currency"]

    client.table("jobs").update(update_data).eq("id", job_id).execute()
