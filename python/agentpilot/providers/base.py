"""Abstract base class for LLM providers."""

from __future__ import annotations

from abc import ABC, abstractmethod
from dataclasses import dataclass, field


@dataclass
class ToolCall:
    """A single tool-use request emitted by the LLM."""

    id: str
    name: str
    input: dict


@dataclass
class LLMResponse:
    """Normalised response returned by every provider.

    Attributes:
        content: Optional text the model produced.
        tool_calls: Zero or more tool invocations requested by the model.
        stop_reason: Why the model stopped (e.g. ``"end_turn"``, ``"tool_use"``).
    """

    content: str | None
    tool_calls: list[ToolCall] = field(default_factory=list)
    stop_reason: str = "end_turn"


class LLMProvider(ABC):
    """Interface that every LLM backend must implement."""

    @abstractmethod
    async def chat(
        self,
        messages: list[dict],
        tools: list[dict],
        *,
        system: str | None = None,
    ) -> LLMResponse:
        """Send a conversation to the model and return its response.

        Parameters:
            messages: Conversation history in Anthropic message format.
            tools: Tool definitions (Anthropic schema).
            system: Optional system prompt.

        Returns:
            A normalised ``LLMResponse``.
        """
        ...
