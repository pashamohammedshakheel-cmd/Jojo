"""Unit tests for the scoring worker."""

import math
import pytest
from unittest.mock import patch, MagicMock

from services.scoring.worker import (
    cosine_similarity,
    enrich_basic,
    FREE_DAILY_LIMIT,
    PRO_DAILY_LIMIT,
)


class TestCosineSimilarity:
    def test_identical_vectors_return_1(self):
        v = [1.0, 0.0, 0.0]
        assert cosine_similarity(v, v) == pytest.approx(1.0)

    def test_orthogonal_vectors_return_0(self):
        a = [1.0, 0.0]
        b = [0.0, 1.0]
        assert cosine_similarity(a, b) == pytest.approx(0.0)

    def test_opposite_vectors_return_negative_1(self):
        a = [1.0, 0.0]
        b = [-1.0, 0.0]
        assert cosine_similarity(a, b) == pytest.approx(-1.0)

    def test_zero_vector_returns_0(self):
        a = [0.0, 0.0, 0.0]
        b = [1.0, 2.0, 3.0]
        assert cosine_similarity(a, b) == 0.0

    def test_symmetry(self):
        a = [0.5, 0.3, 0.8]
        b = [0.1, 0.9, 0.4]
        assert cosine_similarity(a, b) == pytest.approx(cosine_similarity(b, a))

    def test_known_value(self):
        a = [1.0, 1.0]
        b = [1.0, 0.0]
        expected = 1.0 / math.sqrt(2)
        assert cosine_similarity(a, b) == pytest.approx(expected, rel=1e-5)


class TestEnrichBasic:
    def test_converts_raw_score_to_percentage(self):
        scored = [{"job_id": "abc", "raw_score": 0.75}]
        result = enrich_basic(scored, "resume-id")
        assert result[0]["score"] == pytest.approx(75.0, rel=0.01)

    def test_adds_empty_highlights_and_skill_gaps(self):
        scored = [{"job_id": "abc", "raw_score": 0.9}]
        result = enrich_basic(scored, "resume-id")
        assert result[0]["highlights"] == []
        assert result[0]["skill_gaps"] == []

    def test_marks_tier_as_basic(self):
        scored = [{"job_id": "abc", "raw_score": 0.9}]
        result = enrich_basic(scored, "resume-id")
        assert result[0]["tier"] == "basic"

    def test_preserves_job_id(self):
        scored = [{"job_id": "xyz-123", "raw_score": 0.5}]
        result = enrich_basic(scored, "resume-id")
        assert result[0]["job_id"] == "xyz-123"

    def test_handles_empty_list(self):
        result = enrich_basic([], "resume-id")
        assert result == []

    def test_handles_multiple_jobs(self):
        scored = [
            {"job_id": "a", "raw_score": 0.9},
            {"job_id": "b", "raw_score": 0.6},
        ]
        result = enrich_basic(scored, "resume-id")
        assert len(result) == 2
        assert result[0]["score"] == pytest.approx(90.0, rel=0.01)
        assert result[1]["score"] == pytest.approx(60.0, rel=0.01)


class TestPlanLimits:
    def test_free_daily_limit_is_5(self):
        assert FREE_DAILY_LIMIT == 5

    def test_pro_daily_limit_is_large(self):
        assert PRO_DAILY_LIMIT >= 1000
