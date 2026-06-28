from __future__ import annotations

import os
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Annotated

from dotenv import load_dotenv
from mcp.server.fastmcp import FastMCP
from pydantic import Field

from .database import RadarDatabase
from .hacker_news_client import HackerNewsClient
from .models import (
    CollectionRunResult,
    DEFAULT_TOPICS,
    RadarConfiguration,
    RadarConfigurationResult,
    RadarStatus,
    TechDigest,
)
from .service import TechRadarService

load_dotenv()

_service: TechRadarService | None = None


def _environment_bool(name: str, default: bool) -> bool:
    value = os.getenv(name)
    if value is None:
        return default
    return value.strip().lower() in {"1", "true", "yes", "on"}


def _default_configuration() -> RadarConfiguration:
    now = datetime.now(timezone.utc)
    return RadarConfiguration(
        enabled=_environment_bool("TECH_RADAR_ENABLED", True),
        topics=list(DEFAULT_TOPICS),
        collection_interval_minutes=int(
            os.getenv("TECH_RADAR_COLLECTION_INTERVAL_MINUTES", "15")
        ),
        digest_interval_hours=int(os.getenv("TECH_RADAR_DIGEST_INTERVAL_HOURS", "6")),
        digest_window_hours=int(os.getenv("TECH_RADAR_DIGEST_WINDOW_HOURS", "24")),
        top_story_limit=60,
        new_story_limit=100,
        created_at=now,
        updated_at=now,
    )


@asynccontextmanager
async def application_lifespan(_: object) -> AsyncIterator[None]:
    global _service
    database_path = Path(
        os.getenv("TECH_RADAR_DB_PATH", "./data/tech_radar.sqlite3")
    )
    database = RadarDatabase(database_path, _default_configuration())
    client = HackerNewsClient(
        timeout=float(os.getenv("TECH_RADAR_HTTP_TIMEOUT_SECONDS", "15"))
    )
    service = TechRadarService(database, client)
    _service = service
    try:
        await service.initialize(start_scheduler=True, run_startup_collection=True)
        async with mcp.session_manager.run():
            yield
    finally:
        await service.shutdown()
        _service = None


mcp = FastMCP(
    "AIAdvent Tech Radar MCP",
    instructions=(
        "Track Hacker News topics on a persistent schedule and return aggregated technology "
        "digests from locally collected history. Configure the radar only when the user asks "
        "to change topics or timing. Read a digest without forcing a new external collection."
    ),
    host=os.getenv("MCP_HOST", "127.0.0.1"),
    port=int(os.getenv("MCP_PORT", "8000")),
    stateless_http=True,
    json_response=True,
)


def _require_service() -> TechRadarService:
    if _service is None:
        raise RuntimeError("Tech Radar is not initialized. Start the MCP server and try again.")
    return _service


@mcp.tool(
    name="configure_tech_radar",
    description=(
        "Configure persistent Hacker News monitoring topics and its periodic collection/digest "
        "schedule. Use only when the user explicitly asks to start, stop, or change the radar."
    ),
)
async def configure_tech_radar(
    topics: Annotated[
        list[str],
        Field(
            min_length=1,
            max_length=20,
            description=(
                "Technology topics to match in Hacker News titles, for example "
                "['swift', 'swiftui', 'mcp', 'ai agent']"
            ),
        ),
    ],
    collection_interval_minutes: Annotated[
        int | None,
        Field(
            default=None,
            ge=5,
            le=1440,
            description="How often to collect Hacker News data, from 5 to 1440 minutes",
        ),
    ] = None,
    digest_interval_hours: Annotated[
        int | None,
        Field(
            default=None,
            ge=1,
            le=168,
            description="How often to persist an aggregated digest, from 1 to 168 hours",
        ),
    ] = None,
    digest_window_hours: Annotated[
        int | None,
        Field(
            default=None,
            ge=1,
            le=168,
            description="Default historical window covered by each digest",
        ),
    ] = None,
    enabled: Annotated[
        bool | None,
        Field(default=None, description="Enable or pause scheduled collection"),
    ] = None,
) -> RadarConfigurationResult:
    return await _require_service().configure(
        topics=topics,
        collection_interval_minutes=collection_interval_minutes,
        digest_interval_hours=digest_interval_hours,
        digest_window_hours=digest_window_hours,
        enabled=enabled,
    )


@mcp.tool(
    name="get_tech_digest",
    description=(
        "Return an aggregated Hacker News technology digest from data already collected on the "
        "background schedule. Includes topic counts, rising stories, discussion activity, "
        "domains, links, data freshness, and warnings."
    ),
)
async def get_tech_digest(
    window_hours: Annotated[
        int | None,
        Field(default=None, ge=1, le=168, description="Historical window in hours; defaults to the configured window"),
    ] = None,
    topics: Annotated[
        list[str] | None,
        Field(default=None, min_length=1, max_length=20, description="Optional subset of configured topics"),
    ] = None,
    limit: Annotated[
        int,
        Field(default=10, ge=1, le=30, description="Maximum stories in each ranked section"),
    ] = 10,
    prefer_cached: Annotated[
        bool,
        Field(default=True, description="Use a recent scheduled digest when its parameters match"),
    ] = True,
) -> TechDigest:
    return await _require_service().get_digest(
        window_hours=window_hours,
        topics=topics,
        limit=limit,
        prefer_cached=prefer_cached,
    )


@mcp.tool(
    name="get_tech_radar_status",
    description=(
        "Return Tech Radar schedule health, next run times, persistent record counts, and the "
        "last collection result. Use for monitoring or troubleshooting the 24/7 agent."
    ),
)
async def get_tech_radar_status() -> RadarStatus:
    return await _require_service().get_status()


if _environment_bool("ENABLE_MANUAL_COLLECTION_TOOL", True):

    @mcp.tool(
        name="run_tech_collection_now",
        description=(
            "Run one Hacker News collection immediately and wait for its result. Use only when "
            "the user explicitly requests a refresh or during setup/testing; normal digests rely "
            "on the background schedule."
        ),
    )
    async def run_tech_collection_now() -> CollectionRunResult:
        return await _require_service().collect("manual")


application = mcp.streamable_http_app()
application.router.lifespan_context = application_lifespan


def main() -> None:
    import logging
    import uvicorn

    logging.getLogger("httpx").setLevel(logging.WARNING)
    uvicorn.run(
        application,
        host=mcp.settings.host,
        port=mcp.settings.port,
        log_level=mcp.settings.log_level.lower(),
    )


if __name__ == "__main__":
    main()
