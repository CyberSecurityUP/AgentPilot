"""Tests for action verification."""

from __future__ import annotations

import pytest
import respx
from httpx import Response

from agentpilot.agent.verification import ActionVerifier
from agentpilot.tools.client import SwiftAPIClient

BASE_URL = "http://127.0.0.1:8420"


@pytest.mark.asyncio
async def test_verify_open_app_success():
    """Verification passes when the expected app is active."""
    with respx.mock:
        respx.get(f"{BASE_URL}/tools/active_window").mock(
            return_value=Response(200, json={
                "success": True,
                "data": {"app_name": "Safari", "title": "Start", "pid": 123},
                "error": None,
            })
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        verifier = ActionVerifier(client)
        result = await verifier.verify(
            "open_app",
            {"app_name": "Safari"},
            {"opened": True, "app_name": "Safari"},
        )
        assert result is not None
        assert result.passed is True
        await client.close()


@pytest.mark.asyncio
async def test_verify_open_app_failure():
    """Verification fails when a different app is active."""
    with respx.mock:
        respx.get(f"{BASE_URL}/tools/active_window").mock(
            return_value=Response(200, json={
                "success": True,
                "data": {"app_name": "Finder", "title": "Desktop", "pid": 456},
                "error": None,
            })
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        verifier = ActionVerifier(client)
        result = await verifier.verify(
            "open_app",
            {"app_name": "Safari"},
            {"opened": True, "app_name": "Safari"},
        )
        assert result is not None
        assert result.passed is False
        assert "Safari" in result.details
        await client.close()


@pytest.mark.asyncio
async def test_verify_type_text_success():
    """Verification passes for successful type_text."""
    client = SwiftAPIClient(BASE_URL, "test-token")
    verifier = ActionVerifier(client)
    result = await verifier.verify(
        "type_text",
        {"text": "hello"},
        {"typed": True, "length": 5},
    )
    assert result is not None
    assert result.passed is True
    await client.close()


@pytest.mark.asyncio
async def test_verify_unknown_tool():
    """Unknown tools return None (no verification applicable)."""
    client = SwiftAPIClient(BASE_URL, "test-token")
    verifier = ActionVerifier(client)
    result = await verifier.verify(
        "read_clipboard",
        {},
        {"text": "hello"},
    )
    assert result is None
    await client.close()
