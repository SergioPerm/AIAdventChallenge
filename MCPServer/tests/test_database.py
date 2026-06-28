from datetime import datetime, timedelta, timezone

from tech_radar_mcp_server.models import HackerNewsStory

from conftest import make_database


def test_database_persists_configuration_and_story_snapshots(tmp_path) -> None:
    path = tmp_path / "radar.sqlite3"
    database = make_database(path)
    configuration = database.get_configuration()
    configuration.topics = ["swift"]
    configuration.updated_at = datetime.now(timezone.utc)
    database.save_configuration(configuration)

    first_time = datetime.now(timezone.utc) - timedelta(hours=1)
    story = HackerNewsStory(
        hn_id=42,
        story_type="story",
        title="A new Swift feature",
        url="https://www.example.com/swift",
        author="tester",
        published_at=first_time,
        score=10,
        comment_count=2,
    )
    assert database.save_collected_stories(
        [story],
        topics=["swift"],
        top_ranks={42: 1},
        new_ranks={},
        collected_at=first_time,
    ) == (1, 1, 1)

    updated_story = story.model_copy(update={"score": 25, "comment_count": 8})
    assert database.save_collected_stories(
        [updated_story],
        topics=["swift"],
        top_ranks={42: 2},
        new_ranks={},
        collected_at=first_time + timedelta(hours=1),
    ) == (0, 1, 1)

    reopened = make_database(path)
    assert reopened.get_configuration().topics == ["swift"]
    rows = reopened.load_digest_rows(
        first_time - timedelta(minutes=1),
        first_time + timedelta(hours=2),
    )
    assert len(rows) == 2
    assert rows[-1]["score"] == 25
    assert rows[-1]["domain"] == "example.com"
    assert reopened.counts() == (1, 2, 0)
