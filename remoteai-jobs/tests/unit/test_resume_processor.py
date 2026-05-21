"""Unit tests for resume processor worker."""

import pytest
from unittest.mock import patch, MagicMock, mock_open
from io import BytesIO


class TestExtractText:
    def test_raises_for_unsupported_format(self):
        from services.resume_processor.worker import extract_text
        with pytest.raises(ValueError, match="Unsupported file type"):
            extract_text(b"...", "resume.txt")

    def test_raises_for_missing_extension(self):
        from services.resume_processor.worker import extract_text
        with pytest.raises(ValueError):
            extract_text(b"...", "resume")

    @patch("services.resume_processor.worker._extract_pdf")
    def test_dispatches_pdf(self, mock_extract):
        from services.resume_processor.worker import extract_text
        mock_extract.return_value = "Jane Doe\nSoftware Engineer"
        result = extract_text(b"%PDF...", "resume.pdf")
        mock_extract.assert_called_once_with(b"%PDF...")
        assert result == "Jane Doe\nSoftware Engineer"

    @patch("services.resume_processor.worker._extract_docx")
    def test_dispatches_docx(self, mock_extract):
        from services.resume_processor.worker import extract_text
        mock_extract.return_value = "John Smith\nData Scientist"
        result = extract_text(b"PK...", "resume.docx")
        mock_extract.assert_called_once_with(b"PK...")
        assert result == "John Smith\nData Scientist"


class TestParsedResumeModel:
    def test_valid_model_construction(self):
        from services.resume_processor.worker import ParsedResume
        pr = ParsedResume(
            raw_text="Jane Doe Software Engineer",
            skills=["Python", "FastAPI"],
            experience_years=5.0,
            education=[{"degree": "BS CS", "institution": "MIT", "year": 2019}],
            job_titles=["Software Engineer"],
            summary="Experienced engineer.",
            health_score=82,
            suggestions=["Add quantified achievements"],
        )
        assert pr.health_score == 82
        assert "Python" in pr.skills

    def test_health_score_is_int(self):
        from services.resume_processor.worker import ParsedResume
        pr = ParsedResume(
            raw_text="",
            skills=[],
            experience_years=0,
            education=[],
            job_titles=[],
            summary="",
            health_score=75,
            suggestions=[],
        )
        assert isinstance(pr.health_score, int)


class TestModelSelection:
    def test_pro_uses_premium_embed_model(self):
        from services.resume_processor.worker import PRO_EMBED_MODEL
        assert "3-small" in PRO_EMBED_MODEL or "3" in PRO_EMBED_MODEL

    def test_free_uses_standard_embed_model(self):
        from services.resume_processor.worker import FREE_EMBED_MODEL
        assert "ada" in FREE_EMBED_MODEL or "embedding" in FREE_EMBED_MODEL
