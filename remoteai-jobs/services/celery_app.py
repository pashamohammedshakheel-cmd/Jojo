"""
Celery application configuration for RemoteAI Jobs.
"""

import os
from celery import Celery
from celery.schedules import crontab

celery_app = Celery(
    "remoteai",
    broker=os.environ.get("REDIS_URL", "redis://localhost:6379/0"),
    backend=os.environ.get("REDIS_URL", "redis://localhost:6379/0"),
    include=[
        "services.resume_processor.worker",
        "services.job_ingestion.worker",
        "services.scoring.worker",
        "services.verification.worker",
    ],
)

celery_app.conf.update(
    task_serializer="json",
    accept_content=["json"],
    result_serializer="json",
    timezone="UTC",
    enable_utc=True,
    task_track_started=True,
    task_acks_late=True,
    worker_prefetch_multiplier=1,
    result_expires=3600,
    task_routes={
        "resume_processor.*": {"queue": "resume"},
        "job_ingestion.*": {"queue": "ingestion"},
        "scoring.*": {"queue": "scoring-pro"},
        "verification.*": {"queue": "verification"},
    },
    task_queues={
        "resume": {"exchange": "resume", "routing_key": "resume"},
        "ingestion": {"exchange": "ingestion", "routing_key": "ingestion"},
        "scoring-pro": {"exchange": "scoring", "routing_key": "pro", "priority": 10},
        "scoring-free": {"exchange": "scoring", "routing_key": "free", "priority": 1},
        "verification": {"exchange": "verification", "routing_key": "verification"},
        "embedding": {"exchange": "embedding", "routing_key": "embedding"},
    },
    beat_schedule={
        "ingest-jobs-every-15-min": {
            "task": "job_ingestion.ingest_all",
            "schedule": crontab(minute="*/15"),
        },
        "reset-daily-usage-midnight": {
            "task": "usage.reset_daily_usage",
            "schedule": crontab(hour=0, minute=0),
        },
        "cleanup-expired-sessions": {
            "task": "auth.cleanup_sessions",
            "schedule": crontab(hour=2, minute=0),
        },
    },
)
