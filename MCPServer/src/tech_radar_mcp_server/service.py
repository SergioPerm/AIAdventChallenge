from __future__ import annotations

import asyncio
from datetime import datetime, timedelta, timezone
from typing import Literal

from apscheduler.schedulers.asyncio import AsyncIOScheduler
from apscheduler.triggers.cron import CronTrigger
from apscheduler.triggers.interval import IntervalTrigger

from .aggregator import build_digest
from .database import RadarDatabase, utc_now
from .hacker_news_client import HackerNewsClient
from .models import (
    CollectionRunResult,
    RadarConfiguration,
    RadarConfigurationResult,
    RadarStatus,
    TechDigest,
)


COLLECTION_JOB_ID = "tech-radar-collect"
DIGEST_JOB_ID = "tech-radar-build-digest"
CLEANUP_JOB_ID = "tech-radar-cleanup"


class TechRadarService:
    def __init__(self, database: RadarDatabase, client: HackerNewsClient) -> None:
        self._database = database
        self._client = client
        self._scheduler: AsyncIOScheduler | None = None
        self._collection_task: asyncio.Task[CollectionRunResult] | None = None
        self._startup_task: asyncio.Task[CollectionRunResult] | None = None
        self._collection_guard = asyncio.Lock()

    async def initialize(self, *, start_scheduler: bool = True, run_startup_collection: bool = True) -> None:
        await asyncio.to_thread(self._database.initialize)
        if not start_scheduler:
            return
        self._scheduler = AsyncIOScheduler(timezone=timezone.utc)
        configuration = await asyncio.to_thread(self._database.get_configuration)
        self._apply_schedule(configuration)
        self._scheduler.start()

        if run_startup_collection and configuration.enabled:
            last_success = await asyncio.to_thread(self._database.last_successful_collection_at)
            stale_after = timedelta(minutes=configuration.collection_interval_minutes)
            if last_success is None or utc_now() - last_success >= stale_after:
                self._startup_task = asyncio.create_task(self.collect("startup"))

    async def shutdown(self) -> None:
        if self._scheduler is not None:
            self._scheduler.shutdown(wait=False)
            self._scheduler = None
        pending_tasks = {
            task
            for task in (self._startup_task, self._collection_task)
            if task is not None and not task.done()
        }
        if pending_tasks:
            await asyncio.gather(*pending_tasks, return_exceptions=True)
        await self._client.close()

    async def configure(
        self,
        *,
        topics: list[str],
        collection_interval_minutes: int | None = None,
        digest_interval_hours: int | None = None,
        digest_window_hours: int | None = None,
        enabled: bool | None = None,
    ) -> RadarConfigurationResult:
        current = await asyncio.to_thread(self._database.get_configuration)
        now = utc_now()
        updated = RadarConfiguration(
            enabled=current.enabled if enabled is None else enabled,
            topics=topics,
            collection_interval_minutes=(
                current.collection_interval_minutes
                if collection_interval_minutes is None
                else collection_interval_minutes
            ),
            digest_interval_hours=(
                current.digest_interval_hours
                if digest_interval_hours is None
                else digest_interval_hours
            ),
            digest_window_hours=(
                current.digest_window_hours
                if digest_window_hours is None
                else digest_window_hours
            ),
            top_story_limit=current.top_story_limit,
            new_story_limit=current.new_story_limit,
            created_at=current.created_at,
            updated_at=now,
        )
        await asyncio.to_thread(self._database.save_configuration, updated)
        await asyncio.to_thread(self._database.rematch_stories, updated.topics)
        if self._scheduler is not None:
            self._apply_schedule(updated)
        return self._configuration_result(updated)

    async def collect(
        self,
        trigger_type: Literal["scheduled", "startup", "manual"] = "manual",
    ) -> CollectionRunResult:
        async with self._collection_guard:
            task = self._collection_task
            if task is None or task.done():
                task = asyncio.create_task(self._collect_once(trigger_type))
                self._collection_task = task
        try:
            return await task
        finally:
            async with self._collection_guard:
                if self._collection_task is task:
                    self._collection_task = None

    async def get_digest(
        self,
        *,
        window_hours: int | None = None,
        topics: list[str] | None = None,
        limit: int = 10,
        prefer_cached: bool = True,
    ) -> TechDigest:
        configuration = await asyncio.to_thread(self._database.get_configuration)
        requested_window = window_hours or configuration.digest_window_hours
        requested_topics = RadarConfiguration(
            **{
                **configuration.model_dump(),
                "topics": topics or configuration.topics,
            }
        ).topics

        can_use_default_cache = (
            prefer_cached
            and requested_window == configuration.digest_window_hours
            and requested_topics == configuration.topics
            and limit == 10
        )
        if can_use_default_cache:
            cached = await asyncio.to_thread(self._database.latest_digest)
            last_success = await asyncio.to_thread(
                self._database.last_successful_collection_at
            )
            if (
                cached is not None
                and cached.topics == requested_topics
                and utc_now() - cached.generated_at
                <= timedelta(hours=configuration.digest_interval_hours)
                and (
                    last_success is None
                    or cached.generated_at >= last_success
                )
            ):
                return cached

        return await self._build_digest(
            configuration=configuration,
            window_hours=requested_window,
            topics=requested_topics,
            limit=limit,
            persist=can_use_default_cache,
        )

    async def get_status(self) -> RadarStatus:
        configuration = await asyncio.to_thread(self._database.get_configuration)
        last_run, counts, last_success = await asyncio.gather(
            asyncio.to_thread(self._database.latest_collection_run),
            asyncio.to_thread(self._database.counts),
            asyncio.to_thread(self._database.last_successful_collection_at),
        )
        stale_after = timedelta(minutes=max(configuration.collection_interval_minutes * 2, 30))
        is_stale = last_success is None or utc_now() - last_success > stale_after
        return RadarStatus(
            enabled=configuration.enabled,
            topics=configuration.topics,
            collection_interval_minutes=configuration.collection_interval_minutes,
            digest_interval_hours=configuration.digest_interval_hours,
            digest_window_hours=configuration.digest_window_hours,
            next_collection_at=self._next_run_time(COLLECTION_JOB_ID),
            next_digest_at=self._next_run_time(DIGEST_JOB_ID),
            last_run=last_run,
            story_count=counts[0],
            snapshot_count=counts[1],
            digest_count=counts[2],
            database_path=str(self._database.path),
            is_stale=is_stale,
            last_error=last_run.error_message if last_run is not None else None,
        )

    async def build_scheduled_digest(self) -> TechDigest:
        configuration = await asyncio.to_thread(self._database.get_configuration)
        return await self._build_digest(
            configuration=configuration,
            window_hours=configuration.digest_window_hours,
            topics=configuration.topics,
            limit=10,
            persist=True,
        )

    async def cleanup(self) -> None:
        await asyncio.to_thread(self._database.cleanup, now=utc_now())

    async def _collect_once(
        self,
        trigger_type: Literal["scheduled", "startup", "manual"],
    ) -> CollectionRunResult:
        started_at = utc_now()
        run_id = await asyncio.to_thread(
            self._database.start_collection_run,
            trigger_type,
            started_at,
        )
        fetched_items = 0
        new_items = 0
        matched_items = 0
        snapshots_written = 0
        try:
            configuration = await asyncio.to_thread(self._database.get_configuration)
            top_ids, new_ids = await asyncio.gather(
                self._client.get_story_ids("topstories", configuration.top_story_limit),
                self._client.get_story_ids("newstories", configuration.new_story_limit),
            )
            top_ranks = {story_id: rank for rank, story_id in enumerate(top_ids, start=1)}
            new_ranks = {story_id: rank for rank, story_id in enumerate(new_ids, start=1)}
            candidate_ids = list(dict.fromkeys([*top_ids, *new_ids]))
            refresh_before = (
                started_at
                if trigger_type == "manual"
                else started_at - timedelta(minutes=configuration.collection_interval_minutes)
            )
            fetch_ids = await asyncio.to_thread(
                self._database.story_ids_to_fetch,
                candidate_ids,
                matched_refresh_before=refresh_before,
            )
            stories, failed_ids = await self._client.get_stories(fetch_ids)
            fetched_items = len(stories)
            new_items, matched_items, snapshots_written = await asyncio.to_thread(
                self._database.save_collected_stories,
                stories,
                topics=configuration.topics,
                top_ranks=top_ranks,
                new_ranks=new_ranks,
                collected_at=utc_now(),
            )
            status = "partial" if failed_ids else "succeeded"
            error_message = (
                f"{len(failed_ids)} Hacker News item requests failed."
                if failed_ids
                else None
            )
            return await asyncio.to_thread(
                self._database.finish_collection_run,
                run_id,
                status=status,
                finished_at=utc_now(),
                fetched_items=fetched_items,
                new_items=new_items,
                matched_items=matched_items,
                snapshots_written=snapshots_written,
                error_message=error_message,
            )
        except Exception as error:
            message = str(error).strip() or error.__class__.__name__
            return await asyncio.to_thread(
                self._database.finish_collection_run,
                run_id,
                status="failed",
                finished_at=utc_now(),
                fetched_items=fetched_items,
                new_items=new_items,
                matched_items=matched_items,
                snapshots_written=snapshots_written,
                error_message=message[:500],
            )

    async def _build_digest(
        self,
        *,
        configuration: RadarConfiguration,
        window_hours: int,
        topics: list[str],
        limit: int,
        persist: bool,
    ) -> TechDigest:
        generated_at = utc_now()
        rows, last_success = await asyncio.gather(
            asyncio.to_thread(
                self._database.load_digest_rows,
                generated_at - timedelta(hours=window_hours),
                generated_at,
            ),
            asyncio.to_thread(self._database.last_successful_collection_at),
        )
        digest = build_digest(
            rows,
            topics=topics,
            window_hours=window_hours,
            limit=limit,
            generated_at=generated_at,
            last_successful_collection_at=last_success,
            collection_interval_minutes=configuration.collection_interval_minutes,
            digest_interval_hours=configuration.digest_interval_hours,
        )
        if persist:
            await asyncio.to_thread(
                self._database.save_digest,
                digest,
                configuration.updated_at,
            )
        return digest

    def _apply_schedule(self, configuration: RadarConfiguration) -> None:
        scheduler = self._scheduler
        if scheduler is None:
            return
        for job_id in (COLLECTION_JOB_ID, DIGEST_JOB_ID):
            if scheduler.get_job(job_id) is not None:
                scheduler.remove_job(job_id)
        if configuration.enabled:
            scheduler.add_job(
                self.collect,
                trigger=IntervalTrigger(
                    minutes=configuration.collection_interval_minutes,
                    timezone=timezone.utc,
                ),
                args=["scheduled"],
                id=COLLECTION_JOB_ID,
                replace_existing=True,
                max_instances=1,
                coalesce=True,
                misfire_grace_time=configuration.collection_interval_minutes * 60,
            )
            scheduler.add_job(
                self.build_scheduled_digest,
                trigger=IntervalTrigger(
                    hours=configuration.digest_interval_hours,
                    timezone=timezone.utc,
                ),
                id=DIGEST_JOB_ID,
                replace_existing=True,
                max_instances=1,
                coalesce=True,
                misfire_grace_time=configuration.digest_interval_hours * 3600,
            )
        scheduler.add_job(
            self.cleanup,
            trigger=CronTrigger(hour=3, minute=30, timezone=timezone.utc),
            id=CLEANUP_JOB_ID,
            replace_existing=True,
            max_instances=1,
            coalesce=True,
            misfire_grace_time=3600,
        )

    def _configuration_result(self, configuration: RadarConfiguration) -> RadarConfigurationResult:
        return RadarConfigurationResult(
            enabled=configuration.enabled,
            topics=configuration.topics,
            collection_interval_minutes=configuration.collection_interval_minutes,
            digest_interval_hours=configuration.digest_interval_hours,
            digest_window_hours=configuration.digest_window_hours,
            top_story_limit=configuration.top_story_limit,
            new_story_limit=configuration.new_story_limit,
            next_collection_at=self._next_run_time(COLLECTION_JOB_ID),
            next_digest_at=self._next_run_time(DIGEST_JOB_ID),
            updated_at=configuration.updated_at,
        )

    def _next_run_time(self, job_id: str) -> datetime | None:
        if self._scheduler is None:
            return None
        job = self._scheduler.get_job(job_id)
        return job.next_run_time if job is not None else None
