"""CLI entry point: ``python -m agentpilot 'your goal here'``."""

from __future__ import annotations

import asyncio
import sys

from rich.console import Console

from agentpilot.config import Settings
from agentpilot.tools.client import SwiftAPIClient
from agentpilot.agent.loop import AgentLoop


def main() -> None:
    """Parse arguments, wire up components, and run the agent loop."""
    console = Console()

    # --serve mode: start the HTTP API server.
    if "--serve" in sys.argv:
        import uvicorn

        from agentpilot.api.server import create_app

        settings = Settings()
        app = create_app(settings)
        uvicorn.run(app, host="127.0.0.1", port=8421)
        return

    if len(sys.argv) < 2:
        console.print(
            "[red]Usage: python -m agentpilot 'your goal here'[/red]\n"
            "[dim]       python -m agentpilot --serve   (start API server)[/dim]"
        )
        sys.exit(1)

    goal = " ".join(sys.argv[1:])

    # Load configuration from env / .env file.
    settings = Settings()

    # Validate required values.
    if not settings.swift_api_token:
        console.print(
            "[red]Error: SWIFT_API_TOKEN not set. "
            "Copy it from the AgentPilot app Settings.[/red]"
        )
        sys.exit(1)

    # Create the right provider based on settings.
    match settings.default_provider:
        case "anthropic":
            if not settings.anthropic_api_key:
                console.print(
                    "[red]Error: ANTHROPIC_API_KEY not set. "
                    "Export it or add it to your .env file.[/red]"
                )
                sys.exit(1)
            from agentpilot.providers.anthropic import AnthropicProvider

            provider = AnthropicProvider(
                settings.anthropic_api_key, settings.default_model
            )
        case "openai":
            if not settings.openai_api_key:
                console.print(
                    "[red]Error: OPENAI_API_KEY not set. "
                    "Export it or add it to your .env file.[/red]"
                )
                sys.exit(1)
            from agentpilot.providers.openai_provider import OpenAIProvider

            provider = OpenAIProvider(
                settings.openai_api_key, settings.default_model
            )
        case "ollama":
            from agentpilot.providers.ollama_provider import OllamaProvider

            provider = OllamaProvider(
                settings.ollama_base_url, settings.default_model
            )
        case _:
            console.print(
                f"[red]Unknown provider: {settings.default_provider}[/red]"
            )
            sys.exit(1)

    # Construct components.
    client = SwiftAPIClient(settings.swift_api_url, settings.swift_api_token)
    agent = AgentLoop(provider, client, settings)

    # Run the agent loop.
    try:
        asyncio.run(agent.run(goal))
    except KeyboardInterrupt:
        console.print("\n[yellow]Agent stopped by user.[/yellow]")
    finally:
        asyncio.run(client.close())


if __name__ == "__main__":
    main()
