"""Tests for long-term memory persistence."""

from __future__ import annotations

import tempfile
import os

from agentpilot.agent.long_term_memory import LongTermMemory


def test_save_and_find_recipe():
    """Saving a recipe and finding it by the same goal."""
    with tempfile.NamedTemporaryFile(suffix=".sqlite", delete=False) as f:
        db_path = f.name
    try:
        mem = LongTermMemory(db_path=db_path)
        steps = [{"tool_name": "open_app", "tool_input": {"app_name": "Safari"}}]
        mem.save_recipe("Open Safari", steps)

        recipe = mem.find_recipe("Open Safari")
        assert recipe is not None
        assert recipe.goal_pattern == "open safari"
        assert recipe.success_count == 1
        assert len(recipe.steps) == 1
        mem.close()
    finally:
        os.unlink(db_path)


def test_recipe_success_count_increments():
    """Saving the same recipe again increments the success count."""
    with tempfile.NamedTemporaryFile(suffix=".sqlite", delete=False) as f:
        db_path = f.name
    try:
        mem = LongTermMemory(db_path=db_path)
        steps = [{"tool_name": "open_app", "tool_input": {"app_name": "Safari"}}]
        mem.save_recipe("Open Safari", steps)
        mem.save_recipe("Open Safari", steps)

        recipe = mem.find_recipe("Open Safari")
        assert recipe is not None
        assert recipe.success_count == 2
        mem.close()
    finally:
        os.unlink(db_path)


def test_search_recipes():
    """Search finds recipes by partial match."""
    with tempfile.NamedTemporaryFile(suffix=".sqlite", delete=False) as f:
        db_path = f.name
    try:
        mem = LongTermMemory(db_path=db_path)
        mem.save_recipe("Open Safari and go to google", [{"tool_name": "open_app"}])
        mem.save_recipe("Open Chrome", [{"tool_name": "open_app"}])

        results = mem.search_recipes("open")
        assert len(results) == 2

        results = mem.search_recipes("safari")
        assert len(results) == 1
        mem.close()
    finally:
        os.unlink(db_path)


def test_preferences():
    """Preferences can be set and retrieved."""
    with tempfile.NamedTemporaryFile(suffix=".sqlite", delete=False) as f:
        db_path = f.name
    try:
        mem = LongTermMemory(db_path=db_path)
        mem.set_preference("default_browser", "Safari")

        assert mem.get_preference("default_browser") == "Safari"
        assert mem.get_preference("nonexistent") is None

        # Update
        mem.set_preference("default_browser", "Chrome")
        assert mem.get_preference("default_browser") == "Chrome"

        # All preferences
        prefs = mem.get_all_preferences()
        assert prefs == {"default_browser": "Chrome"}
        mem.close()
    finally:
        os.unlink(db_path)


def test_recipe_not_found():
    """Finding a nonexistent recipe returns None."""
    with tempfile.NamedTemporaryFile(suffix=".sqlite", delete=False) as f:
        db_path = f.name
    try:
        mem = LongTermMemory(db_path=db_path)
        assert mem.find_recipe("nonexistent task") is None
        mem.close()
    finally:
        os.unlink(db_path)
