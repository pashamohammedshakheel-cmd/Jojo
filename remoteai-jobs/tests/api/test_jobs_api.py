"""API integration tests for the jobs endpoints."""

import pytest
import httpx


BASE_URL = "http://localhost:4000"


@pytest.fixture
def client():
    return httpx.Client(base_url=BASE_URL, timeout=10)


@pytest.fixture
def auth_headers(client):
    resp = client.post("/api/auth/login", json={
        "email": "testuser@example.com",
        "password": "test-password-123",
    })
    if resp.status_code == 200:
        token = resp.json()["session"]["access_token"]
        return {"Authorization": f"Bearer {token}"}
    return {}


class TestHealthEndpoint:
    def test_health_returns_200(self, client):
        resp = client.get("/health")
        assert resp.status_code == 200

    def test_health_has_status_ok(self, client):
        resp = client.get("/health")
        data = resp.json()
        assert data["status"] == "ok"

    def test_health_has_version(self, client):
        resp = client.get("/health")
        data = resp.json()
        assert "version" in data


class TestJobsListEndpoint:
    def test_jobs_list_returns_200(self, client):
        resp = client.get("/api/jobs")
        assert resp.status_code == 200

    def test_jobs_list_has_expected_shape(self, client):
        resp = client.get("/api/jobs")
        data = resp.json()
        assert "jobs" in data
        assert "total" in data
        assert isinstance(data["jobs"], list)

    def test_jobs_list_respects_limit_param(self, client):
        resp = client.get("/api/jobs?limit=5")
        data = resp.json()
        assert len(data["jobs"]) <= 5

    def test_jobs_list_invalid_limit_returns_422(self, client):
        resp = client.get("/api/jobs?limit=abc")
        assert resp.status_code == 422

    def test_jobs_search_with_query(self, client):
        resp = client.get("/api/jobs?q=python+engineer")
        assert resp.status_code == 200
        data = resp.json()
        assert "jobs" in data


class TestJobDetailEndpoint:
    def test_nonexistent_job_returns_404(self, client):
        resp = client.get("/api/jobs/00000000-0000-0000-0000-000000000000")
        assert resp.status_code == 404

    def test_invalid_uuid_returns_422(self, client):
        resp = client.get("/api/jobs/not-a-uuid")
        assert resp.status_code == 422


class TestJobMatchesEndpoint:
    def test_unauthenticated_request_returns_401(self, client):
        resp = client.get("/api/jobs/matches")
        assert resp.status_code == 401

    def test_authenticated_request_returns_200(self, client, auth_headers):
        if not auth_headers:
            pytest.skip("Auth not available in test environment")
        resp = client.get("/api/jobs/matches", headers=auth_headers)
        assert resp.status_code == 200

    def test_matches_response_shape(self, client, auth_headers):
        if not auth_headers:
            pytest.skip("Auth not available in test environment")
        resp = client.get("/api/jobs/matches", headers=auth_headers)
        data = resp.json()
        assert "matches" in data
        assert "plan" in data


class TestBillingPlansEndpoint:
    def test_plans_returns_200(self, client):
        resp = client.get("/api/billing/plans")
        assert resp.status_code == 200

    def test_plans_has_free_tier(self, client):
        resp = client.get("/api/billing/plans")
        data = resp.json()
        plan_ids = [p["id"] for p in data["plans"]]
        assert "free" in plan_ids

    def test_plans_has_pro_tier(self, client):
        resp = client.get("/api/billing/plans")
        data = resp.json()
        plan_ids = [p["id"] for p in data["plans"]]
        assert "pro" in plan_ids

    def test_free_plan_has_zero_price(self, client):
        resp = client.get("/api/billing/plans")
        data = resp.json()
        free_plan = next(p for p in data["plans"] if p["id"] == "free")
        assert free_plan["price_monthly"] == 0
