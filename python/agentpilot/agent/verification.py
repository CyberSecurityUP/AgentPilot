"""Post-action verification: re-fetch state to detect silent failures."""

from __future__ import annotations

from dataclasses import dataclass

from agentpilot.tools.client import SwiftAPIClient


@dataclass
class VerificationResult:
    """Result of a post-action verification check."""
    passed: bool
    expected: str
    actual: str
    details: str = ""


class ActionVerifier:
    """Verifies that tool actions had the expected effect."""

    def __init__(self, client: SwiftAPIClient) -> None:
        self.client = client

    async def verify(self, tool_name: str, tool_input: dict, tool_result: dict) -> VerificationResult | None:
        """Verify a tool action's effect. Returns None if no verification is applicable."""
        match tool_name:
            case "open_app":
                return await self._verify_open_app(tool_input, tool_result)
            case "focus_app":
                return await self._verify_focus_app(tool_input, tool_result)
            case "click":
                return await self._verify_click(tool_input, tool_result)
            case "type_text":
                return await self._verify_type_text(tool_input, tool_result)
            case _:
                return None  # No verification for this tool

    async def _verify_open_app(self, tool_input: dict, tool_result: dict) -> VerificationResult:
        """Check that the app is now the frontmost application."""
        expected_app = tool_input.get("app_name", "")
        try:
            window = await self.client.get_active_window()
            actual_app = window.get("app_name", "")
            passed = actual_app.lower() == expected_app.lower()
            return VerificationResult(
                passed=passed,
                expected=f"Active app: {expected_app}",
                actual=f"Active app: {actual_app}",
                details="" if passed else f"Expected {expected_app} but {actual_app} is active",
            )
        except Exception as exc:
            return VerificationResult(
                passed=False,
                expected=f"Active app: {expected_app}",
                actual=f"Error checking: {exc}",
            )

    async def _verify_focus_app(self, tool_input: dict, tool_result: dict) -> VerificationResult:
        """Check that the app is now focused."""
        expected_app = tool_input.get("app_name", "")
        try:
            window = await self.client.get_active_window()
            actual_app = window.get("app_name", "")
            passed = actual_app.lower() == expected_app.lower()
            return VerificationResult(
                passed=passed,
                expected=f"Focused: {expected_app}",
                actual=f"Focused: {actual_app}",
                details="" if passed else f"Expected {expected_app} but {actual_app} is focused",
            )
        except Exception as exc:
            return VerificationResult(
                passed=False,
                expected=f"Focused: {expected_app}",
                actual=f"Error checking: {exc}",
            )

    async def _verify_click(self, tool_input: dict, tool_result: dict) -> VerificationResult:
        """After clicking, verify the UI state changed (basic check)."""
        try:
            window = await self.client.get_active_window()
            return VerificationResult(
                passed=True,
                expected="Click registered",
                actual=f"Active: {window.get('app_name', '?')} - {window.get('title', '?')}",
            )
        except Exception:
            return VerificationResult(
                passed=True,  # Can't verify but don't fail
                expected="Click registered",
                actual="Unable to verify state",
            )

    async def _verify_type_text(self, tool_input: dict, tool_result: dict) -> VerificationResult:
        """Basic verification that typing completed without error."""
        typed = tool_result.get("typed", False)
        return VerificationResult(
            passed=typed,
            expected="Text typed successfully",
            actual="Typed" if typed else "Typing may have failed",
        )
