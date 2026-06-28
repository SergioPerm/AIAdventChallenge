from __future__ import annotations

import json
import sqlite3
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

from .matcher import match_topics
from .models import (
    CollectionRunResult,
    HackerNewsStory,
    RadarConfiguration,
    TechDigest,
)


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


def to_iso(value: datetime) -> str:
    return value.astimezone(timezone.utc).isoformat()


def from_iso(value: str | None) -> datetime | None:
    return datetime.fromisoformat(value) if value else None


class RadarDatabaseError(RuntimeError):
    """Raised when persistent Tech Radar storage cannot be used safely."""


class RadarDatabase:
    def __init__(self, path: str | Path, default_configuration: RadarConfiguration) -> None:
        self.path = Path(path).expanduser().resolve()
        self._default_configuration = default_configuration

    def initialize(self) -> None:
        try:
            self.path.parent.mkdir(parents=True, exist_ok=True)
            with self._connect() as connection:
                connection.executescript(
                    """
                    CREATE TABLE IF NOT EXISTS schema_version (
                        version INTEGER NOT NULL
                    );

                    CREATE TABLE IF NOT EXISTS radar_config (
                        id INTEGER PRIMARY KEY CHECK (id = 1),
                        enabled INTEGER NOT NULL,
                        topics_json TEXT NOT NULL,
                        collection_interval_minutes INTEGER NOT NULL,
                        digest_interval_hours INTEGER NOT NULL,
                        digest_window_hours INTEGER NOT NULL,
                        top_story_limit INTEGER NOT NULL,
                        new_story_limit INTEGER NOT NULL,
                        created_at TEXT NOT NULL,
                        updated_at TEXT NOT NULL
                    );

                    CREATE TABLE IF NOT EXISTS stories (
                        hn_id INTEGER PRIMARY KEY,
                        story_type TEXT NOT NULL,
                        title TEXT,
                        url TEXT,
                        domain TEXT,
                        author TEXT,
                        published_at TEXT,
                        first_seen_at TEXT NOT NULL,
                        last_seen_at TEXT NOT NULL,
                        matched_topics_json TEXT NOT NULL,
                        is_deleted INTEGER NOT NULL DEFAULT 0,
                        is_dead INTEGER NOT NULL DEFAULT 0
                    );

                    CREATE TABLE IF NOT EXISTS story_snapshots (
                        id INTEGER PRIMARY KEY AUTOINCREMENT,
                        hn_id INTEGER NOT NULL REFERENCES stories(hn_id) ON DELETE CASCADE,
                        source_list TEXT NOT NULL,
                        list_rank INTEGER,
                        score INTEGER NOT NULL,
                        comment_count INTEGER NOT NULL,
                        collected_at TEXT NOT NULL,
                        UNIQUE (hn_id, source_list, collected_at)
                    );

                    CREATE INDEX IF NOT EXISTS idx_story_snapshots_story_time
                        ON story_snapshots(hn_id, collected_at);
                    CREATE INDEX IF NOT EXISTS idx_story_snapshots_time
                        ON story_snapshots(collected_at);

                    CREATE TABLE IF NOT EXISTS collection_runs (
                        id INTEGER PRIMARY KEY AUTOINCREMENT,
                        trigger_type TEXT NOT NULL,
                        status TEXT NOT NULL,
                        started_at TEXT NOT NULL,
                        finished_at TEXT,
                        fetched_items INTEGER NOT NULL DEFAULT 0,
                        new_items INTEGER NOT NULL DEFAULT 0,
                        matched_items INTEGER NOT NULL DEFAULT 0,
                        snapshots_written INTEGER NOT NULL DEFAULT 0,
                        error_message TEXT
                    );

                    CREATE INDEX IF NOT EXISTS idx_collection_runs_started_at
                        ON collection_runs(started_at);

                    CREATE TABLE IF NOT EXISTS digests (
                        id TEXT PRIMARY KEY,
                        period_start TEXT NOT NULL,
                        period_end TEXT NOT NULL,
                        generated_at TEXT NOT NULL,
                        config_updated_at TEXT NOT NULL,
                        payload_json TEXT NOT NULL,
                        delivered_at TEXT
                    );

                    CREATE INDEX IF NOT EXISTS idx_digests_generated_at
                        ON digests(generated_at);
                    """
                )
                row = connection.execute("SELECT version FROM schema_version LIMIT 1").fetchone()
                if row is None:
                    connection.execute("INSERT INTO schema_version(version) VALUES (1)")
                elif int(row["version"]) != 1:
                    raise RadarDatabaseError(
                        f"Unsupported Tech Radar database schema version: {row['version']}"
                    )

                if connection.execute("SELECT 1 FROM radar_config WHERE id = 1").fetchone() is None:
                    self._insert_configuration(connection, self._default_configuration)
        except (OSError, sqlite3.Error) as error:
            raise RadarDatabaseError(f"Cannot initialize Tech Radar database: {error}") from error

    def get_configuration(self) -> RadarConfiguration:
        with self._connect() as connection:
            row = connection.execute("SELECT * FROM radar_config WHERE id = 1").fetchone()
        if row is None:
            raise RadarDatabaseError("Tech Radar configuration is missing.")
        return self._configuration_from_row(row)

    def save_configuration(self, configuration: RadarConfiguration) -> None:
        with self._connect() as connection:
            connection.execute(
                """
                UPDATE radar_config
                SET enabled = ?, topics_json = ?, collection_interval_minutes = ?,
                    digest_interval_hours = ?, digest_window_hours = ?,
                    top_story_limit = ?, new_story_limit = ?, updated_at = ?
                WHERE id = 1
                """,
                (
                    int(configuration.enabled),
                    json.dumps(configuration.topics),
                    configuration.collection_interval_minutes,
                    configuration.digest_interval_hours,
                    configuration.digest_window_hours,
                    configuration.top_story_limit,
                    configuration.new_story_limit,
                    to_iso(configuration.updated_at),
                ),
            )

    def rematch_stories(self, topics: list[str]) -> None:
        with self._connect() as connection:
            rows = connection.execute("SELECT hn_id, title FROM stories").fetchall()
            connection.executemany(
                "UPDATE stories SET matched_topics_json = ? WHERE hn_id = ?",
                [
                    (json.dumps(match_topics(row["title"], topics)), int(row["hn_id"]))
                    for row in rows
                ],
            )

    def story_ids_to_fetch(
        self,
        candidate_ids: list[int],
        *,
        matched_refresh_before: datetime,
    ) -> list[int]:
        if not candidate_ids:
            return []
        placeholders = ",".join("?" for _ in candidate_ids)
        with self._connect() as connection:
            rows = connection.execute(
                f"SELECT hn_id, last_seen_at, matched_topics_json FROM stories WHERE hn_id IN ({placeholders})",
                candidate_ids,
            ).fetchall()
        states = {int(row["hn_id"]): row for row in rows}
        result: list[int] = []
        for story_id in candidate_ids:
            state = states.get(story_id)
            if state is None:
                result.append(story_id)
                continue
            matched_topics = json.loads(state["matched_topics_json"])
            last_seen_at = from_iso(state["last_seen_at"])
            if matched_topics and last_seen_at is not None and last_seen_at <= matched_refresh_before:
                result.append(story_id)
        return result

    def start_collection_run(self, trigger_type: str, started_at: datetime) -> int:
        with self._connect() as connection:
            cursor = connection.execute(
                """
                INSERT INTO collection_runs(trigger_type, status, started_at)
                VALUES (?, 'running', ?)
                """,
                (trigger_type, to_iso(started_at)),
            )
            return int(cursor.lastrowid)

    def finish_collection_run(
        self,
        run_id: int,
        *,
        status: str,
        finished_at: datetime,
        fetched_items: int,
        new_items: int,
        matched_items: int,
        snapshots_written: int,
        error_message: str | None,
    ) -> CollectionRunResult:
        with self._connect() as connection:
            connection.execute(
                """
                UPDATE collection_runs
                SET status = ?, finished_at = ?, fetched_items = ?, new_items = ?,
                    matched_items = ?, snapshots_written = ?, error_message = ?
                WHERE id = ?
                """,
                (
                    status,
                    to_iso(finished_at),
                    fetched_items,
                    new_items,
                    matched_items,
                    snapshots_written,
                    error_message,
                    run_id,
                ),
            )
            row = connection.execute("SELECT * FROM collection_runs WHERE id = ?", (run_id,)).fetchone()
        if row is None:
            raise RadarDatabaseError(f"Collection run {run_id} was not found.")
        return self._run_from_row(row)

    def latest_collection_run(self) -> CollectionRunResult | None:
        with self._connect() as connection:
            row = connection.execute(
                "SELECT * FROM collection_runs ORDER BY id DESC LIMIT 1"
            ).fetchone()
        return self._run_from_row(row) if row is not None else None

    def last_successful_collection_at(self) -> datetime | None:
        with self._connect() as connection:
            row = connection.execute(
                """
                SELECT finished_at FROM collection_runs
                WHERE status IN ('succeeded', 'partial') AND finished_at IS NOT NULL
                ORDER BY id DESC LIMIT 1
                """
            ).fetchone()
        return from_iso(row["finished_at"]) if row is not None else None

    def save_collected_stories(
        self,
        stories: list[HackerNewsStory],
        *,
        topics: list[str],
        top_ranks: dict[int, int],
        new_ranks: dict[int, int],
        collected_at: datetime,
    ) -> tuple[int, int, int]:
        if not stories:
            return 0, 0, 0

        story_ids = [story.hn_id for story in stories]
        placeholders = ",".join("?" for _ in story_ids)
        timestamp = to_iso(collected_at)
        with self._connect() as connection:
            existing = {
                int(row["hn_id"])
                for row in connection.execute(
                    f"SELECT hn_id FROM stories WHERE hn_id IN ({placeholders})",
                    story_ids,
                ).fetchall()
            }
            matched_count = 0
            snapshots_written = 0
            for story in stories:
                matched_topics = match_topics(story.title, topics)
                if story.is_deleted or story.is_dead:
                    matched_topics = []
                if matched_topics:
                    matched_count += 1
                domain = self._domain_from_url(story.url)
                connection.execute(
                    """
                    INSERT INTO stories(
                        hn_id, story_type, title, url, domain, author, published_at,
                        first_seen_at, last_seen_at, matched_topics_json, is_deleted, is_dead
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(hn_id) DO UPDATE SET
                        story_type = excluded.story_type,
                        title = excluded.title,
                        url = excluded.url,
                        domain = excluded.domain,
                        author = excluded.author,
                        published_at = excluded.published_at,
                        last_seen_at = excluded.last_seen_at,
                        matched_topics_json = excluded.matched_topics_json,
                        is_deleted = excluded.is_deleted,
                        is_dead = excluded.is_dead
                    """,
                    (
                        story.hn_id,
                        story.story_type,
                        story.title,
                        story.url,
                        domain,
                        story.author,
                        to_iso(story.published_at) if story.published_at else None,
                        timestamp,
                        timestamp,
                        json.dumps(matched_topics),
                        int(story.is_deleted),
                        int(story.is_dead),
                    ),
                )
                if not matched_topics:
                    continue
                in_top = story.hn_id in top_ranks
                in_new = story.hn_id in new_ranks
                source_list = "top,new" if in_top and in_new else "top" if in_top else "new"
                rank_candidates = [
                    rank
                    for rank in (top_ranks.get(story.hn_id), new_ranks.get(story.hn_id))
                    if rank is not None
                ]
                cursor = connection.execute(
                    """
                    INSERT OR IGNORE INTO story_snapshots(
                        hn_id, source_list, list_rank, score, comment_count, collected_at
                    ) VALUES (?, ?, ?, ?, ?, ?)
                    """,
                    (
                        story.hn_id,
                        source_list,
                        min(rank_candidates) if rank_candidates else None,
                        story.score,
                        story.comment_count,
                        timestamp,
                    ),
                )
                snapshots_written += max(cursor.rowcount, 0)
        return len(set(story_ids) - existing), matched_count, snapshots_written

    def load_digest_rows(self, period_start: datetime, period_end: datetime) -> list[dict[str, Any]]:
        with self._connect() as connection:
            rows = connection.execute(
                """
                SELECT
                    s.hn_id, s.title, s.url, s.domain, s.published_at,
                    s.first_seen_at, s.matched_topics_json,
                    ss.score, ss.comment_count, ss.collected_at
                FROM stories s
                JOIN story_snapshots ss ON ss.hn_id = s.hn_id
                WHERE ss.collected_at >= ? AND ss.collected_at <= ?
                    AND s.is_deleted = 0 AND s.is_dead = 0
                ORDER BY s.hn_id, ss.collected_at
                """,
                (to_iso(period_start), to_iso(period_end)),
            ).fetchall()
        return [dict(row) for row in rows]

    def save_digest(self, digest: TechDigest, config_updated_at: datetime) -> None:
        with self._connect() as connection:
            connection.execute(
                """
                INSERT OR REPLACE INTO digests(
                    id, period_start, period_end, generated_at, config_updated_at, payload_json
                ) VALUES (?, ?, ?, ?, ?, ?)
                """,
                (
                    digest.digest_id,
                    to_iso(digest.period_start),
                    to_iso(digest.period_end),
                    to_iso(digest.generated_at),
                    to_iso(config_updated_at),
                    digest.model_dump_json(),
                ),
            )

    def latest_digest(self) -> TechDigest | None:
        with self._connect() as connection:
            row = connection.execute(
                "SELECT payload_json FROM digests ORDER BY generated_at DESC LIMIT 1"
            ).fetchone()
        return TechDigest.model_validate_json(row["payload_json"]) if row is not None else None

    def counts(self) -> tuple[int, int, int]:
        with self._connect() as connection:
            stories = int(connection.execute("SELECT COUNT(*) FROM stories").fetchone()[0])
            snapshots = int(connection.execute("SELECT COUNT(*) FROM story_snapshots").fetchone()[0])
            digests = int(connection.execute("SELECT COUNT(*) FROM digests").fetchone()[0])
        return stories, snapshots, digests

    def cleanup(self, *, now: datetime) -> None:
        unmatched_before = to_iso(now - timedelta(days=7))
        snapshots_before = to_iso(now - timedelta(days=30))
        runs_before = to_iso(now - timedelta(days=90))
        digests_before = to_iso(now - timedelta(days=180))
        with self._connect() as connection:
            connection.execute("DELETE FROM story_snapshots WHERE collected_at < ?", (snapshots_before,))
            connection.execute("DELETE FROM collection_runs WHERE started_at < ?", (runs_before,))
            connection.execute("DELETE FROM digests WHERE generated_at < ?", (digests_before,))
            connection.execute(
                """
                DELETE FROM stories
                WHERE last_seen_at < ? AND matched_topics_json = '[]'
                    AND NOT EXISTS (
                        SELECT 1 FROM story_snapshots WHERE story_snapshots.hn_id = stories.hn_id
                    )
                """,
                (unmatched_before,),
            )

    def _connect(self) -> sqlite3.Connection:
        connection = sqlite3.connect(self.path, timeout=5.0)
        connection.row_factory = sqlite3.Row
        connection.execute("PRAGMA journal_mode = WAL")
        connection.execute("PRAGMA foreign_keys = ON")
        connection.execute("PRAGMA busy_timeout = 5000")
        return connection

    @staticmethod
    def _insert_configuration(
        connection: sqlite3.Connection,
        configuration: RadarConfiguration,
    ) -> None:
        connection.execute(
            """
            INSERT INTO radar_config(
                id, enabled, topics_json, collection_interval_minutes,
                digest_interval_hours, digest_window_hours, top_story_limit,
                new_story_limit, created_at, updated_at
            ) VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                int(configuration.enabled),
                json.dumps(configuration.topics),
                configuration.collection_interval_minutes,
                configuration.digest_interval_hours,
                configuration.digest_window_hours,
                configuration.top_story_limit,
                configuration.new_story_limit,
                to_iso(configuration.created_at),
                to_iso(configuration.updated_at),
            ),
        )

    @staticmethod
    def _configuration_from_row(row: sqlite3.Row) -> RadarConfiguration:
        return RadarConfiguration(
            enabled=bool(row["enabled"]),
            topics=json.loads(row["topics_json"]),
            collection_interval_minutes=int(row["collection_interval_minutes"]),
            digest_interval_hours=int(row["digest_interval_hours"]),
            digest_window_hours=int(row["digest_window_hours"]),
            top_story_limit=int(row["top_story_limit"]),
            new_story_limit=int(row["new_story_limit"]),
            created_at=from_iso(row["created_at"]),
            updated_at=from_iso(row["updated_at"]),
        )

    @staticmethod
    def _run_from_row(row: sqlite3.Row) -> CollectionRunResult:
        return CollectionRunResult(
            run_id=int(row["id"]),
            trigger_type=row["trigger_type"],
            status=row["status"],
            started_at=from_iso(row["started_at"]),
            finished_at=from_iso(row["finished_at"]),
            fetched_items=int(row["fetched_items"]),
            new_items=int(row["new_items"]),
            matched_items=int(row["matched_items"]),
            snapshots_written=int(row["snapshots_written"]),
            error_message=row["error_message"],
        )

    @staticmethod
    def _domain_from_url(url: str | None) -> str | None:
        if not url:
            return None
        domain = urlparse(url).hostname
        if not domain:
            return None
        return domain.removeprefix("www.").lower()
