"""Anthropic (Claude) LLM provider."""

from __future__ import annotations

import anthropic

from agentpilot.providers.base import LLMProvider, LLMResponse, ToolCall


class AnthropicProvider(LLMProvider):
    """Wraps the Anthropic async SDK to conform to :class:`LLMProvider`."""

    def __init__(self, api_key: str, model: str = "claude-sonnet-4-20250514") -> None:
        self.client = anthropic.AsyncAnthropic(api_key=api_key)
        self.model = model

    async def chat(
        self,
        messages: list[dict],
        tools: list[dict],
        *,
        system: str | None = None,
    ) -> LLMResponse:
        """Call the Anthropic Messages API and normalise the result."""
        kwargs: dict = {
            "model": self.model,
            "max_tokens": 4096,
            "messages": messages,
            "tools": tools,
        }
        if system:
            kwargs["system"] = system

        response = await self.client.messages.create(**kwargs)

        # Parse content blocks -------------------------------------------------
        text_parts: list[str] = []
        tool_calls: list[ToolCall] = []

        for block in response.content:
            if block.type == "text":
                text_parts.append(block.text)
            elif block.type == "tool_use":
                tool_calls.append(
                    ToolCall(
                        id=block.id,
                        name=block.name,
                        input=block.input,
                    )
                )

        content = "\n".join(text_parts) if text_parts else None

        return LLMResponse(
            content=content,
            tool_calls=tool_calls,
            stop_reason=response.stop_reason or "end_turn",
        )
