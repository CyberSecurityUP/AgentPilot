"""Ollama (local model) LLM provider."""

from __future__ import annotations

import json
import uuid

import httpx

from agentpilot.providers.base import LLMProvider, LLMResponse, ToolCall


class OllamaProvider(LLMProvider):
    """Wraps the Ollama REST API to conform to :class:`LLMProvider`."""

    def __init__(
        self,
        base_url: str = "http://localhost:11434",
        model: str = "llama3.1",
    ) -> None:
        self.base_url = base_url.rstrip("/")
        self.model = model
        self._client = httpx.AsyncClient(timeout=120.0)

    async def chat(
        self,
        messages: list[dict],
        tools: list[dict],
        *,
        system: str | None = None,
    ) -> LLMResponse:
        """Call the Ollama /api/chat endpoint and normalise the result."""
        payload: dict = {
            "model": self.model,
            "messages": self._convert_messages(messages, system),
            "stream": False,
        }

        converted_tools = self._convert_tools(tools)
        if converted_tools:
            payload["tools"] = converted_tools

        response = await self._client.post(
            f"{self.base_url}/api/chat",
            json=payload,
        )
        response.raise_for_status()
        data = response.json()

        message = data.get("message", {})
        content = message.get("content") or None
        tool_calls: list[ToolCall] = []

        raw_tool_calls = message.get("tool_calls") or []
        for tc in raw_tool_calls:
            func = tc.get("function", {})
            # Ollama returns arguments as a dict, not a JSON string.
            arguments = func.get("arguments", {})
            if isinstance(arguments, str):
                arguments = json.loads(arguments)
            tool_calls.append(
                ToolCall(
                    id=uuid.uuid4().hex[:24],
                    name=func.get("name", ""),
                    input=arguments,
                )
            )

        # Determine stop reason.
        if tool_calls:
            stop_reason = "tool_use"
        elif data.get("done", True):
            stop_reason = "end_turn"
        else:
            stop_reason = "end_turn"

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
        """Convert Anthropic-format messages to Ollama/OpenAI format."""
        result: list[dict] = []

        if system:
            result.append({"role": "system", "content": system})

        for msg in messages:
            role = msg["role"]
            content = msg.get("content")

            # Simple string content.
            if isinstance(content, str):
                result.append({"role": role, "content": content})
                continue

            # Content is a list of blocks (Anthropic format).
            if isinstance(content, list):
                if role == "assistant":
                    text_parts: list[str] = []
                    oai_tool_calls: list[dict] = []
                    for block in content:
                        if block.get("type") == "text":
                            text_parts.append(block["text"])
                        elif block.get("type") == "tool_use":
                            oai_tool_calls.append(
                                {
                                    "function": {
                                        "name": block["name"],
                                        "arguments": block["input"],
                                    },
                                }
                            )
                    assistant_msg: dict = {
                        "role": "assistant",
                        "content": "\n".join(text_parts) if text_parts else "",
                    }
                    if oai_tool_calls:
                        assistant_msg["tool_calls"] = oai_tool_calls
                    result.append(assistant_msg)

                elif role == "user":
                    for block in content:
                        if block.get("type") == "tool_result":
                            result.append(
                                {
                                    "role": "tool",
                                    "content": block.get("content", ""),
                                }
                            )
                        else:
                            result.append(
                                {
                                    "role": "user",
                                    "content": block.get("text", str(block)),
                                }
                            )
                else:
                    result.append({"role": role, "content": str(content)})
            else:
                result.append({"role": role, "content": str(content)})

        return result

    def _convert_tools(self, tools: list[dict]) -> list[dict]:
        """Convert Anthropic tool schemas to Ollama function-calling format."""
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
