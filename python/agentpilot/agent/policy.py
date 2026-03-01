"""Policy engine for validating tool calls before execution."""

from __future__ import annotations

import re


class PolicyViolation(Exception):
    """Raised when a tool call violates a policy rule."""

    pass


class PolicyEngine:
    """Validates tool calls against safety rules."""

    # Button labels that require user confirmation
    DESTRUCTIVE_LABELS = re.compile(
        r"\b(delete|remove|erase|send|submit|purchase|buy|pay|confirm|format|drop)\b",
        re.IGNORECASE,
    )

    # Text patterns that should never be typed
    BLOCKED_TEXT_PATTERNS = [
        re.compile(r"\b\d{4}[\s-]?\d{4}[\s-]?\d{4}[\s-]?\d{4}\b"),  # credit card
        re.compile(r"\b\d{3}-\d{2}-\d{4}\b"),  # SSN
    ]

    MAX_TYPE_TEXT_LENGTH = 500

    # Shell command patterns that are blocked for safety
    _blocked_shell_patterns = [
        re.compile(r"\bsudo\b"),
        re.compile(r"\brm\s+-rf\s+/\s*$"),
        re.compile(r"\bmkfs\b"),
        re.compile(r"\bdd\s+if="),
        re.compile(r">\s*/dev/"),
        re.compile(r"\bchmod\s+-R\s+777\s+/\s*$"),
    ]

    # File path prefixes that are restricted
    _blocked_path_prefixes = ["/System", "/Library", "/usr", "/bin", "/sbin", "/private/var/db"]

    def __init__(
        self,
        app_allowlist: list[str] | None = None,
        require_confirmation_callback=None,
    ) -> None:
        self.app_allowlist = app_allowlist  # None means all apps allowed
        self._confirm = require_confirmation_callback

    def validate(self, tool_name: str, tool_input: dict) -> None:
        """Validate a tool call. Raises PolicyViolation if blocked."""

        # Text length limit
        if tool_name == "type_text":
            text = tool_input.get("text", "")
            if len(text) > self.MAX_TYPE_TEXT_LENGTH:
                raise PolicyViolation(
                    f"Text too long ({len(text)} chars). Maximum is {self.MAX_TYPE_TEXT_LENGTH}."
                )
            for pattern in self.BLOCKED_TEXT_PATTERNS:
                if pattern.search(text):
                    raise PolicyViolation(
                        "Text contains a blocked pattern (possible sensitive data). Refusing to type."
                    )

        # Shell command validation
        if tool_name == "run_shell":
            command = tool_input.get("command", "")
            for pattern in self._blocked_shell_patterns:
                if pattern.search(command):
                    raise PolicyViolation(
                        f"Shell command contains blocked pattern: {pattern.pattern}"
                    )

        # File path validation
        if tool_name in ("file_read", "file_write", "file_list", "file_info"):
            path = tool_input.get("path", "")
            for prefix in self._blocked_path_prefixes:
                if path.startswith(prefix):
                    raise PolicyViolation(
                        f"File path '{path}' is in a restricted directory: {prefix}"
                    )

        # Force kill is allowed but could be logged
        if tool_name == "kill_process":
            force = tool_input.get("force", False)
            if force:
                pass  # Allow but could log warning

        # App allowlist check
        if self.app_allowlist is not None:
            app_name = tool_input.get("app_name")
            if app_name and app_name not in self.app_allowlist:
                raise PolicyViolation(
                    f"App '{app_name}' is not in the allowlist. "
                    f"Allowed: {', '.join(self.app_allowlist)}"
                )

    def check_destructive_click(self, element_id: str) -> bool:
        """Returns True if the click target looks destructive and should be confirmed."""
        return bool(self.DESTRUCTIVE_LABELS.search(element_id))
