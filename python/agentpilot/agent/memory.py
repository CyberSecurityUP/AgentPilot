"""Short-term memory: keeps a rolling window of recent action-result pairs."""

from __future__ import annotations

from collections import deque
from dataclasses import dataclass, field
from datetime import datetime


@dataclass
class MemoryEntry:
    """A single action-result pair."""

    timestamp: datetime
    tool_name: str
    tool_input: dict
    result: dict | str
    success: bool


class ShortTermMemory:
    """Rolling window of the last N action-result pairs."""

    def __init__(self, max_size: int = 20) -> None:
        self._entries: deque[MemoryEntry] = deque(maxlen=max_size)

    def add(self, tool_name: str, tool_input: dict, result: dict | str, success: bool = True) -> None:
        self._entries.append(
            MemoryEntry(
                timestamp=datetime.now(),
                tool_name=tool_name,
                tool_input=tool_input,
                result=result,
                success=success,
            )
        )

    def get_recent(self, n: int | None = None) -> list[MemoryEntry]:
        entries = list(self._entries)
        if n is not None:
            entries = entries[-n:]
        return entries

    def format_for_context(self, n: int = 5) -> str:
        """Format recent entries as a string for LLM context."""
        entries = self.get_recent(n)
        if not entries:
            return "No recent actions."

        lines = ["Recent actions:"]
        for e in entries:
            status = "OK" if e.success else "FAILED"
            lines.append(f"  - {e.tool_name}({e.tool_input}) -> {status}")
        return "\n".join(lines)

    def clear(self) -> None:
        self._entries.clear()

    def __len__(self) -> int:
        return len(self._entries)
