"""Simple logging configuration using Rich for pretty console output."""

from __future__ import annotations

import logging

from rich.logging import RichHandler


def setup_logging(level: int = logging.INFO) -> None:
    """Configure the root logger with a Rich handler.

    Call this once at application startup to get coloured, well-formatted
    log output in the terminal.

    Parameters:
        level: The minimum severity level to display (default ``INFO``).
    """
    logging.basicConfig(
        level=level,
        format="%(message)s",
        datefmt="[%X]",
        handlers=[
            RichHandler(
                rich_tracebacks=True,
                tracebacks_show_locals=False,
                show_path=False,
            )
        ],
    )


def get_logger(name: str) -> logging.Logger:
    """Return a named logger.

    This is a thin convenience wrapper so modules can do::

        from agentpilot.utils.logging import get_logger
        log = get_logger(__name__)
    """
    return logging.getLogger(name)
