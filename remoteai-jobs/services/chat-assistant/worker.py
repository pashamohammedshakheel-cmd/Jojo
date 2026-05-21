"""
Chat Assistant Worker
Handles AI career coaching, cover letter generation, and Q&A.
"""

from __future__ import annotations

import logging
import os
from typing import AsyncIterator

import httpx
from fastapi import FastAPI, HTTPException, Header
from fastapi.responses import StreamingResponse
from pydantic import BaseModel

log = logging.getLogger(__name__)

FREE_MODEL = "meta-llama/llama-3.3-70b-instruct"
PRO_MODEL = "openai/gpt-4.1"
FREE_DAILY_LIMIT = 10
FREE_MONTHLY_TOKENS = 100_000

app = FastAPI(title="RemoteAI Chat Assistant")

SYSTEM_PROMPT = """You are an expert AI career coach specializing in remote work, tech careers, and AI/ML roles.
You help job seekers craft compelling applications, prepare for interviews, and advance their careers.
Be specific, actionable, and encouraging. Avoid generic advice — tailor responses to the user's situation.
Do not make up job listings or company facts. If uncertain, say so."""


class ChatRequest(BaseModel):
    message: str
    context: str = "general"
    context_id: str | None = None
    resume_summary: str | None = None
    job_description: str | None = None


class ChatConfig(BaseModel):
    user_id: str
    plan: str
    daily_messages_used: int
    monthly_tokens_used: int


def get_model(plan: str) -> str:
    if plan in ("pro", "teams", "enterprise"):
        return PRO_MODEL
    return FREE_MODEL


def build_system_prompt(req: ChatRequest) -> str:
    parts = [SYSTEM_PROMPT]
    if req.resume_summary:
        parts.append(f"\nUser's resume summary: {req.resume_summary}")
    if req.job_description:
        parts.append(f"\nJob they're targeting: {req.job_description[:1000]}")
    return "\n".join(parts)


async def stream_completion(
    message: str,
    system: str,
    model: str,
) -> AsyncIterator[str]:
    """Stream tokens from OpenRouter."""
    async with httpx.AsyncClient(timeout=60) as client:
        async with client.stream(
            "POST",
            "https://openrouter.ai/api/v1/chat/completions",
            headers={
                "Authorization": f"Bearer {os.environ['OPENROUTER_API_KEY']}",
                "HTTP-Referer": "https://remoteaijobs.com",
            },
            json={
                "model": model,
                "messages": [
                    {"role": "system", "content": system},
                    {"role": "user", "content": message},
                ],
                "stream": True,
                "max_tokens": 1500,
                "temperature": 0.7,
            },
        ) as resp:
            resp.raise_for_status()
            async for line in resp.aiter_lines():
                if line.startswith("data: "):
                    data = line[6:]
                    if data == "[DONE]":
                        yield 'data: {"done": true}\n\n'
                        return
                    try:
                        import json
                        chunk = json.loads(data)
                        delta = chunk["choices"][0]["delta"].get("content", "")
                        if delta:
                            yield f'data: {json.dumps({"delta": delta})}\n\n'
                    except (KeyError, json.JSONDecodeError):
                        continue


@app.post("/chat")
async def chat(
    req: ChatRequest,
    authorization: str = Header(...),
) -> StreamingResponse:
    config = get_user_config(authorization)

    if config.plan == "free" and config.daily_messages_used >= FREE_DAILY_LIMIT:
        raise HTTPException(
            status_code=429,
            detail={
                "code": "PLAN_LIMIT_EXCEEDED",
                "message": f"Daily chat limit of {FREE_DAILY_LIMIT} messages reached on Free plan.",
                "upgrade_url": "/billing",
            },
        )

    model = get_model(config.plan)
    system = build_system_prompt(req)

    increment_usage(config.user_id)

    return StreamingResponse(
        stream_completion(req.message, system, model),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "X-Accel-Buffering": "no",
        },
    )


def get_user_config(auth_header: str) -> ChatConfig:
    """Verify JWT and fetch user plan + usage from Supabase."""
    import json
    import base64
    import os
    from supabase import create_client

    token = auth_header.replace("Bearer ", "")
    try:
        payload_b64 = token.split(".")[1]
        payload_b64 += "=" * (-len(payload_b64) % 4)
        payload = json.loads(base64.b64decode(payload_b64))
        user_id = payload.get("sub", "")
    except Exception:
        raise HTTPException(status_code=401, detail="Invalid token")

    client = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    result = client.table("user_usage").select("*").eq("user_id", user_id).single().execute()

    if not result.data:
        return ChatConfig(user_id=user_id, plan="free", daily_messages_used=0, monthly_tokens_used=0)

    data = result.data
    return ChatConfig(
        user_id=user_id,
        plan=data.get("plan", "free"),
        daily_messages_used=data.get("daily_chat_messages", 0),
        monthly_tokens_used=data.get("monthly_tokens", 0),
    )


def increment_usage(user_id: str) -> None:
    import os
    from supabase import create_client

    client = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    client.rpc("increment_chat_usage", {"p_user_id": user_id}).execute()
