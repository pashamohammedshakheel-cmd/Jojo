"""Unit tests for verification worker."""

import pytest
from unittest.mock import patch, MagicMock


class TestVerifyRemoteClaim:
    def test_fully_remote_in_description(self):
        from services.verification.worker import verify_remote_claim
        job = {
            "title": "Software Engineer",
            "location": "Remote",
            "description": "This is a fully remote position. Work from home.",
        }
        assert verify_remote_claim(job) is True

    def test_onsite_in_description_flags_false(self):
        from services.verification.worker import verify_remote_claim
        job = {
            "title": "Software Engineer",
            "location": "San Francisco",
            "description": "You must be located in our SF office. On-site required.",
        }
        assert verify_remote_claim(job) is False

    def test_remote_in_title_scores_positive(self):
        from services.verification.worker import verify_remote_claim
        job = {
            "title": "Remote Python Developer",
            "location": "Worldwide",
            "description": "Join our distributed team.",
        }
        assert verify_remote_claim(job) is True

    def test_empty_description_uses_title_and_location(self):
        from services.verification.worker import verify_remote_claim
        job = {"title": "Remote Engineer", "location": "Remote", "description": ""}
        assert verify_remote_claim(job) is True


class TestNormalizeSalary:
    def test_already_normalized_returns_existing(self):
        from services.verification.worker import normalize_salary
        job = {"salary_min": 120000, "salary_max": 180000, "currency": "USD", "description": ""}
        result = normalize_salary(job)
        assert result == {"min": 120000, "max": 180000, "currency": "USD"}

    def test_extracts_k_notation_from_description(self):
        from services.verification.worker import normalize_salary
        job = {
            "salary_min": None,
            "salary_max": None,
            "description": "Salary range: $130k - $170k annually",
        }
        result = normalize_salary(job)
        assert result is not None
        assert result["min"] == 130_000
        assert result["max"] == 170_000

    def test_returns_none_if_no_salary_info(self):
        from services.verification.worker import normalize_salary
        job = {"salary_min": None, "salary_max": None, "description": "Competitive salary offered."}
        result = normalize_salary(job)
        assert result is None

    def test_extracts_full_number_format(self):
        from services.verification.worker import normalize_salary
        job = {
            "salary_min": None,
            "salary_max": None,
            "description": "salary: $120,000 - $160,000",
        }
        result = normalize_salary(job)
        assert result is not None
        assert result["min"] == 120_000
        assert result["max"] == 160_000
