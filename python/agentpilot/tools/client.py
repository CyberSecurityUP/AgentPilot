"""Async HTTP client for the AgentPilot Swift API."""

from __future__ import annotations

import httpx

from agentpilot.tools.schemas import ToolResponseEnvelope


class SwiftAPIError(Exception):
    """Raised when the Swift API returns an error envelope or a non-2xx status."""

    def __init__(self, message: str, status_code: int | None = None, detail: dict | None = None) -> None:
        super().__init__(message)
        self.status_code = status_code
        self.detail = detail or {}


class SwiftAPIClient:
    """Thin async wrapper around the AgentPilot Swift HTTP server.

    Every public method returns the *data* portion of the standard response
    envelope, or raises ``SwiftAPIError`` on failure.
    """

    def __init__(self, base_url: str, token: str) -> None:
        self._client = httpx.AsyncClient(
            base_url=base_url,
            headers={"Authorization": f"Bearer {token}"},
            timeout=30.0,
        )

    # ------------------------------------------------------------------
    # Public API
    # ------------------------------------------------------------------

    async def health(self) -> dict:
        """GET /health -- returns version and permission info."""
        return await self._request("GET", "/health")

    async def open_app(self, app_name: str) -> dict:
        """POST /tools/open_app -- launch a macOS application."""
        return await self._request("POST", "/tools/open_app", json={"app_name": app_name})

    async def focus_app(self, app_name: str) -> dict:
        """POST /tools/focus_app -- bring an application to the foreground."""
        return await self._request("POST", "/tools/focus_app", json={"app_name": app_name})

    async def get_active_window(self) -> dict:
        """GET /tools/active_window -- return info about the frontmost window."""
        return await self._request("GET", "/tools/active_window")

    async def list_ui_elements(self, app_name: str | None = None, max_depth: int = 3, max_elements: int = 200) -> dict:
        """GET /tools/ui_elements"""
        params = {}
        if app_name:
            params["app_name"] = app_name
        params["max_depth"] = str(max_depth)
        params["max_elements"] = str(max_elements)
        # Build query string manually for GET request
        query = "&".join(f"{k}={v}" for k, v in params.items())
        path = f"/tools/ui_elements?{query}" if query else "/tools/ui_elements"
        return await self._request("GET", path)

    async def click(self, element_id: str | None = None, position: dict | None = None, click_type: str = "left") -> dict:
        """POST /tools/click"""
        body = {}
        if element_id:
            body["element_id"] = element_id
        elif position:
            body["position"] = position
        if click_type != "left":
            body["click_type"] = click_type
        return await self._request("POST", "/tools/click", json=body)

    async def type_text(self, text: str, delay_ms: int = 50) -> dict:
        """POST /tools/type_text"""
        return await self._request("POST", "/tools/type_text", json={"text": text, "delay_ms": delay_ms})

    async def read_clipboard(self) -> dict:
        """GET /tools/clipboard"""
        return await self._request("GET", "/tools/clipboard")

    async def set_clipboard(self, text: str) -> dict:
        """POST /tools/clipboard"""
        return await self._request("POST", "/tools/clipboard", json={"text": text})

    async def run_shortcut(self, name: str, input: str | None = None) -> dict:
        """POST /tools/run_shortcut"""
        body: dict = {"name": name}
        if input is not None:
            body["input"] = input
        return await self._request("POST", "/tools/run_shortcut", json=body)

    async def screenshot(self, mode: str = "screen", pid: int | None = None) -> dict:
        """POST /tools/screenshot"""
        body: dict = {"mode": mode}
        if pid is not None:
            body["pid"] = pid
        return await self._request("POST", "/tools/screenshot", json=body)

    async def key_press(self, key: str, modifiers: list[str] | None = None) -> dict:
        """POST /tools/key_press"""
        body: dict = {"key": key}
        if modifiers:
            body["modifiers"] = modifiers
        return await self._request("POST", "/tools/key_press", json=body)

    async def hotkey(self, combo: str) -> dict:
        """POST /tools/hotkey"""
        return await self._request("POST", "/tools/hotkey", json={"combo": combo})

    async def scroll(self, delta_x: int = 0, delta_y: int = 0, x: float | None = None, y: float | None = None) -> dict:
        """POST /tools/scroll"""
        body: dict = {"delta_x": delta_x, "delta_y": delta_y}
        if x is not None:
            body["x"] = x
        if y is not None:
            body["y"] = y
        return await self._request("POST", "/tools/scroll", json=body)

    async def mouse_move(self, x: float, y: float) -> dict:
        """POST /tools/mouse_move"""
        return await self._request("POST", "/tools/mouse_move", json={"x": x, "y": y})

    async def drag(self, from_x: float, from_y: float, to_x: float, to_y: float, duration: float = 0.5) -> dict:
        """POST /tools/drag"""
        return await self._request("POST", "/tools/drag", json={
            "from_x": from_x, "from_y": from_y, "to_x": to_x, "to_y": to_y, "duration": duration
        })

    async def list_windows(self, app_name: str | None = None) -> dict:
        """GET /tools/list_windows"""
        params = {}
        if app_name:
            params["app_name"] = app_name
        query = "&".join(f"{k}={v}" for k, v in params.items())
        path = f"/tools/list_windows?{query}" if query else "/tools/list_windows"
        return await self._request("GET", path)

    async def manage_window(self, pid: int, action: str, x: float | None = None, y: float | None = None, width: float | None = None, height: float | None = None) -> dict:
        """POST /tools/manage_window"""
        body: dict = {"pid": pid, "action": action}
        if x is not None:
            body["x"] = x
        if y is not None:
            body["y"] = y
        if width is not None:
            body["width"] = width
        if height is not None:
            body["height"] = height
        return await self._request("POST", "/tools/manage_window", json=body)

    async def list_processes(self) -> dict:
        """GET /tools/list_processes"""
        return await self._request("GET", "/tools/list_processes")

    async def kill_process(self, pid: int, force: bool = False) -> dict:
        """POST /tools/kill_process"""
        return await self._request("POST", "/tools/kill_process", json={"pid": pid, "force": force})

    async def run_shell(self, command: str, timeout: float = 30) -> dict:
        """POST /tools/run_shell"""
        return await self._request("POST", "/tools/run_shell", json={"command": command, "timeout": timeout})

    async def file_read(self, path: str) -> dict:
        """POST /tools/file_read"""
        return await self._request("POST", "/tools/file_read", json={"path": path})

    async def file_write(self, path: str, content: str, append: bool = False) -> dict:
        """POST /tools/file_write"""
        return await self._request("POST", "/tools/file_write", json={"path": path, "content": content, "append": append})

    async def file_list(self, path: str) -> dict:
        """POST /tools/file_list"""
        return await self._request("POST", "/tools/file_list", json={"path": path})

    async def file_info(self, path: str) -> dict:
        """POST /tools/file_info"""
        return await self._request("POST", "/tools/file_info", json={"path": path})

    async def system_info(self) -> dict:
        """GET /tools/system_info"""
        return await self._request("GET", "/tools/system_info")

    async def menu_click(self, path: str) -> dict:
        """POST /tools/menu_click"""
        return await self._request("POST", "/tools/menu_click", json={"path": path})

    async def list_apps(self) -> dict:
        """GET /tools/list_apps"""
        return await self._request("GET", "/tools/list_apps")

    async def close(self) -> None:
        """Shut down the underlying httpx client."""
        await self._client.aclose()

    # ------------------------------------------------------------------
    # Internal helper
    # ------------------------------------------------------------------

    async def _request(
        self,
        method: str,
        path: str,
        *,
        json: dict | None = None,
    ) -> dict:
        """Send a request and unpack the standard response envelope.

        Returns the ``data`` dict on success or raises ``SwiftAPIError``
        when the envelope indicates failure or the HTTP status is not 2xx.
        """
        try:
            response = await self._client.request(method, path, json=json)
        except httpx.HTTPError as exc:
            raise SwiftAPIError(f"HTTP transport error: {exc}") from exc

        if response.status_code >= 400:
            # Try to parse an error envelope; fall back to raw text.
            try:
                body = response.json()
                envelope = ToolResponseEnvelope(**body)
                error_msg = (envelope.error or {}).get("message", response.text)
            except Exception:
                error_msg = response.text
            raise SwiftAPIError(
                f"Swift API error ({response.status_code}): {error_msg}",
                status_code=response.status_code,
            )

        body = response.json()
        envelope = ToolResponseEnvelope(**body)

        if not envelope.success:
            error_msg = (envelope.error or {}).get("message", "Unknown error")
            raise SwiftAPIError(
                f"Swift API returned success=false: {error_msg}",
                status_code=response.status_code,
                detail=envelope.error,
            )

        return envelope.data or {}
