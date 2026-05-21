"""
Job Ingestion Worker
Scrapes remote job listings from multiple sources, deduplicates, and indexes them.
"""

from __future__ import annotations

import hashlib
import logging
import os
from datetime import datetime, timezone
from typing import Any

import httpx
from celery import shared_task
from pydantic import BaseModel, HttpUrl

log = logging.getLogger(__name__)

SOURCES = [
    {"name": "remotive", "url": "https://remotive.com/api/remote-jobs", "parser": "parse_remotive"},
    {"name": "remoteok", "url": "https://remoteok.com/api", "parser": "parse_remoteok"},
    {"name": "weworkremotely", "url": "https://weworkremotely.com/remote-jobs.rss", "parser": "parse_wwr_rss"},
]


class JobListing(BaseModel):
    title: str
    company: str
    location: str
    description: str
    apply_url: str
    salary_min: int | None = None
    salary_max: int | None = None
    currency: str = "USD"
    tags: list[str] = []
    source: str
    remote_verified: bool = True
    posted_at: datetime


@shared_task(
    name="job_ingestion.ingest_all",
    queue="ingestion",
)
def ingest_all() -> dict:
    """Scheduled task: runs every 15 minutes via Celery Beat."""
    log.info("Starting job ingestion run")
    total_new = 0

    for source in SOURCES:
        try:
            new = ingest_source(source)
            total_new += new
            log.info(f"Source {source['name']}: +{new} new jobs")
        except Exception as exc:
            log.error(f"Ingestion failed for {source['name']}: {exc}", exc_info=True)

    log.info(f"Ingestion complete — {total_new} new jobs indexed")
    return {"new_jobs": total_new, "timestamp": datetime.now(timezone.utc).isoformat()}


@shared_task(
    name="job_ingestion.ingest_source",
    bind=True,
    max_retries=2,
    default_retry_delay=30,
    queue="ingestion",
)
def ingest_source(self, source: dict) -> int:
    """Ingest a single job source."""
    try:
        resp = httpx.get(source["url"], timeout=20, headers={"User-Agent": "RemoteAI Jobs Bot/1.0"})
        resp.raise_for_status()
    except httpx.HTTPError as exc:
        raise self.retry(exc=exc)

    parser = globals()[source["parser"]]
    jobs = parser(resp, source["name"])

    new_count = 0
    for job in jobs:
        if store_if_new(job):
            embed_job.delay(job.model_dump(mode="json"))
            new_count += 1

    return new_count


def parse_remotive(resp: httpx.Response, source: str) -> list[JobListing]:
    data = resp.json()
    jobs = []
    for item in data.get("jobs", []):
        jobs.append(JobListing(
            title=item["title"],
            company=item["company_name"],
            location=item.get("candidate_required_location", "Remote"),
            description=item.get("description", "")[:5000],
            apply_url=item["url"],
            tags=item.get("tags", []),
            source=source,
            posted_at=datetime.fromisoformat(item["publication_date"]),
        ))
    return jobs


def parse_remoteok(resp: httpx.Response, source: str) -> list[JobListing]:
    items = resp.json()
    jobs = []
    for item in items:
        if not isinstance(item, dict) or "position" not in item:
            continue
        salary_text = item.get("salary", "")
        salary_min, salary_max = _parse_salary(salary_text)
        jobs.append(JobListing(
            title=item["position"],
            company=item.get("company", "Unknown"),
            location="Remote",
            description=item.get("description", "")[:5000],
            apply_url=item.get("url", f"https://remoteok.com/jobs/{item.get('id', '')}"),
            tags=item.get("tags", []),
            salary_min=salary_min,
            salary_max=salary_max,
            source=source,
            posted_at=datetime.fromtimestamp(item.get("epoch", 0), tz=timezone.utc),
        ))
    return jobs


def parse_wwr_rss(resp: httpx.Response, source: str) -> list[JobListing]:
    import xml.etree.ElementTree as ET

    root = ET.fromstring(resp.text)
    jobs = []
    for item in root.findall(".//item"):
        title = item.findtext("title", "")
        company = item.findtext("{https://weworkremotely.com}company", "Unknown")
        description = item.findtext("description", "")[:5000]
        link = item.findtext("link", "")
        pub_date = item.findtext("pubDate", "")

        if not title or not link:
            continue

        try:
            posted_at = datetime.strptime(pub_date, "%a, %d %b %Y %H:%M:%S %z")
        except ValueError:
            posted_at = datetime.now(timezone.utc)

        jobs.append(JobListing(
            title=title,
            company=company,
            location="Remote",
            description=description,
            apply_url=link,
            source=source,
            posted_at=posted_at,
        ))
    return jobs


def _content_hash(job: JobListing) -> str:
    key = f"{job.title}|{job.company}|{job.apply_url}".lower()
    return hashlib.sha256(key.encode()).hexdigest()


def store_if_new(job: JobListing) -> bool:
    """Insert job if content hash doesn't already exist. Returns True if inserted."""
    from supabase import create_client

    client = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    content_hash = _content_hash(job)

    existing = client.table("jobs").select("id").eq("content_hash", content_hash).execute()
    if existing.data:
        return False

    client.table("jobs").insert({
        **job.model_dump(mode="json"),
        "content_hash": content_hash,
        "status": "active",
    }).execute()
    return True


@shared_task(name="job_ingestion.embed_job", queue="embedding")
def embed_job(job_dict: dict[str, Any]) -> None:
    """Generate and store embedding for a job listing."""
    job = JobListing(**job_dict)
    text = f"{job.title}\n{job.company}\n{' '.join(job.tags)}\n{job.description[:3000]}"

    resp = httpx.post(
        "https://openrouter.ai/api/v1/embeddings",
        headers={"Authorization": f"Bearer {os.environ['OPENROUTER_API_KEY']}"},
        json={"model": "text-embedding-ada-002", "input": text},
        timeout=15,
    )
    resp.raise_for_status()
    embedding = resp.json()["data"][0]["embedding"]

    from supabase import create_client
    client = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    client.table("jobs").update({"embedding": embedding}).eq("apply_url", job.apply_url).execute()


def _parse_salary(text: str) -> tuple[int | None, int | None]:
    """Parse salary range from text like '$120k - $180k'."""
    if not text:
        return None, None
    matches = re.findall(r"\$?(\d+)k?", text.lower().replace(",", ""))
    if len(matches) >= 2:
        a, b = int(matches[0]), int(matches[1])
        if a < 1000:
            a *= 1000
        if b < 1000:
            b *= 1000
        return a, b
    return None, None


import re  # noqa: E402 — moved to bottom to avoid circular issues at module level
