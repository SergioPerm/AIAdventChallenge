from __future__ import annotations

import hashlib
import json
from collections import Counter, defaultdict
from datetime import datetime, timedelta, timezone
from typing import Any
from uuid import NAMESPACE_URL, uuid5

from .database import from_iso
from .models import (
    DataFreshness,
    DigestTotals,
    NamedCount,
    StoryMetric,
    TechDigest,
)


def build_digest(
    rows: list[dict[str, Any]],
    *,
    topics: list[str],
    window_hours: int,
    limit: int,
    generated_at: datetime,
    last_successful_collection_at: datetime | None,
    collection_interval_minutes: int,
    digest_interval_hours: int = 6,
) -> TechDigest:
    period_end = generated_at.astimezone(timezone.utc)
    period_start = period_end - timedelta(hours=window_hours)
    requested_topics = set(topics)
    grouped: dict[int, list[dict[str, Any]]] = defaultdict(list)
    story_topics: dict[int, list[str]] = {}

    for row in rows:
        matched_topics = [
            topic for topic in json.loads(row["matched_topics_json"]) if topic in requested_topics
        ]
        if not matched_topics:
            continue
        story_id = int(row["hn_id"])
        grouped[story_id].append(row)
        story_topics[story_id] = matched_topics

    metrics: list[StoryMetric] = []
    snapshot_count = 0
    new_story_count = 0
    topic_counts: Counter[str] = Counter()
    domain_counts: Counter[str] = Counter()

    for story_id, story_rows in grouped.items():
        story_rows.sort(key=lambda row: row["collected_at"])
        first = story_rows[0]
        last = story_rows[-1]
        snapshot_count += len(story_rows)
        matched_topics = story_topics[story_id]
        topic_counts.update(matched_topics)
        if last["domain"]:
            domain_counts[str(last["domain"])] += 1

        first_seen_at = from_iso(first["first_seen_at"])
        if first_seen_at is not None and first_seen_at >= period_start:
            new_story_count += 1

        score_delta: int | None = None
        comments_delta: int | None = None
        score_velocity: float | None = None
        comment_velocity: float | None = None
        momentum: int | None = None
        if len(story_rows) >= 2:
            first_time = from_iso(first["collected_at"])
            last_time = from_iso(last["collected_at"])
            if first_time is not None and last_time is not None:
                observed_hours = max((last_time - first_time).total_seconds() / 3600, 1.0)
                score_delta = int(last["score"]) - int(first["score"])
                comments_delta = int(last["comment_count"]) - int(first["comment_count"])
                score_velocity = round(score_delta / observed_hours, 2)
                comment_velocity = round(comments_delta / observed_hours, 2)
                momentum = score_delta + 2 * comments_delta

        title = str(last["title"] or f"Hacker News item {story_id}")
        metrics.append(
            StoryMetric(
                hn_id=story_id,
                title=title,
                url=last["url"],
                hn_url=f"https://news.ycombinator.com/item?id={story_id}",
                domain=last["domain"],
                topics=matched_topics,
                published_at=from_iso(last["published_at"]),
                score=int(last["score"]),
                comments=int(last["comment_count"]),
                score_delta=score_delta,
                comments_delta=comments_delta,
                score_velocity=score_velocity,
                comment_velocity=comment_velocity,
                momentum=momentum,
            )
        )

    rising = sorted(
        (metric for metric in metrics if metric.momentum is not None),
        key=lambda metric: (
            -(metric.momentum or 0),
            -(metric.score_velocity or 0),
            -metric.score,
            metric.hn_id,
        ),
    )[:limit]
    discussed = sorted(
        metrics,
        key=lambda metric: (-metric.comments, -metric.score, metric.hn_id),
    )[:limit]

    stale_after = timedelta(minutes=max(collection_interval_minutes * 2, 30))
    is_stale = (
        last_successful_collection_at is None
        or period_end - last_successful_collection_at > stale_after
    )
    warnings: list[str] = []
    if last_successful_collection_at is None:
        status = "unavailable"
        warnings.append("No successful background collection has completed yet.")
    elif is_stale:
        status = "stale"
        warnings.append("The latest background collection is older than expected.")
    elif not metrics:
        status = "empty"
    elif not rising:
        status = "warming_up"
        warnings.append("At least two snapshots are required to calculate story momentum.")
    else:
        status = "ready"

    content_revision_parts = []
    for metric in sorted(metrics, key=lambda value: value.hn_id):
        content_revision_parts.append(
            "|".join(
                [
                    str(metric.hn_id),
                    metric.title,
                    metric.url or "",
                    ",".join(metric.topics),
                    str(metric.score),
                    str(metric.comments),
                ]
            )
        )
    content_revision = hashlib.sha256(
        "\n".join(content_revision_parts).encode("utf-8")
    ).hexdigest()
    digest_identity = "|".join(
        [
            "hacker_news",
            str(window_hours),
            str(digest_interval_hours),
            *topics,
            content_revision,
        ]
    )

    return TechDigest(
        status=status,
        digest_id=str(uuid5(NAMESPACE_URL, digest_identity)),
        period_start=period_start,
        period_end=period_end,
        generated_at=period_end,
        topics=topics,
        totals=DigestTotals(
            matched_stories=len(metrics),
            new_stories=new_story_count,
            snapshots=snapshot_count,
        ),
        topic_breakdown=[
            NamedCount(name=name, story_count=count)
            for name, count in sorted(topic_counts.items(), key=lambda item: (-item[1], item[0]))
        ],
        fastest_rising=rising,
        most_discussed=discussed,
        top_domains=[
            NamedCount(name=name, story_count=count)
            for name, count in sorted(domain_counts.items(), key=lambda item: (-item[1], item[0]))[:limit]
        ],
        data_freshness=DataFreshness(
            last_successful_collection_at=last_successful_collection_at,
            is_stale=is_stale,
        ),
        warnings=warnings,
    )
