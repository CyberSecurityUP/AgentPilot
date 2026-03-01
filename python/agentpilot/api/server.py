"""Agent HTTP API server for the Swift chat UI."""

from __future__ import annotations

import asyncio
import json
import uuid
from typing import AsyncGenerator

from starlette.applications import Starlette
from starlette.requests import Request
from starlette.responses import JSONResponse, StreamingResponse
from starlette.routing import Route

from agentpilot.agent.context import build_context
from agentpilot.agent.memory import ShortTermMemory
from agentpilot.agent.policy import PolicyEngine, PolicyViolation
from agentpilot.config import Settings
from agentpilot.prompts.system import SYSTEM_PROMPT
from agentpilot.providers.base import LLMProvider, LLMResponse
from agentpilot.tools.client import SwiftAPIClient, SwiftAPIError
from agentpilot.tools.registry import TOOLS


class AgentServer:
    """Manages the agent loop state and exposes it via HTTP endpoints."""

    def __init__(self, settings: Settings) -> None:
        self.settings = settings
        self.client: SwiftAPIClient | None = None
        self.provider: LLMProvider | None = None
        self.memory = ShortTermMemory()
        self.policy = PolicyEngine()
        self._current_task: asyncio.Task | None = None

    def _create_provider(self) -> LLMProvider:
        """Create the LLM provider based on settings."""
        match self.settings.default_provider:
            case "anthropic":
                from agentpilot.providers.anthropic import AnthropicProvider

                return AnthropicProvider(
                    self.settings.anthropic_api_key,
                    self.settings.default_model,
                )
            case "openai":
                from agentpilot.providers.openai_provider import OpenAIProvider

                return OpenAIProvider(
                    self.settings.openai_api_key,
                    self.settings.default_model,
                )
            case "ollama":
                from agentpilot.providers.ollama_provider import OllamaProvider

                return OllamaProvider(
                    self.settings.ollama_base_url,
                    self.settings.default_model,
                )
            case _:
                raise ValueError(
                    f"Unknown provider: {self.settings.default_provider}"
                )

    async def startup(self) -> None:
        """Initialise the Swift API client and LLM provider."""
        self.client = SwiftAPIClient(
            self.settings.swift_api_url,
            self.settings.swift_api_token,
        )
        self.provider = self._create_provider()

    async def shutdown(self) -> None:
        """Clean up resources."""
        if self.client:
            await self.client.close()

    # ------------------------------------------------------------------
    # Agent loop (SSE-yielding variant)
    # ------------------------------------------------------------------

    async def run_agent(self, goal: str) -> AsyncGenerator[str, None]:
        """Run the agent loop, yielding SSE events at each step."""
        assert self.client is not None
        assert self.provider is not None

        messages: list[dict] = []

        # Build initial context.
        try:
            context = await build_context(self.client)
        except Exception:
            context = "Current state: unable to determine"

        user_content = f"{context}\n\nGoal: {goal}"
        messages.append({"role": "user", "content": user_content})

        turn = 0
        while turn < self.settings.max_turns:
            turn += 1

            try:
                llm_response = await self.provider.chat(
                    messages=messages,
                    tools=TOOLS,
                    system=SYSTEM_PROMPT,
                )
            except Exception as exc:
                yield _sse("error", {"text": str(exc)})
                break

            # Emit thinking / content.
            if llm_response.content:
                yield _sse("thinking", {"text": llm_response.content})

            # End of conversation.
            if llm_response.stop_reason == "end_turn":
                yield _sse(
                    "message",
                    {"text": llm_response.content or "Done."},
                )
                break

            # Tool use.
            if llm_response.tool_calls:
                # Build assistant message in Anthropic format.
                assistant_blocks = _build_assistant_blocks(llm_response)
                messages.append(
                    {"role": "assistant", "content": assistant_blocks}
                )

                tool_result_blocks: list[dict] = []
                for tc in llm_response.tool_calls:
                    yield _sse(
                        "tool_call",
                        {"name": tc.name, "input": tc.input},
                    )

                    result = await self._execute_tool(tc.name, tc.input)

                    yield _sse(
                        "tool_result",
                        {"name": tc.name, "result": result},
                    )

                    tool_result_blocks.append(
                        {
                            "type": "tool_result",
                            "tool_use_id": tc.id,
                            "content": (
                                json.dumps(result)
                                if isinstance(result, dict)
                                else str(result)
                            ),
                        }
                    )

                messages.append(
                    {"role": "user", "content": tool_result_blocks}
                )
            else:
                yield _sse(
                    "message",
                    {"text": llm_response.content or "Agent stopped."},
                )
                break

        yield _sse("done", {})

    async def _execute_tool(self, name: str, tool_input: dict) -> dict:
        """Dispatch a tool call to the Swift API client."""
        assert self.client is not None

        # Policy validation.
        try:
            self.policy.validate(name, tool_input)
        except PolicyViolation as exc:
            result = {"error": f"Policy violation: {exc}"}
            self.memory.add(name, tool_input, result, success=False)
            return result

        try:
            match name:
                case "open_app":
                    result = await self.client.open_app(tool_input["app_name"])
                case "focus_app":
                    result = await self.client.focus_app(tool_input["app_name"])
                case "get_active_window":
                    result = await self.client.get_active_window()
                case "list_ui_elements":
                    result = await self.client.list_ui_elements(
                        app_name=tool_input.get("app_name"),
                    )
                case "click":
                    result = await self.client.click(
                        element_id=tool_input.get("element_id"),
                        position=tool_input.get("position"),
                        click_type=tool_input.get("click_type", "left"),
                    )
                case "type_text":
                    result = await self.client.type_text(
                        text=tool_input["text"],
                        delay_ms=tool_input.get("delay_ms", 50),
                    )
                case "read_clipboard":
                    result = await self.client.read_clipboard()
                case "set_clipboard":
                    result = await self.client.set_clipboard(tool_input["text"])
                case "screenshot":
                    result = await self.client.screenshot(
                        mode=tool_input.get("mode", "screen"),
                        pid=tool_input.get("pid"),
                    )
                case "run_shortcut":
                    result = await self.client.run_shortcut(
                        name=tool_input["name"],
                        input=tool_input.get("input"),
                    )
                case "key_press":
                    result = await self.client.key_press(
                        key=tool_input["key"],
                        modifiers=tool_input.get("modifiers"),
                    )
                case "hotkey":
                    result = await self.client.hotkey(combo=tool_input["combo"])
                case "scroll":
                    result = await self.client.scroll(
                        delta_x=tool_input.get("delta_x", 0),
                        delta_y=tool_input.get("delta_y", 0),
                        x=tool_input.get("x"),
                        y=tool_input.get("y"),
                    )
                case "mouse_move":
                    result = await self.client.mouse_move(x=tool_input["x"], y=tool_input["y"])
                case "drag":
                    result = await self.client.drag(
                        from_x=tool_input["from_x"], from_y=tool_input["from_y"],
                        to_x=tool_input["to_x"], to_y=tool_input["to_y"],
                        duration=tool_input.get("duration", 0.5),
                    )
                case "list_windows":
                    result = await self.client.list_windows(app_name=tool_input.get("app_name"))
                case "manage_window":
                    result = await self.client.manage_window(
                        pid=tool_input["pid"], action=tool_input["action"],
                        x=tool_input.get("x"), y=tool_input.get("y"),
                        width=tool_input.get("width"), height=tool_input.get("height"),
                    )
                case "list_processes":
                    result = await self.client.list_processes()
                case "kill_process":
                    result = await self.client.kill_process(
                        pid=tool_input["pid"], force=tool_input.get("force", False),
                    )
                case "run_shell":
                    result = await self.client.run_shell(
                        command=tool_input["command"],
                        timeout=tool_input.get("timeout", 30),
                    )
                case "file_read":
                    result = await self.client.file_read(path=tool_input["path"])
                case "file_write":
                    result = await self.client.file_write(
                        path=tool_input["path"], content=tool_input["content"],
                        append=tool_input.get("append", False),
                    )
                case "file_list":
                    result = await self.client.file_list(path=tool_input["path"])
                case "file_info":
                    result = await self.client.file_info(path=tool_input["path"])
                case "system_info":
                    result = await self.client.system_info()
                case "menu_click":
                    result = await self.client.menu_click(path=tool_input["path"])
                case "list_apps":
                    result = await self.client.list_apps()
                case _:
                    result = {"error": f"Unknown tool: {name}"}
        except SwiftAPIError as exc:
            result = {"error": str(exc)}
            self.memory.add(name, tool_input, result, success=False)
            return result

        self.memory.add(name, tool_input, result, success=True)
        return result


# ------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------


def _sse(event: str, data: dict) -> str:
    """Format a Server-Sent Event string."""
    return f"event: {event}\ndata: {json.dumps(data)}\n\n"


def _build_assistant_blocks(response: LLMResponse) -> list[dict]:
    """Convert an ``LLMResponse`` into Anthropic content blocks."""
    blocks: list[dict] = []
    if response.content:
        blocks.append({"type": "text", "text": response.content})
    for tc in response.tool_calls:
        blocks.append(
            {
                "type": "tool_use",
                "id": tc.id,
                "name": tc.name,
                "input": tc.input,
            }
        )
    return blocks


# ------------------------------------------------------------------
# Application factory
# ------------------------------------------------------------------


def create_app(settings: Settings) -> Starlette:
    """Create and return a configured Starlette application."""
    agent_server = AgentServer(settings)

    async def health(request: Request) -> JSONResponse:
        return JSONResponse(
            {
                "status": "ok",
                "provider": settings.default_provider,
                "model": settings.default_model,
            }
        )

    async def chat(request: Request) -> StreamingResponse:
        body = await request.json()
        message = body.get("message", "")

        async def event_stream() -> AsyncGenerator[str, None]:
            agent_server._current_task = asyncio.current_task()
            try:
                async for event in agent_server.run_agent(message):
                    yield event
            except asyncio.CancelledError:
                yield _sse("error", {"text": "Task cancelled."})
            finally:
                agent_server._current_task = None

        return StreamingResponse(
            event_stream(),
            media_type="text/event-stream",
        )

    async def update_config(request: Request) -> JSONResponse:
        body = await request.json()
        if "provider" in body:
            settings.default_provider = body["provider"]
        if "model" in body:
            settings.default_model = body["model"]
        # Re-create the provider with updated settings.
        agent_server.provider = agent_server._create_provider()
        return JSONResponse(
            {
                "status": "ok",
                "provider": settings.default_provider,
                "model": settings.default_model,
            }
        )

    async def stop(request: Request) -> JSONResponse:
        if agent_server._current_task and not agent_server._current_task.done():
            agent_server._current_task.cancel()
            return JSONResponse({"status": "cancelled"})
        return JSONResponse({"status": "no_task_running"})

    app = Starlette(
        routes=[
            Route("/health", health, methods=["GET"]),
            Route("/chat", chat, methods=["POST"]),
            Route("/config", update_config, methods=["POST"]),
            Route("/stop", stop, methods=["POST"]),
        ],
        on_startup=[agent_server.startup],
        on_shutdown=[agent_server.shutdown],
    )
    return app
