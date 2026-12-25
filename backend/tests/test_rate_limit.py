"""Tests for the in-memory login rate limiter."""
from __future__ import annotations

from app.auth.rate_limit import SlidingWindowLimiter


def test_window_expiry_allows_again(monkeypatch):
    import app.auth.rate_limit as rl

    now = {"t": 1000.0}
    monkeypatch.setattr(rl.time, "monotonic", lambda: now["t"])

    limiter = SlidingWindowLimiter(max_events=1, window_seconds=10)
    assert limiter.check("ip-a") is True
    assert limiter.check("ip-a") is False
    # Advance past the window — the old hit expires.
    now["t"] += 11
    assert limiter.check("ip-a") is True
