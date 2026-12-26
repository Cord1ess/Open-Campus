"""Application configuration, loaded from environment / .env.

Every secret is env-driven (prefix OC_). Nothing sensitive is hard-coded; the
defaults here are dev-only and MUST be overridden in the deployed instance.
See .env.example for the full list.
"""
from __future__ import annotations

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict

_DEV_SECRET_PLACEHOLDER = "CHANGE-ME-dev-only-secret-never-in-production"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_prefix="OC_", extra="ignore")

    # --- UCAM target ---
    ucam_base_url: str = "https://ucam.uiu.ac.bd"
    ucam_login_path: str = "/Security/Login.aspx"
    ucam_home_path: str = "/Security/StudentHome.aspx"
    # A real browser UA. UCAM is a normal site; we present as a standard browser.
    user_agent: str = (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
        "(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
    )
    # Read timeout (seconds) when talking to UCAM. UCAM's login can be slow.
    ucam_timeout_seconds: float = 45.0

    # --- Our auth tokens (NOT UCAM credentials) ---
    # Secret used to sign the Open Campus JWT we hand to the app. The live UCAM
    # session lives in-memory server-side, keyed by this token's subject, only
    # while the user is active. The UCAM password is NEVER stored anywhere.
    # The server is otherwise stateless — no database.
    # A dev placeholder default keeps local dev/tests frictionless, but
    # require_production_safety() (called at startup) REFUSES to run with it when
    # debug is off. Override OC_SESSION_SECRET in any real deployment.
    session_secret: str = _DEV_SECRET_PLACEHOLDER
    session_ttl_minutes: int = 60  # how long our token is valid before re-login

    # Live sessions held at once; the oldest is dropped beyond either limit.
    max_sessions_per_student: int = 4
    max_sessions: int = 500

    # --- Rate limiting (be a good citizen toward UCAM) ---
    # Minimum seconds between UCAM-bound requests for a single user session.
    per_user_min_interval_seconds: float = 0.3

    # How many trusted reverse proxies append to X-Forwarded-For in front of us; the
    # client address is that many entries from the RIGHT. 0 ignores the header and
    # uses the direct peer. Too high a number lets clients spoof their address, so
    # confirm it for the host as described in README.md.
    trusted_proxy_hops: int = Field(default=0, ge=0, le=10)
    # Replaced by trusted_proxy_hops; only read so startup can warn that it is ignored.
    trust_forwarded_for: str | None = None

    # --- Hosting ---
    # Set by Render. With it, the server keeps itself awake; see core/keep_awake.py.
    # Turn that off if other free services of the same account need the hours.
    render_external_url: str | None = Field(
        default=None, validation_alias="RENDER_EXTERNAL_URL")
    keep_awake: bool = True

    # --- App ---
    # CORS: empty by default. A native Flutter app doesn't need CORS; only set
    # origins for a browser/web build, and never combine "*" with credentials.
    cors_origins: list[str] = []
    debug: bool = False  # safe default; enable only for local dev

    def require_production_safety(self) -> None:
        """Fail-closed checks for a real deployment. Called at startup; raises if
        the config is unsafe while debug is off."""
        if self.debug:
            return  # local dev — allow placeholder secret, etc.
        problems = []
        # Covers both the default above and the sample value in .env.example.
        if self.session_secret.lower().startswith("change-me"):
            problems.append("OC_SESSION_SECRET is still a placeholder.")
        if len(self.session_secret) < 32:
            problems.append("OC_SESSION_SECRET is too short (use >= 32 chars).")
        if "*" in self.cors_origins:
            problems.append('OC_CORS_ORIGINS must not be "*" in production.')
        if problems:
            raise RuntimeError(
                "Unsafe production config (set OC_DEBUG=true for local dev): "
                + " ".join(problems)
            )


settings = Settings()
