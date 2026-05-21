"""
End-to-end tests for critical user flows using Playwright.
Requires a running app stack (make docker-up) and PLAYWRIGHT_BASE_URL env var.
"""

import os
import pytest
from playwright.sync_api import Page, expect


BASE_URL = os.environ.get("PLAYWRIGHT_BASE_URL", "http://localhost:3000")


@pytest.fixture(scope="session")
def browser_context_args(browser_context_args):
    return {**browser_context_args, "base_url": BASE_URL}


class TestLandingPage:
    def test_landing_page_loads(self, page: Page):
        page.goto("/")
        expect(page).to_have_title(lambda t: "RemoteAI" in t)

    def test_hero_cta_is_visible(self, page: Page):
        page.goto("/")
        cta = page.get_by_role("link", name="Get Started Free")
        expect(cta).to_be_visible()

    def test_navigation_has_login_link(self, page: Page):
        page.goto("/")
        login = page.get_by_role("link", name="Sign In")
        expect(login).to_be_visible()

    def test_pricing_section_exists(self, page: Page):
        page.goto("/")
        page.get_by_text("Pricing").first.scroll_into_view_if_needed()
        expect(page.get_by_text("Free")).to_be_visible()
        expect(page.get_by_text("Pro")).to_be_visible()


class TestSignupFlow:
    def test_signup_page_loads(self, page: Page):
        page.goto("/signup")
        expect(page.get_by_label("Email")).to_be_visible()

    def test_signup_form_has_required_fields(self, page: Page):
        page.goto("/signup")
        expect(page.get_by_label("Email")).to_be_visible()
        expect(page.get_by_label("Password")).to_be_visible()

    def test_signup_with_invalid_email_shows_error(self, page: Page):
        page.goto("/signup")
        page.get_by_label("Email").fill("not-an-email")
        page.get_by_label("Password").fill("ValidPass123!")
        page.get_by_role("button", name="Create Account").click()
        expect(page.get_by_text("valid email")).to_be_visible()

    def test_signup_with_short_password_shows_error(self, page: Page):
        page.goto("/signup")
        page.get_by_label("Email").fill("test@example.com")
        page.get_by_label("Password").fill("short")
        page.get_by_role("button", name="Create Account").click()
        expect(page.get_by_text("8 characters")).to_be_visible()


class TestJobSearch:
    def test_job_search_page_loads(self, page: Page):
        page.goto("/jobs")
        expect(page.get_by_placeholder("Search jobs...")).to_be_visible()

    def test_search_returns_results(self, page: Page):
        page.goto("/jobs")
        page.get_by_placeholder("Search jobs...").fill("python")
        page.keyboard.press("Enter")
        page.wait_for_selector("[data-testid='job-card']", timeout=5000)
        cards = page.get_by_test_id("job-card")
        expect(cards.first).to_be_visible()

    def test_job_card_has_title_and_company(self, page: Page):
        page.goto("/jobs")
        page.wait_for_selector("[data-testid='job-card']", timeout=5000)
        card = page.get_by_test_id("job-card").first
        expect(card.get_by_test_id("job-title")).to_be_visible()
        expect(card.get_by_test_id("job-company")).to_be_visible()


class TestBillingPage:
    def test_pricing_page_loads(self, page: Page):
        page.goto("/pricing")
        expect(page.get_by_text("Free")).to_be_visible()
        expect(page.get_by_text("Pro")).to_be_visible()
        expect(page.get_by_text("Teams")).to_be_visible()

    def test_upgrade_button_redirects_to_auth(self, page: Page):
        page.goto("/pricing")
        page.get_by_role("button", name="Get Started").first.click()
        expect(page).to_have_url(lambda url: "/signup" in url or "/login" in url)
