"""Shared pytest fixtures and configuration."""

import os
import pytest


def pytest_configure(config):
    """Register custom markers."""
    config.addinivalue_line("markers", "unit: fast unit tests with no external deps")
    config.addinivalue_line("markers", "api: API integration tests requiring running services")
    config.addinivalue_line("markers", "e2e: end-to-end browser tests requiring full stack")
    config.addinivalue_line("markers", "slow: tests that take > 5 seconds")


@pytest.fixture(scope="session", autouse=True)
def set_test_env():
    """Set test environment variables."""
    os.environ.setdefault("SUPABASE_URL", "https://test.supabase.co")
    os.environ.setdefault("SUPABASE_SERVICE_ROLE_KEY", "test-service-role-key")
    os.environ.setdefault("OPENROUTER_API_KEY", "test-openrouter-key")
    os.environ.setdefault("REDIS_URL", "redis://localhost:6379/1")
    os.environ.setdefault("STRIPE_SECRET_KEY", "sk_test_xxxx")
    os.environ.setdefault("NODE_ENV", "test")


@pytest.fixture
def mock_supabase(mocker):
    """Mock Supabase client to avoid real DB calls in unit tests."""
    mock = mocker.patch("supabase.create_client")
    mock_client = mocker.MagicMock()
    mock.return_value = mock_client
    return mock_client


@pytest.fixture
def mock_openrouter(mocker):
    """Mock OpenRouter API calls."""
    mock = mocker.patch("httpx.post")
    mock.return_value.json.return_value = {
        "choices": [{"message": {"content": '{"skills": ["Python"], "health_score": 80, "experience_years": 3, "education": [], "job_titles": ["Engineer"], "summary": "Test", "suggestions": []}'}}]
    }
    mock.return_value.raise_for_status = lambda: None
    return mock
