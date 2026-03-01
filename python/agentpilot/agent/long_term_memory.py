"""Long-term persistent memory backed by SQLite."""

from __future__ import annotations

import json
import sqlite3
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path


@dataclass
class TaskRecipe:
    """A successful task pattern that can be reused."""
    id: int | None
    goal_pattern: str  # normalized goal description
    steps: list[dict]  # ordered list of {tool_name, tool_input, result_summary}
    success_count: int
    last_used: datetime
    created_at: datetime


@dataclass
class UserPreference:
    """A user preference or learned setting."""
    id: int | None
    key: str
    value: str
    updated_at: datetime


class LongTermMemory:
    """SQLite-backed persistent memory for task recipes and preferences."""

    def __init__(self, db_path: str | None = None) -> None:
        if db_path is None:
            data_dir = Path.home() / ".agentpilot"
            data_dir.mkdir(parents=True, exist_ok=True)
            db_path = str(data_dir / "memory.sqlite")
        self.db_path = db_path
        self._conn = sqlite3.connect(db_path)
        self._conn.row_factory = sqlite3.Row
        self._migrate()

    def _migrate(self) -> None:
        """Create tables if they don't exist."""
        self._conn.executescript("""
            CREATE TABLE IF NOT EXISTS task_recipes (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                goal_pattern TEXT NOT NULL,
                steps TEXT NOT NULL,
                success_count INTEGER NOT NULL DEFAULT 1,
                last_used TEXT NOT NULL,
                created_at TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_recipes_goal ON task_recipes(goal_pattern);

            CREATE TABLE IF NOT EXISTS user_preferences (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                key TEXT NOT NULL UNIQUE,
                value TEXT NOT NULL,
                updated_at TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_prefs_key ON user_preferences(key);
        """)
        self._conn.commit()

    def save_recipe(self, goal: str, steps: list[dict]) -> TaskRecipe:
        """Save a successful task recipe. Updates if a similar one exists."""
        normalized = goal.strip().lower()
        now = datetime.now().isoformat()

        # Check for existing recipe
        row = self._conn.execute(
            "SELECT id, success_count FROM task_recipes WHERE goal_pattern = ?",
            (normalized,)
        ).fetchone()

        if row:
            self._conn.execute(
                "UPDATE task_recipes SET steps = ?, success_count = ?, last_used = ? WHERE id = ?",
                (json.dumps(steps), row["success_count"] + 1, now, row["id"])
            )
            self._conn.commit()
            return TaskRecipe(
                id=row["id"],
                goal_pattern=normalized,
                steps=steps,
                success_count=row["success_count"] + 1,
                last_used=datetime.fromisoformat(now),
                created_at=datetime.fromisoformat(now),
            )
        else:
            cursor = self._conn.execute(
                "INSERT INTO task_recipes (goal_pattern, steps, success_count, last_used, created_at) VALUES (?, ?, 1, ?, ?)",
                (normalized, json.dumps(steps), now, now)
            )
            self._conn.commit()
            return TaskRecipe(
                id=cursor.lastrowid,
                goal_pattern=normalized,
                steps=steps,
                success_count=1,
                last_used=datetime.fromisoformat(now),
                created_at=datetime.fromisoformat(now),
            )

    def find_recipe(self, goal: str) -> TaskRecipe | None:
        """Find a matching recipe for a goal."""
        normalized = goal.strip().lower()
        row = self._conn.execute(
            "SELECT * FROM task_recipes WHERE goal_pattern = ? ORDER BY success_count DESC LIMIT 1",
            (normalized,)
        ).fetchone()

        if not row:
            return None

        return TaskRecipe(
            id=row["id"],
            goal_pattern=row["goal_pattern"],
            steps=json.loads(row["steps"]),
            success_count=row["success_count"],
            last_used=datetime.fromisoformat(row["last_used"]),
            created_at=datetime.fromisoformat(row["created_at"]),
        )

    def search_recipes(self, query: str, limit: int = 5) -> list[TaskRecipe]:
        """Search recipes with LIKE matching."""
        rows = self._conn.execute(
            "SELECT * FROM task_recipes WHERE goal_pattern LIKE ? ORDER BY success_count DESC LIMIT ?",
            (f"%{query.strip().lower()}%", limit)
        ).fetchall()

        return [
            TaskRecipe(
                id=r["id"],
                goal_pattern=r["goal_pattern"],
                steps=json.loads(r["steps"]),
                success_count=r["success_count"],
                last_used=datetime.fromisoformat(r["last_used"]),
                created_at=datetime.fromisoformat(r["created_at"]),
            )
            for r in rows
        ]

    def set_preference(self, key: str, value: str) -> None:
        """Set or update a user preference."""
        now = datetime.now().isoformat()
        self._conn.execute(
            "INSERT INTO user_preferences (key, value, updated_at) VALUES (?, ?, ?) "
            "ON CONFLICT(key) DO UPDATE SET value = ?, updated_at = ?",
            (key, value, now, value, now)
        )
        self._conn.commit()

    def get_preference(self, key: str) -> str | None:
        """Get a user preference by key."""
        row = self._conn.execute(
            "SELECT value FROM user_preferences WHERE key = ?", (key,)
        ).fetchone()
        return row["value"] if row else None

    def get_all_preferences(self) -> dict[str, str]:
        """Get all preferences as a dict."""
        rows = self._conn.execute("SELECT key, value FROM user_preferences").fetchall()
        return {r["key"]: r["value"] for r in rows}

    def close(self) -> None:
        """Close the database connection."""
        self._conn.close()
