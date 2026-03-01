"""Tests for Phase 5 tool client methods."""

from __future__ import annotations

import pytest
import respx
from httpx import Response

from agentpilot.tools.client import SwiftAPIClient

BASE_URL = "http://127.0.0.1:8420"


@pytest.mark.asyncio
async def test_key_press():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/key_press").mock(
            return_value=Response(200, json={"success": True, "data": {"pressed": True, "key": "enter"}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.key_press("enter")
        assert result["pressed"] is True
        await client.close()


@pytest.mark.asyncio
async def test_key_press_with_modifiers():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/key_press").mock(
            return_value=Response(200, json={"success": True, "data": {"pressed": True, "key": "a", "modifiers": ["command"]}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.key_press("a", modifiers=["command"])
        assert result["pressed"] is True
        await client.close()


@pytest.mark.asyncio
async def test_hotkey():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/hotkey").mock(
            return_value=Response(200, json={"success": True, "data": {"pressed": True, "combo": "command+c"}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.hotkey("command+c")
        assert result["pressed"] is True
        await client.close()


@pytest.mark.asyncio
async def test_scroll():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/scroll").mock(
            return_value=Response(200, json={"success": True, "data": {"scrolled": True}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.scroll(delta_y=5)
        assert result["scrolled"] is True
        await client.close()


@pytest.mark.asyncio
async def test_mouse_move():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/mouse_move").mock(
            return_value=Response(200, json={"success": True, "data": {"moved": True}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.mouse_move(100.0, 200.0)
        assert result["moved"] is True
        await client.close()


@pytest.mark.asyncio
async def test_drag():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/drag").mock(
            return_value=Response(200, json={"success": True, "data": {"dragged": True}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.drag(0, 0, 100, 100)
        assert result["dragged"] is True
        await client.close()


@pytest.mark.asyncio
async def test_click_with_type():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/click").mock(
            return_value=Response(200, json={"success": True, "data": {"clicked": True}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.click(position={"x": 50, "y": 50}, click_type="double")
        assert result["clicked"] is True
        await client.close()


@pytest.mark.asyncio
async def test_list_windows():
    with respx.mock:
        respx.get(url__startswith=f"{BASE_URL}/tools/list_windows").mock(
            return_value=Response(200, json={"success": True, "data": {"windows": []}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.list_windows()
        assert "windows" in result
        await client.close()


@pytest.mark.asyncio
async def test_manage_window():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/manage_window").mock(
            return_value=Response(200, json={"success": True, "data": {"managed": True}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.manage_window(pid=123, action="minimize")
        assert result["managed"] is True
        await client.close()


@pytest.mark.asyncio
async def test_list_processes():
    with respx.mock:
        respx.get(f"{BASE_URL}/tools/list_processes").mock(
            return_value=Response(200, json={"success": True, "data": {"processes": []}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.list_processes()
        assert "processes" in result
        await client.close()


@pytest.mark.asyncio
async def test_kill_process():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/kill_process").mock(
            return_value=Response(200, json={"success": True, "data": {"killed": True}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.kill_process(pid=123)
        assert result["killed"] is True
        await client.close()


@pytest.mark.asyncio
async def test_run_shell():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/run_shell").mock(
            return_value=Response(200, json={"success": True, "data": {"stdout": "hello", "stderr": "", "exit_code": 0}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.run_shell("echo hello")
        assert result["stdout"] == "hello"
        assert result["exit_code"] == 0
        await client.close()


@pytest.mark.asyncio
async def test_file_read():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/file_read").mock(
            return_value=Response(200, json={"success": True, "data": {"content": "hello world", "path": "/tmp/test.txt"}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.file_read("/tmp/test.txt")
        assert result["content"] == "hello world"
        await client.close()


@pytest.mark.asyncio
async def test_file_write():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/file_write").mock(
            return_value=Response(200, json={"success": True, "data": {"written": True}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.file_write("/tmp/test.txt", "hello")
        assert result["written"] is True
        await client.close()


@pytest.mark.asyncio
async def test_file_list():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/file_list").mock(
            return_value=Response(200, json={"success": True, "data": {"items": []}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.file_list("/tmp")
        assert "items" in result
        await client.close()


@pytest.mark.asyncio
async def test_file_info():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/file_info").mock(
            return_value=Response(200, json={"success": True, "data": {"exists": True, "is_directory": False}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.file_info("/tmp/test.txt")
        assert result["exists"] is True
        await client.close()


@pytest.mark.asyncio
async def test_system_info():
    with respx.mock:
        respx.get(f"{BASE_URL}/tools/system_info").mock(
            return_value=Response(200, json={"success": True, "data": {"os_version": "14.0", "hostname": "mac"}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.system_info()
        assert "os_version" in result
        await client.close()


@pytest.mark.asyncio
async def test_menu_click():
    with respx.mock:
        respx.post(f"{BASE_URL}/tools/menu_click").mock(
            return_value=Response(200, json={"success": True, "data": {"clicked": True}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.menu_click("File > New")
        assert result["clicked"] is True
        await client.close()


@pytest.mark.asyncio
async def test_list_apps():
    with respx.mock:
        respx.get(f"{BASE_URL}/tools/list_apps").mock(
            return_value=Response(200, json={"success": True, "data": {"apps": []}, "error": None})
        )
        client = SwiftAPIClient(BASE_URL, "test-token")
        result = await client.list_apps()
        assert "apps" in result
        await client.close()
