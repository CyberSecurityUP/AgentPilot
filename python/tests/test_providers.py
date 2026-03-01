"""Test provider message conversion (without actual API calls)."""

from __future__ import annotations

from agentpilot.providers.openai_provider import OpenAIProvider
from agentpilot.providers.ollama_provider import OllamaProvider


# ------------------------------------------------------------------
# OpenAI provider
# ------------------------------------------------------------------


def test_openai_convert_tools():
    """OpenAI tool conversion wraps Anthropic schema in function type."""
    provider = OpenAIProvider.__new__(OpenAIProvider)
    tools = [
        {
            "name": "test",
            "description": "A test",
            "input_schema": {
                "type": "object",
                "properties": {},
                "required": [],
            },
        }
    ]
    converted = provider._convert_tools(tools)
    assert converted[0]["type"] == "function"
    assert converted[0]["function"]["name"] == "test"
    assert converted[0]["function"]["parameters"]["type"] == "object"


def test_openai_convert_messages_simple():
    """Simple string messages pass through unchanged (with system prepended)."""
    provider = OpenAIProvider.__new__(OpenAIProvider)
    messages = [
        {"role": "user", "content": "Hello"},
    ]
    result = provider._convert_messages(messages, system="You are helpful.")
    assert result[0] == {"role": "system", "content": "You are helpful."}
    assert result[1] == {"role": "user", "content": "Hello"}


def test_openai_convert_messages_tool_result():
    """Anthropic tool_result blocks become OpenAI tool role messages."""
    provider = OpenAIProvider.__new__(OpenAIProvider)
    messages = [
        {
            "role": "user",
            "content": [
                {
                    "type": "tool_result",
                    "tool_use_id": "call_123",
                    "content": '{"result": "ok"}',
                }
            ],
        }
    ]
    result = provider._convert_messages(messages)
    assert result[0]["role"] == "tool"
    assert result[0]["tool_call_id"] == "call_123"
    assert result[0]["content"] == '{"result": "ok"}'


def test_openai_convert_messages_assistant_tool_use():
    """Anthropic assistant tool_use blocks become OpenAI tool_calls."""
    provider = OpenAIProvider.__new__(OpenAIProvider)
    messages = [
        {
            "role": "assistant",
            "content": [
                {"type": "text", "text": "Let me do that."},
                {
                    "type": "tool_use",
                    "id": "call_456",
                    "name": "open_app",
                    "input": {"app_name": "Safari"},
                },
            ],
        }
    ]
    result = provider._convert_messages(messages)
    assert result[0]["role"] == "assistant"
    assert result[0]["content"] == "Let me do that."
    assert len(result[0]["tool_calls"]) == 1
    tc = result[0]["tool_calls"][0]
    assert tc["id"] == "call_456"
    assert tc["function"]["name"] == "open_app"


# ------------------------------------------------------------------
# Ollama provider
# ------------------------------------------------------------------


def test_ollama_convert_tools():
    """Ollama tool conversion wraps Anthropic schema in function type."""
    provider = OllamaProvider.__new__(OllamaProvider)
    tools = [
        {
            "name": "test",
            "description": "A test",
            "input_schema": {
                "type": "object",
                "properties": {},
                "required": [],
            },
        }
    ]
    converted = provider._convert_tools(tools)
    assert converted[0]["type"] == "function"
    assert converted[0]["function"]["name"] == "test"
    assert converted[0]["function"]["parameters"]["type"] == "object"


def test_ollama_convert_messages_simple():
    """Simple string messages pass through with system prepended."""
    provider = OllamaProvider.__new__(OllamaProvider)
    messages = [
        {"role": "user", "content": "Hello"},
    ]
    result = provider._convert_messages(messages, system="Be helpful.")
    assert result[0] == {"role": "system", "content": "Be helpful."}
    assert result[1] == {"role": "user", "content": "Hello"}


def test_ollama_convert_messages_no_system():
    """Without a system prompt, no system message is prepended."""
    provider = OllamaProvider.__new__(OllamaProvider)
    messages = [
        {"role": "user", "content": "Hi"},
    ]
    result = provider._convert_messages(messages)
    assert len(result) == 1
    assert result[0] == {"role": "user", "content": "Hi"}
