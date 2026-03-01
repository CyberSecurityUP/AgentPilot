"""Application settings loaded from environment variables and .env file."""

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Configuration for the AgentPilot Python agent.

    Values are loaded from environment variables, with an optional .env file
    as fallback.  The Swift API URL and token are required to communicate with
    the native AgentPilot server running on the same machine.
    """

    swift_api_url: str = "http://127.0.0.1:8420"
    swift_api_token: str = ""
    anthropic_api_key: str = ""
    openai_api_key: str = ""
    ollama_base_url: str = "http://localhost:11434"
    default_provider: str = "anthropic"
    default_model: str = "claude-sonnet-4-20250514"
    max_turns: int = 20

    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8")
