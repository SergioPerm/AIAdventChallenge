from __future__ import annotations

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator


DEFAULT_TOPICS = [
    "swift",
    "swiftui",
    "ios",
    "xcode",
    "apple developer",
    "mcp",
    "model context protocol",
    "ai agent",
    "llm",
]


class StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class RadarConfiguration(StrictModel):
    enabled: bool = True
    topics: list[str] = Field(default_factory=lambda: list(DEFAULT_TOPICS), min_length=1, max_length=20)
    collection_interval_minutes: int = Field(default=15, ge=5, le=1440)
    digest_interval_hours: int = Field(default=6, ge=1, le=168)
    digest_window_hours: int = Field(default=24, ge=1, le=168)
    top_story_limit: int = Field(default=60, ge=10, le=100)
    new_story_limit: int = Field(default=100, ge=10, le=200)
    created_at: datetime
    updated_at: datetime

    @field_validator("topics")
    @classmethod
    def normalize_topics(cls, value: list[str]) -> list[str]:
        normalized: list[str] = []
        seen: set[str] = set()
        for topic in value:
            candidate = " ".join(topic.strip().lower().split())
            if not 2 <= len(candidate) <= 50:
                raise ValueError("Each topic must contain between 2 and 50 characters.")
            if candidate not in seen:
                normalized.append(candidate)
                seen.add(candidate)
        if not normalized:
            raise ValueError("At least one topic is required.")
        return normalized


class RadarConfigurationResult(StrictModel):
    enabled: bool
    topics: list[str]
    collection_interval_minutes: int
    digest_interval_hours: int
    digest_window_hours: int
    top_story_limit: int
    new_story_limit: int
    next_collection_at: datetime | None
    next_digest_at: datetime | None
    updated_at: datetime


class HackerNewsStory(StrictModel):
    hn_id: int = Field(gt=0)
    story_type: str
    title: str | None
    url: str | None
    author: str | None
    published_at: datetime | None
    score: int = Field(ge=0)
    comment_count: int = Field(ge=0)
    is_deleted: bool = False
    is_dead: bool = False


class CollectionRunResult(StrictModel):
    run_id: int
    trigger_type: Literal["scheduled", "startup", "manual"]
    status: Literal["running", "succeeded", "partial", "failed"]
    started_at: datetime
    finished_at: datetime | None
    fetched_items: int = Field(ge=0)
    new_items: int = Field(ge=0)
    matched_items: int = Field(ge=0)
    snapshots_written: int = Field(ge=0)
    error_message: str | None


class StoryMetric(StrictModel):
    hn_id: int
    title: str
    url: str | None
    hn_url: str
    domain: str | None
    topics: list[str]
    published_at: datetime | None
    score: int
    comments: int
    score_delta: int | None
    comments_delta: int | None
    score_velocity: float | None
    comment_velocity: float | None
    momentum: int | None


class NamedCount(StrictModel):
    name: str
    story_count: int = Field(ge=0)


class DigestTotals(StrictModel):
    matched_stories: int = Field(ge=0)
    new_stories: int = Field(ge=0)
    snapshots: int = Field(ge=0)


class DataFreshness(StrictModel):
    last_successful_collection_at: datetime | None
    is_stale: bool


class TechDigest(StrictModel):
    status: Literal["ready", "empty", "warming_up", "stale", "unavailable"]
    digest_id: str
    source: Literal["hacker_news"] = "hacker_news"
    period_start: datetime
    period_end: datetime
    generated_at: datetime
    topics: list[str]
    totals: DigestTotals
    topic_breakdown: list[NamedCount]
    fastest_rising: list[StoryMetric]
    most_discussed: list[StoryMetric]
    top_domains: list[NamedCount]
    data_freshness: DataFreshness
    warnings: list[str]


class RadarStatus(StrictModel):
    enabled: bool
    topics: list[str]
    collection_interval_minutes: int
    digest_interval_hours: int
    digest_window_hours: int
    next_collection_at: datetime | None
    next_digest_at: datetime | None
    last_run: CollectionRunResult | None
    story_count: int = Field(ge=0)
    snapshot_count: int = Field(ge=0)
    digest_count: int = Field(ge=0)
    database_path: str
    is_stale: bool
    last_error: str | None
