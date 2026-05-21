terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

provider "google" {
  project = var.gcp_project
  region  = var.gcp_region
}

variable "gcp_project" {
  description = "GCP project ID"
  type        = string
}

variable "gcp_region" {
  description = "GCP region"
  type        = string
  default     = "us-central1"
}

variable "api_image" {
  description = "Docker image for the API service"
  type        = string
}

variable "worker_image" {
  description = "Docker image for the worker service"
  type        = string
}

variable "redis_url" {
  description = "Redis connection URL (Upstash)"
  type        = string
  sensitive   = true
}

# ── Cloud Run: API Service ─────────────────────────────────────────────────────

resource "google_cloud_run_v2_service" "api" {
  name     = "remoteai-api"
  location = var.gcp_region

  template {
    scaling {
      min_instance_count = 1
      max_instance_count = 20
    }

    containers {
      image = var.api_image

      ports {
        container_port = 4000
      }

      resources {
        limits = {
          cpu    = "2"
          memory = "1Gi"
        }
        startup_cpu_boost = true
      }

      env {
        name  = "NODE_ENV"
        value = "production"
      }

      env {
        name = "REDIS_URL"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.redis_url.secret_id
            version = "latest"
          }
        }
      }

      startup_probe {
        http_get {
          path = "/health"
          port = 4000
        }
        initial_delay_seconds = 5
        period_seconds        = 10
        failure_threshold     = 3
      }

      liveness_probe {
        http_get {
          path = "/health"
          port = 4000
        }
        period_seconds    = 30
        failure_threshold = 3
      }
    }
  }

  traffic {
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
    percent = 100
  }
}

resource "google_cloud_run_v2_service_iam_member" "api_public" {
  project  = var.gcp_project
  location = var.gcp_region
  name     = google_cloud_run_v2_service.api.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

# ── Cloud Run: Worker Service ─────────────────────────────────────────────────

resource "google_cloud_run_v2_job" "worker" {
  name     = "remoteai-worker"
  location = var.gcp_region

  template {
    template {
      containers {
        image = var.worker_image

        resources {
          limits = {
            cpu    = "4"
            memory = "4Gi"
          }
        }

        env {
          name = "REDIS_URL"
          value_source {
            secret_key_ref {
              secret  = google_secret_manager_secret.redis_url.secret_id
              version = "latest"
            }
          }
        }
      }

      max_retries = 3

      timeout = "3600s"
    }

    parallelism = 10
    task_count  = 1
  }
}

# ── Cloud Scheduler: Trigger worker job ───────────────────────────────────────

resource "google_cloud_scheduler_job" "worker_trigger" {
  name      = "remoteai-worker-trigger"
  region    = var.gcp_region
  schedule  = "*/5 * * * *"
  time_zone = "UTC"

  http_target {
    http_method = "POST"
    uri = "https://${var.gcp_region}-run.googleapis.com/apis/run.googleapis.com/v1/namespaces/${var.gcp_project}/jobs/remoteai-worker:run"

    oauth_token {
      service_account_email = google_service_account.scheduler.email
    }
  }
}

# ── Upstash Redis (managed via REST API) ──────────────────────────────────────
# Redis is provisioned on Upstash. The connection URL is stored as a secret.

resource "google_secret_manager_secret" "redis_url" {
  secret_id = "remoteai-redis-url"

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "redis_url" {
  secret      = google_secret_manager_secret.redis_url.id
  secret_data = var.redis_url
}

# ── Service Accounts ──────────────────────────────────────────────────────────

resource "google_service_account" "api" {
  account_id   = "remoteai-api-sa"
  display_name = "RemoteAI Jobs API Service Account"
}

resource "google_service_account" "scheduler" {
  account_id   = "remoteai-scheduler-sa"
  display_name = "RemoteAI Jobs Scheduler Service Account"
}

resource "google_project_iam_member" "scheduler_run_invoker" {
  project = var.gcp_project
  role    = "roles/run.invoker"
  member  = "serviceAccount:${google_service_account.scheduler.email}"
}

# ── Outputs ───────────────────────────────────────────────────────────────────

output "api_url" {
  value       = google_cloud_run_v2_service.api.uri
  description = "Cloud Run API service URL"
}

output "worker_job_name" {
  value       = google_cloud_run_v2_job.worker.name
  description = "Cloud Run worker job name"
}
