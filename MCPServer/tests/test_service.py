from datetime import datetime, timezone

import pytest

from tech_radar_mcp_server.models import HackerNewsStory
from tech_radar_mcp_server.service import TechRadarService

from conftest import make_database


class FakeHackerNewsClient:
    def __init__(self) -> None:
        self.closed = False

    async def get_story_ids(self, list_name: str, limit: int) -> list[int]:
        return [1, 2] if list_name == "topstories" else [2, 3]

    async def get_stories(self, story_ids: list[int]):
        stories = [
            HackerNewsStory(
                hn_id=story_id,
                story_type="story",
                title="Swift and MCP" if story_id == 1 else f"Unrelated story {story_id}",
                url=f"https://example.com/{story_id}",
                author="tester",
                published_at=datetime.now(timezone.utc),
                score=story_id * 10,
                comment_count=story_id,
            )
            for story_id in story_ids
        ]
        return stories, []

    async def close(self) -> None:
        self.closed = True


@pytest.mark.asyncio
async def test_service_collects_persists_and_reports_status(tmp_path) -> None:
    database = make_database(tmp_path / "radar.sqlite3")
    client = FakeHackerNewsClient()
    service = TechRadarService(database, client)  # type: ignore[arg-type]
    await service.initialize(start_scheduler=False)
    try:
        result = await service.collect("manual")
        status = await service.get_status()
        digest = await service.get_digest(prefer_cached=False)

        assert result.status == "succeeded"
        assert result.fetched_items == 3
        assert result.matched_items == 1
        assert status.story_count == 3
        assert status.snapshot_count == 1
        assert digest.status == "warming_up"
        assert digest.most_discussed[0].hn_id == 1

        cached_digest = await service.get_digest(prefer_cached=True)
        repeated_digest = await service.get_digest(prefer_cached=True)
        assert cached_digest.digest_id == repeated_digest.digest_id
        assert database.counts()[2] == 1
    finally:
        await service.shutdown()
    assert client.closed


@pytest.mark.asyncio
async def test_service_scheduler_reschedules_and_can_be_disabled(tmp_path) -> None:
    database = make_database(tmp_path / "radar.sqlite3")
    client = FakeHackerNewsClient()
    service = TechRadarService(database, client)  # type: ignore[arg-type]
    await service.initialize(start_scheduler=True, run_startup_collection=False)
    try:
        initial = await service.get_status()
        assert initial.next_collection_at is not None
        configured = await service.configure(
            topics=["swiftui", "mcp"],
            collection_interval_minutes=10,
            enabled=False,
        )
        assert configured.enabled is False
        assert configured.next_collection_at is None
        assert (await service.get_status()).topics == ["swiftui", "mcp"]
    finally:
        await service.shutdown()
