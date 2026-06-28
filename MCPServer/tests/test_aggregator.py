from datetime import datetime, timedelta, timezone

from tech_radar_mcp_server.aggregator import build_digest
from tech_radar_mcp_server.models import HackerNewsStory

from conftest import make_database


def test_aggregator_calculates_story_momentum(tmp_path) -> None:
    database = make_database(tmp_path / "radar.sqlite3", topics=["swift"])
    now = datetime.now(timezone.utc)
    first_time = now - timedelta(hours=2)
    story = HackerNewsStory(
        hn_id=99,
        story_type="story",
        title="Swift on the server",
        url="https://example.org/post",
        author="tester",
        published_at=first_time,
        score=20,
        comment_count=5,
    )
    database.save_collected_stories(
        [story], topics=["swift"], top_ranks={99: 3}, new_ranks={}, collected_at=first_time
    )
    database.save_collected_stories(
        [story.model_copy(update={"score": 50, "comment_count": 15})],
        topics=["swift"],
        top_ranks={99: 1},
        new_ranks={},
        collected_at=now,
    )
    run_id = database.start_collection_run("scheduled", now)
    database.finish_collection_run(
        run_id,
        status="succeeded",
        finished_at=now,
        fetched_items=1,
        new_items=0,
        matched_items=1,
        snapshots_written=1,
        error_message=None,
    )

    digest = build_digest(
        database.load_digest_rows(now - timedelta(hours=24), now),
        topics=["swift"],
        window_hours=24,
        limit=10,
        generated_at=now,
        last_successful_collection_at=now,
        collection_interval_minutes=5,
    )

    assert digest.status == "ready"
    assert digest.totals.matched_stories == 1
    assert digest.fastest_rising[0].score_delta == 30
    assert digest.fastest_rising[0].comments_delta == 10
    assert digest.fastest_rising[0].momentum == 50

    slot_time = datetime(2026, 6, 28, 12, 10, tzinfo=timezone.utc)
    original_slot_digest = build_digest(
        database.load_digest_rows(now - timedelta(hours=24), now),
        topics=["swift"],
        window_hours=24,
        limit=10,
        generated_at=slot_time,
        last_successful_collection_at=now,
        collection_interval_minutes=5,
        digest_interval_hours=1,
    )
    repeated_digest = build_digest(
        database.load_digest_rows(now - timedelta(hours=24), now),
        topics=["swift"],
        window_hours=24,
        limit=10,
        generated_at=slot_time + timedelta(minutes=30),
        last_successful_collection_at=now,
        collection_interval_minutes=5,
        digest_interval_hours=1,
    )
    assert repeated_digest.digest_id == original_slot_digest.digest_id

    changed_rows = database.load_digest_rows(now - timedelta(hours=24), now)
    changed_rows[-1] = {**changed_rows[-1], "score": changed_rows[-1]["score"] + 1}
    changed_digest = build_digest(
        changed_rows,
        topics=["swift"],
        window_hours=24,
        limit=10,
        generated_at=slot_time + timedelta(minutes=30),
        last_successful_collection_at=now,
        collection_interval_minutes=5,
        digest_interval_hours=1,
    )
    assert changed_digest.digest_id != original_slot_digest.digest_id


def test_aggregator_reports_warming_up_for_one_snapshot(tmp_path) -> None:
    database = make_database(tmp_path / "radar.sqlite3", topics=["mcp"])
    now = datetime.now(timezone.utc)
    database.save_collected_stories(
        [
            HackerNewsStory(
                hn_id=100,
                story_type="story",
                title="An MCP server",
                url=None,
                author=None,
                published_at=now,
                score=4,
                comment_count=1,
            )
        ],
        topics=["mcp"],
        top_ranks={100: 1},
        new_ranks={},
        collected_at=now,
    )
    digest = build_digest(
        database.load_digest_rows(now - timedelta(hours=1), now),
        topics=["mcp"],
        window_hours=1,
        limit=10,
        generated_at=now,
        last_successful_collection_at=now,
        collection_interval_minutes=5,
    )
    assert digest.status == "warming_up"
    assert digest.fastest_rising == []
    assert digest.most_discussed[0].score_delta is None
