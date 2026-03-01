"""OpenAI (GPT) LLM provider."""

from __future__ import annotations

import json
import uuid

import openai

from agentpilot.providers.base import LLMProvider, LLMResponse, ToolCall


class OpenAIProvider(LLMProvider):
    """Wraps the OpenAI async SDK to conform to :class:`LLMProvider`."""

    def __init__(self, api_key: str, model: str = "gpt-4o") -> None:
        self.client = openai.AsyncOpenAI(api_key=api_key)
        self.model = model

    async def chat(
        self,
        messages: list[dict],
        tools: list[dict],
        *,
        system: str | None = None,
    ) -> LLMResponse:
        """Call the OpenAI Chat Completions API and normalise the result."""
        openai_messages = self._convert_messages(messages, system)
        openai_tools = self._convert_tools(tools)

        kwargs: dict = {
            "model": self.model,
            "messages": openai_messages,
        }
        if openai_tools:
            kwargs["tools"] = openai_tools

        response = await self.client.chat.completions.create(**kwargs)

        choice = response.choices[0]
        message = choice.message

        # Parse content and tool calls.
        content = message.content or None
        tool_calls: list[ToolCall] = []

        if message.tool_calls:
            for tc in message.tool_calls:
                tool_calls.append(
                    ToolCall(
                        id=tc.id,
                        name=tc.function.name,
                        input=json.loads(tc.function.arguments),
                    )
                )

        # Map finish_reason: "stop" -> "end_turn", "tool_calls" -> "tool_use"
        finish_reason = choice.finish_reason
        if finish_reason == "stop":
            stop_reason = "end_turn"
        elif finish_reason == "tool_calls":
            stop_reason = "tool_use"
        else:
            stop_reason = finish_reason or "end_turn"

        return LLMResponse(
            content=content,
            tool_calls=tool_calls,
            stop_reason=stop_reason,
        )

    def _convert_messages(
        self,
        messages: list[dict],
        system: str | None = None,
    ) -> list[dict]:
        """Convert Anthropic-format messages to OpenAI format.

        Anthropic uses content blocks (lists of dicts with ``type`` keys) for
        tool_use and tool_result messages.  OpenAI uses separate role-based
        messages instead.
        """
        result: list[dict] = []

        # Prepend system prompt.
        if system:
            result.append({"role": "system", "content": system})

        for msg in messages:
            role = msg["role"]
            content = msg.get("content")

            # Simple string content -- pass through.
            if isinstance(content, str):
                result.append({"role": role, "content": content})
                continue

            # Content is a list of blocks (Anthropic format).
            if isinstance(content, list):
                if role == "assistant":
                    # Blocks can contain text and tool_use entries.
                    text_parts: list[str] = []
                    oai_tool_calls: list[dict] = []
                    for block in content:
                        if block.get("type") == "text":
                            text_parts.append(block["text"])
                        elif block.get("type") == "tool_use":
                            oai_tool_calls.append(
                                {
                                    "id": block["id"],
                                    "type": "function",
                                    "function": {
                                        "name": block["name"],
                                        "arguments": json.dumps(block["input"]),
                                    },
                                }
                            )
                    assistant_msg: dict = {"role": "assistant"}
                    if text_parts:
                        assistant_msg["content"] = "\n".join(text_parts)
                    else:
                        assistant_msg["content"] = None
                    if oai_tool_calls:
                        assistant_msg["tool_calls"] = oai_tool_calls
                    result.append(assistant_msg)

                elif role == "user":
                    # User blocks can be tool_result entries.
                    for block in content:
                        if block.get("type") == "tool_result":
                            result.append(
                                {
                                    "role": "tool",
                                    "tool_call_id": block["tool_use_id"],
                                    "content": block.get("content", ""),
                                }
                            )
                        else:
                            # Regular user text block.
                            result.append(
                                {
                                    "role": "user",
                                    "content": block.get("text", str(block)),
                                }
                            )
                else:
                    # Fallback: stringify the content.
                    result.append({"role": role, "content": str(content)})

            else:
                # Fallback for unexpected content types.
                result.append({"role": role, "content": str(content)})

        return result

    def _convert_tools(self, tools: list[dict]) -> list[dict]:
        """Convert Anthropic tool schemas to OpenAI function-calling format."""
        return [
            {
                "type": "function",
                "function": {
                    "name": t["name"],
                    "description": t["description"],
                    "parameters": t["input_schema"],
                },
            }
            for t in tools
        ]
