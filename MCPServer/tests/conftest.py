from __future__ import annotations

from datetime import datetime, timezone
from pathlib import Path

from tech_radar_mcp_server.database import RadarDatabase
from tech_radar_mcp_server.models import RadarConfiguration


def make_configuration(*, topics: list[str] | None = None) -> RadarConfiguration:
    now = datetime.now(timezone.utc)
    return RadarConfiguration(
        enabled=True,
        topics=topics or ["swift", "mcp", "ai agent"],
        collection_interval_minutes=5,
        digest_interval_hours=1,
        digest_window_hours=24,
        top_story_limit=10,
        new_story_limit=10,
        created_at=now,
        updated_at=now,
    )


def make_database(path: Path, *, topics: list[str] | None = None) -> RadarDatabase:
    database = RadarDatabase(path, make_configuration(topics=topics))
    database.initialize()
    return database
