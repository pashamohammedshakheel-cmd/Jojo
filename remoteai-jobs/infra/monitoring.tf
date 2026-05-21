terraform {
  required_providers {
    datadog = {
      source  = "DataDog/datadog"
      version = "~> 3.48"
    }
  }
}

provider "datadog" {
  api_key = var.datadog_api_key
  app_key = var.datadog_app_key
}

variable "datadog_api_key" {
  description = "Datadog API key"
  type        = string
  sensitive   = true
}

variable "datadog_app_key" {
  description = "Datadog APP key"
  type        = string
  sensitive   = true
}

variable "sentry_dsn" {
  description = "Sentry DSN"
  type        = string
  sensitive   = true
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "production"
}

# ── Datadog Monitors ──────────────────────────────────────────────────────────

resource "datadog_monitor" "api_error_rate" {
  name    = "[RemoteAI Jobs] API Error Rate High"
  type    = "metric alert"
  message = "API error rate is above 5%. Check Cloud Run logs. @slack-remoteai-alerts"

  query = "avg(last_5m):sum:trace.express.request.errors{env:${var.environment},service:remoteai-api}.as_rate() / sum:trace.express.request.hits{env:${var.environment},service:remoteai-api}.as_rate() * 100 > 5"

  thresholds = {
    critical = 5
    warning  = 2
  }

  notify_no_data    = false
  renotify_interval = 30
  include_tags      = true

  tags = ["env:${var.environment}", "service:remoteai-api", "team:backend"]
}

resource "datadog_monitor" "api_latency" {
  name    = "[RemoteAI Jobs] API P95 Latency High"
  type    = "metric alert"
  message = "API P95 latency exceeds 2s. @slack-remoteai-alerts"

  query = "avg(last_10m):p95:trace.express.request{env:${var.environment},service:remoteai-api} > 2000"

  thresholds = {
    critical = 2000
    warning  = 1000
  }

  notify_no_data    = false
  renotify_interval = 60
  include_tags      = true

  tags = ["env:${var.environment}", "service:remoteai-api"]
}

resource "datadog_monitor" "worker_queue_depth" {
  name    = "[RemoteAI Jobs] Celery Queue Depth High"
  type    = "metric alert"
  message = "Celery queue has >500 pending tasks. Scale workers. @slack-remoteai-alerts"

  query = "avg(last_5m):sum:celery.tasks.total{env:${var.environment}} - sum:celery.tasks.completed{env:${var.environment}} > 500"

  thresholds = {
    critical = 500
    warning  = 200
  }

  notify_no_data    = false
  renotify_interval = 15
  include_tags      = true

  tags = ["env:${var.environment}", "service:remoteai-workers"]
}

resource "datadog_monitor" "redis_memory" {
  name    = "[RemoteAI Jobs] Redis Memory Usage High"
  type    = "metric alert"
  message = "Redis memory usage above 80%. @pagerduty"

  query = "avg(last_5m):avg:redis.mem.used{env:${var.environment}} / avg:redis.mem.maxmemory{env:${var.environment}} * 100 > 80"

  thresholds = {
    critical = 80
    warning  = 65
  }

  notify_no_data    = false
  renotify_interval = 30
  include_tags      = true

  tags = ["env:${var.environment}", "service:redis"]
}

# ── Datadog Dashboard ─────────────────────────────────────────────────────────

resource "datadog_dashboard" "main" {
  title        = "RemoteAI Jobs — Platform Overview"
  description  = "Core platform metrics: API, workers, DB, AI costs"
  layout_type  = "ordered"
  is_read_only = false

  widget {
    group_definition {
      title       = "API Health"
      layout_type = "ordered"

      widget {
        timeseries_definition {
          title = "Request Rate vs Error Rate"
          request {
            q            = "sum:trace.express.request.hits{env:${var.environment}}.as_rate()"
            display_type = "line"
            style {
              palette    = "dog_classic"
              line_type  = "solid"
              line_width = "normal"
            }
          }
          yaxis {
            label = "req/s"
          }
        }
      }

      widget {
        query_value_definition {
          title = "P95 Latency (ms)"
          request {
            q          = "p95:trace.express.request{env:${var.environment}}"
            aggregator = "avg"
          }
          autoscale  = true
          precision  = 0
        }
      }
    }
  }

  widget {
    group_definition {
      title       = "Worker Metrics"
      layout_type = "ordered"

      widget {
        timeseries_definition {
          title = "Tasks Processed / min"
          request {
            q            = "derivative(sum:celery.tasks.completed{env:${var.environment}})"
            display_type = "bars"
          }
        }
      }
    }
  }
}

# ── Sentry (configured via SDK in application code) ───────────────────────────
# Sentry is initialized in the app using SENTRY_DSN environment variable.
# This block documents the expected configuration.

output "monitoring_summary" {
  value = {
    datadog_monitors = [
      datadog_monitor.api_error_rate.name,
      datadog_monitor.api_latency.name,
      datadog_monitor.worker_queue_depth.name,
      datadog_monitor.redis_memory.name,
    ]
    dashboard = datadog_dashboard.main.title
    sentry    = "Configured via SENTRY_DSN environment variable"
  }
}
