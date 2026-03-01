"""Core agentic loop that coordinates the LLM, tools, and user interaction."""

from __future__ import annotations

import json
from typing import Any

from rich.console import Console
from rich.panel import Panel
from rich.text import Text

from agentpilot.agent.context import build_context
from agentpilot.agent.long_term_memory import LongTermMemory
from agentpilot.agent.memory import ShortTermMemory
from agentpilot.agent.policy import PolicyEngine, PolicyViolation
from agentpilot.agent.verification import ActionVerifier
from agentpilot.config import Settings
from agentpilot.prompts.system import SYSTEM_PROMPT
from agentpilot.providers.base import LLMProvider, LLMResponse
from agentpilot.tools.client import SwiftAPIClient, SwiftAPIError
from agentpilot.tools.registry import TOOLS

console = Console()


class AgentLoop:
    """Run a goal-directed agent loop using an LLM and the Swift API tools.

    The loop follows a standard ReAct-style pattern:

    1. Send the conversation (with tool definitions) to the LLM.
    2. If the model produces ``end_turn``, print the final answer and stop.
    3. If the model requests tool use, execute each tool call, append the
       results, and go back to step 1.
    4. If the turn budget is exhausted, warn and stop.
    """

    def __init__(
        self,
        provider: LLMProvider,
        client: SwiftAPIClient,
        settings: Settings,
    ) -> None:
        self.provider = provider
        self.client = client
        self.settings = settings
        self.messages: list[dict] = []
        self.memory = ShortTermMemory()
        self.policy = PolicyEngine()
        self.verifier = ActionVerifier(client)
        self.long_memory = LongTermMemory()

    # ------------------------------------------------------------------
    # Public entry point
    # ------------------------------------------------------------------

    async def run(self, goal: str) -> None:
        """Execute the agent loop for *goal*."""
        # Gather computer context and form the initial user message.
        context = await build_context(self.client)

        user_content = f"{context}\n\nGoal: {goal}"

        # Check long-term memory for similar tasks
        recipe = self.long_memory.find_recipe(goal)
        if recipe:
            user_content += f"\n\nPrevious successful approach for similar task ({recipe.success_count} times):\n"
            for step in recipe.steps:
                user_content += f"  - {step['tool_name']}({step.get('tool_input', {})})\n"

        self.messages.append({"role": "user", "content": user_content})

        console.print(
            Panel(goal, title="[bold blue]Goal[/bold blue]", border_style="blue")
        )

        turn = 0
        while turn < self.settings.max_turns:
            turn += 1
            console.print(
                f"\n[dim]--- Turn {turn}/{self.settings.max_turns} ---[/dim]"
            )

            try:
                llm_response = await self.provider.chat(
                    messages=self.messages,
                    tools=TOOLS,
                    system=SYSTEM_PROMPT,
                )
            except Exception as exc:
                console.print(f"[bold red]LLM error:[/bold red] {exc}")
                break

            # -- Print any textual reasoning the model emitted ----------------
            if llm_response.content:
                console.print(
                    Panel(
                        llm_response.content,
                        title="[bold green]Agent[/bold green]",
                        border_style="green",
                    )
                )

            # -- End of conversation ------------------------------------------
            if llm_response.stop_reason == "end_turn":
                console.print("\n[bold blue]Agent finished.[/bold blue]")
                # Save successful task recipe
                steps = [
                    {"tool_name": e.tool_name, "tool_input": e.tool_input, "result_summary": str(e.result)[:200]}
                    for e in self.memory.get_recent()
                    if e.success
                ]
                if steps:
                    self.long_memory.save_recipe(goal, steps)
                break

            # -- Tool use -----------------------------------------------------
            if llm_response.tool_calls:
                # Build the assistant message exactly as the Anthropic API
                # expects it (content is a list of blocks).
                assistant_content_blocks = self._build_assistant_blocks(llm_response)
                self.messages.append(
                    {"role": "assistant", "content": assistant_content_blocks}
                )

                # Execute each tool and collect results.
                tool_result_blocks: list[dict] = []
                for tc in llm_response.tool_calls:
                    result = await self._execute_tool(tc.name, tc.input)
                    tool_result_blocks.append(
                        {
                            "type": "tool_result",
                            "tool_use_id": tc.id,
                            "content": json.dumps(result) if isinstance(result, dict) else str(result),
                        }
                    )

                # Append tool results as a user message with tool_result blocks.
                self.messages.append(
                    {"role": "user", "content": tool_result_blocks}
                )
            else:
                # Model stopped for another reason (e.g. max_tokens) with no
                # tool calls -- treat as end of conversation.
                console.print(
                    f"[yellow]Agent stopped (reason: {llm_response.stop_reason}).[/yellow]"
                )
                break
        else:
            console.print(
                f"[bold yellow]Warning: agent reached the maximum of "
                f"{self.settings.max_turns} turns.[/bold yellow]"
            )

    # ------------------------------------------------------------------
    # Helpers
    # ------------------------------------------------------------------

    @staticmethod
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

    async def _execute_tool(self, name: str, tool_input: dict) -> Any:
        """Dispatch a tool call to the Swift API client and return the result."""
        console.print(
            Text.assemble(
                ("  Tool: ", "bold cyan"),
                (name, "cyan"),
                ("  ", ""),
                (json.dumps(tool_input), "dim"),
            )
        )

        # Policy validation
        try:
            self.policy.validate(name, tool_input)
        except PolicyViolation as exc:
            result = {"error": f"Policy violation: {exc}"}
            console.print(f"  [red]Policy violation:[/red] {exc}")
            self.memory.add(name, tool_input, result, success=False)
            return result

        # Warn on destructive clicks
        if name == "click":
            element_id = tool_input.get("element_id", "")
            if element_id and self.policy.check_destructive_click(element_id):
                console.print(
                    f"  [bold yellow]Warning: clicking potentially destructive "
                    f"element: {element_id}[/bold yellow]"
                )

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
                        app_name=tool_input.get("app_name")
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
            console.print(f"  [red]Error:[/red] {exc}")
            self.memory.add(name, tool_input, result, success=False)
        else:
            console.print(f"  [green]Result:[/green] {json.dumps(result, indent=2)}")
            self.memory.add(name, tool_input, result, success=True)

            # After getting result and logging to memory, verify the action
            verification = await self.verifier.verify(name, tool_input, result)
            if verification and not verification.passed:
                console.print(f"  [yellow]Verification warning:[/yellow] {verification.details}")

        return result
