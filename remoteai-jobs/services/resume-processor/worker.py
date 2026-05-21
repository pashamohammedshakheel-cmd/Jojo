"""
Resume Processor Worker
Parses uploaded resume files, extracts structured data, and generates embeddings.
"""

from __future__ import annotations

import io
import re
import json
import logging
from pathlib import Path
from typing import Any

import httpx
from celery import shared_task
from pydantic import BaseModel

from ..celery_app import celery_app  # noqa: F401 — registers the app

log = logging.getLogger(__name__)

FREE_EMBED_MODEL = "text-embedding-ada-002"
PRO_EMBED_MODEL = "text-embedding-3-small"


class ParsedResume(BaseModel):
    raw_text: str
    skills: list[str]
    experience_years: float
    education: list[dict[str, Any]]
    job_titles: list[str]
    summary: str
    health_score: int
    suggestions: list[str]


@shared_task(
    name="resume_processor.process_resume",
    bind=True,
    max_retries=3,
    default_retry_delay=10,
    queue="resume",
)
def process_resume(self, resume_id: str, file_bytes: bytes, filename: str, user_plan: str) -> dict:
    """
    Main entry point. Called after resume upload.

    Args:
        resume_id: UUID of the resume record in Supabase.
        file_bytes: Raw file content.
        filename: Original filename (used to determine parser).
        user_plan: "free" | "starter" | "pro" | "teams" | "enterprise"

    Returns:
        Parsed resume dict with embedding stored separately.
    """
    log.info(f"Processing resume {resume_id} ({filename}) for plan={user_plan}")

    try:
        raw_text = extract_text(file_bytes, filename)
        parsed = parse_resume_with_llm(raw_text, user_plan)
        embedding = generate_embedding(raw_text, user_plan)

        store_results(resume_id, parsed, embedding)

        log.info(f"Resume {resume_id} processed — health_score={parsed.health_score}")
        return parsed.model_dump()

    except Exception as exc:
        log.error(f"Resume processing failed for {resume_id}: {exc}", exc_info=True)
        raise self.retry(exc=exc)


def extract_text(file_bytes: bytes, filename: str) -> str:
    """Extract plain text from PDF or DOCX."""
    ext = Path(filename).suffix.lower()

    if ext == ".pdf":
        return _extract_pdf(file_bytes)
    elif ext in (".docx", ".doc"):
        return _extract_docx(file_bytes)
    else:
        raise ValueError(f"Unsupported file type: {ext}")


def _extract_pdf(file_bytes: bytes) -> str:
    try:
        import pdfplumber

        with pdfplumber.open(io.BytesIO(file_bytes)) as pdf:
            pages = [page.extract_text() or "" for page in pdf.pages]
            return "\n".join(pages).strip()
    except ImportError:
        log.warning("pdfplumber not available, falling back to PyPDF2")
        import PyPDF2

        reader = PyPDF2.PdfReader(io.BytesIO(file_bytes))
        return "\n".join(p.extract_text() or "" for p in reader.pages).strip()


def _extract_docx(file_bytes: bytes) -> str:
    from docx import Document

    doc = Document(io.BytesIO(file_bytes))
    return "\n".join(p.text for p in doc.paragraphs if p.text.strip())


def parse_resume_with_llm(raw_text: str, user_plan: str) -> ParsedResume:
    """Use an LLM to extract structured data from resume text."""
    import os

    model = "openai/gpt-4.1-mini" if user_plan in ("pro", "teams", "enterprise") else "mistralai/mistral-7b-instruct"

    prompt = f"""Extract structured information from this resume. Return valid JSON only.

Resume text:
{raw_text[:8000]}

JSON schema:
{{
  "skills": ["list", "of", "skills"],
  "experience_years": 0.0,
  "education": [{{"degree": "...", "institution": "...", "year": 2024}}],
  "job_titles": ["Most Recent Title", "Previous Title"],
  "summary": "2-3 sentence professional summary",
  "health_score": 75,
  "suggestions": ["Specific improvement 1", "Specific improvement 2"]
}}

health_score (0-100): score based on completeness, quantified achievements, keywords, formatting.
suggestions: 2-4 specific, actionable improvements.
"""

    resp = httpx.post(
        "https://openrouter.ai/api/v1/chat/completions",
        headers={
            "Authorization": f"Bearer {os.environ['OPENROUTER_API_KEY']}",
            "HTTP-Referer": "https://remoteaijobs.com",
        },
        json={
            "model": model,
            "messages": [{"role": "user", "content": prompt}],
            "response_format": {"type": "json_object"},
            "temperature": 0.1,
        },
        timeout=30,
    )
    resp.raise_for_status()

    data = json.loads(resp.json()["choices"][0]["message"]["content"])
    return ParsedResume(raw_text=raw_text, **data)


def generate_embedding(text: str, user_plan: str) -> list[float]:
    """Generate a vector embedding for the resume text."""
    import os

    model = PRO_EMBED_MODEL if user_plan in ("pro", "teams", "enterprise") else FREE_EMBED_MODEL

    resp = httpx.post(
        "https://openrouter.ai/api/v1/embeddings",
        headers={"Authorization": f"Bearer {os.environ['OPENROUTER_API_KEY']}"},
        json={"model": model, "input": text[:8000]},
        timeout=15,
    )
    resp.raise_for_status()
    return resp.json()["data"][0]["embedding"]


def store_results(resume_id: str, parsed: ParsedResume, embedding: list[float]) -> None:
    """Persist parsed resume data and embedding to Supabase."""
    import os
    from supabase import create_client

    client = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])

    client.table("resumes").update({
        "status": "ready",
        "raw_text": parsed.raw_text,
        "skills": parsed.skills,
        "experience_years": parsed.experience_years,
        "education": parsed.education,
        "job_titles": parsed.job_titles,
        "summary": parsed.summary,
        "health_score": parsed.health_score,
        "suggestions": parsed.suggestions,
        "embedding": embedding,
    }).eq("id", resume_id).execute()

    log.info(f"Stored parsed resume + embedding for {resume_id}")
