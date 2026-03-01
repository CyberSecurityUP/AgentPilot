"""Pydantic models that mirror the Swift API request / response shapes."""

from __future__ import annotations

from pydantic import BaseModel


# ---------------------------------------------------------------------------
# Request models
# ---------------------------------------------------------------------------

class OpenAppRequest(BaseModel):
    """Body for POST /apps/open."""

    app_name: str


class FocusAppRequest(BaseModel):
    """Body for POST /apps/focus."""

    app_name: str


# ---------------------------------------------------------------------------
# Response models
# ---------------------------------------------------------------------------

class ActiveWindowResponse(BaseModel):
    """Payload returned by GET /windows/active."""

    app_name: str
    title: str
    pid: int


class HealthResponse(BaseModel):
    """Payload returned by GET /health."""

    permissions: dict
    version: str


class ToolResponseEnvelope(BaseModel):
    """Standard envelope that wraps every Swift API response."""

    success: bool
    data: dict | None = None
    error: dict | None = None
