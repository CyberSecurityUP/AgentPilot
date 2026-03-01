"""Builds a context string describing the current computer state for the LLM."""

from __future__ import annotations

from agentpilot.tools.client import SwiftAPIClient


async def build_context(client: SwiftAPIClient) -> str:
    """Build a context string with current computer state.

    Fetches the active window info and a summary of top-level UI elements.
    """
    parts: list[str] = []

    # Active window
    try:
        window = await client.get_active_window()
        parts.append(
            f"Active window: '{window.get('title', 'Unknown')}' "
            f"in {window.get('app_name', 'Unknown')} "
            f"(PID: {window.get('pid', '?')})"
        )
    except Exception:
        parts.append("Active window: unable to determine")

    # Top-level UI elements (shallow, for initial context)
    try:
        ui = await client.list_ui_elements(max_depth=1, max_elements=30)
        elements = ui.get("elements", [])
        if elements:
            summary = _summarize_elements(elements)
            parts.append(f"Visible UI elements:\n{summary}")
    except Exception:
        pass  # UI elements are optional context

    return "Current state:\n" + "\n".join(parts)


def _summarize_elements(elements: list[dict], indent: int = 0) -> str:
    """Create a compact text representation of UI elements for LLM context."""
    lines: list[str] = []
    prefix = "  " * indent
    for el in elements:
        role = el.get("role", "?")
        title = el.get("title", "")
        value = el.get("value", "")
        el_id = el.get("id", "")

        desc = f"{prefix}- [{role}]"
        if title:
            desc += f' "{title}"'
        if value:
            desc += f" value={value!r}"
        if el_id:
            desc += f"  (id: {el_id})"
        lines.append(desc)

        children = el.get("children", [])
        if children:
            lines.append(_summarize_elements(children, indent + 1))

    return "\n".join(lines)
