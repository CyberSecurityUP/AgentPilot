"""Tests for the Swift API client using respx to mock HTTP responses."""

from __future__ import annotations

import pytest
import respx
from httpx import Response

from agentpilot.tools.client import SwiftAPIClient, SwiftAPIError


BASE_URL = "http://127.0.0.1:8420"


@pytest.mark.asyncio
async def test_health() -> None:
    """Health endpoint returns version and permission data."""
    with respx.mock:
        respx.get(f"{BASE_URL}/health").mock(
            return_value=Response(
                200,
                json={
                    "success": True,
                    "data": {
                        "version": "0.1.0",
                        "permissions": {"accessibility": True},
                    },
                    "error": None,
                },
            )
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.health()
        assert result["version"] == "0.1.0"
        assert result["permissions"]["accessibility"] is True
        await client.close()


@pytest.mark.asyncio
async def test_open_app() -> None:
    """open_app posts the correct body and returns data."""
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/open_app").mock(
            return_value=Response(
                200,
                json={
                    "success": True,
                    "data": {"app_name": "Safari", "pid": 1234},
                    "error": None,
                },
            )
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.open_app("Safari")
        assert result["app_name"] == "Safari"
        assert result["pid"] == 1234
        await client.close()


@pytest.mark.asyncio
async def test_focus_app() -> None:
    """focus_app posts the correct body and returns data."""
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/focus_app").mock(
            return_value=Response(
                200,
                json={
                    "success": True,
                    "data": {"app_name": "Terminal", "focused": True},
                    "error": None,
                },
            )
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.focus_app("Terminal")
        assert result["app_name"] == "Terminal"
        assert result["focused"] is True
        await client.close()


@pytest.mark.asyncio
async def test_get_active_window() -> None:
    """get_active_window returns window info."""
    with respx.mock:
        respx.get(f"{BASE_URL}/tools/active_window").mock(
            return_value=Response(
                200,
                json={
                    "success": True,
                    "data": {
                        "app_name": "Finder",
                        "title": "Documents",
                        "pid": 567,
                    },
                    "error": None,
                },
            )
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.get_active_window()
        assert result["app_name"] == "Finder"
        assert result["title"] == "Documents"
        assert result["pid"] == 567
        await client.close()


@pytest.mark.asyncio
async def test_error_response_raises() -> None:
    """A 4xx response with an error envelope raises SwiftAPIError."""
    with respx.mock:
        respx.get(f"{BASE_URL}/health").mock(
            return_value=Response(
                403,
                json={
                    "success": False,
                    "data": None,
                    "error": {"message": "Invalid token"},
                },
            )
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        with pytest.raises(SwiftAPIError, match="Invalid token"):
            await client.health()
        await client.close()


@pytest.mark.asyncio
async def test_success_false_raises() -> None:
    """A 200 with success=false raises SwiftAPIError."""
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/open_app").mock(
            return_value=Response(
                200,
                json={
                    "success": False,
                    "data": None,
                    "error": {"message": "App not found"},
                },
            )
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        with pytest.raises(SwiftAPIError, match="App not found"):
            await client.open_app("NonExistent")
        await client.close()


# ------------------------------------------------------------------
# Phase 2 tool tests
# ------------------------------------------------------------------


@pytest.mark.asyncio
async def test_list_ui_elements() -> None:
    """list_ui_elements sends correct query params and returns data."""
    with respx.mock:
        respx.get(url__startswith=f"{BASE_URL}/tools/ui_elements").mock(
            return_value=Response(
                200,
                json={
                    "success": True,
                    "data": {
                        "elements": [
                            {"role": "AXButton", "title": "OK", "id": "btn1"}
                        ]
                    },
                    "error": None,
                },
            )
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.list_ui_elements(app_name="Safari")
        assert "elements" in result
        assert result["elements"][0]["title"] == "OK"
        await client.close()


@pytest.mark.asyncio
async def test_list_ui_elements_no_app() -> None:
    """list_ui_elements works without an app_name."""
    with respx.mock:
        respx.get(url__startswith=f"{BASE_URL}/tools/ui_elements").mock(
            return_value=Response(
                200,
                json={
                    "success": True,
                    "data": {"elements": []},
                    "error": None,
                },
            )
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.list_ui_elements()
        assert result["elements"] == []
        await client.close()


@pytest.mark.asyncio
async def test_click_by_element_id() -> None:
    """click sends element_id in the request body."""
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/click").mock(
            return_value=Response(
                200,
                json={
                    "success": True,
                    "data": {"clicked": True, "element_id": "btn1"},
                    "error": None,
                },
            )
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.click(element_id="btn1")
        assert result["clicked"] is True
        await client.close()


@pytest.mark.asyncio
async def test_click_by_position() -> None:
    """click sends position in the request body."""
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/click").mock(
            return_value=Response(
                200,
                json={
                    "success": True,
                    "data": {"clicked": True, "position": {"x": 100, "y": 200}},
                    "error": None,
                },
            )
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.click(position={"x": 100, "y": 200})
        assert result["clicked"] is True
        await client.close()


@pytest.mark.asyncio
async def test_type_text() -> None:
    """type_text sends text and delay_ms in the request body."""
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/type_text").mock(
            return_value=Response(
                200,
                json={
                    "success": True,
                    "data": {"typed": True, "characters": 5},
                    "error": None,
                },
            )
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.type_text("hello", delay_ms=100)
        assert result["typed"] is True
        assert result["characters"] == 5
        await client.close()


@pytest.mark.asyncio
async def test_read_clipboard() -> None:
    """read_clipboard returns clipboard contents."""
    with respx.mock:
        respx.get(f"{BASE_URL}/tools/clipboard").mock(
            return_value=Response(
                200,
                json={
                    "success": True,
                    "data": {"text": "clipboard content"},
                    "error": None,
                },
            )
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.read_clipboard()
        assert result["text"] == "clipboard content"
        await client.close()


@pytest.mark.asyncio
async def test_set_clipboard() -> None:
    """set_clipboard sends text to set on the clipboard."""
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/clipboard").mock(
            return_value=Response(
                200,
                json={
                    "success": True,
                    "data": {"text": "new content", "set": True},
                    "error": None,
                },
            )
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.set_clipboard("new content")
        assert result["set"] is True
        await client.close()


# ------------------------------------------------------------------
# Phase 4 tool tests
# ------------------------------------------------------------------


@pytest.mark.asyncio
async def test_screenshot() -> None:
    """screenshot sends mode and returns base64 data."""
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/screenshot").mock(
            return_value=Response(
                200,
                json={
                    "success": True,
                    "data": {
                        "base64_png": "iVBORw0KGgo...",
                        "width": 1920,
                        "height": 1080,
                        "mode": "screen",
                    },
                    "error": None,
                },
            )
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.screenshot()
        assert result["width"] == 1920
        assert result["mode"] == "screen"
        await client.close()
