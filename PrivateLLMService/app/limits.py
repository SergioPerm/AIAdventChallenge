from __future__ import annotations

import asyncio
import time
from collections import defaultdict, deque


class RateLimiter:
    """Small in-memory sliding-window limiter, intentionally dependency-free."""

    def __init__(self, requests_per_minute: int) -> None:
        self.requests_per_minute = requests_per_minute
        self._requests: dict[str, deque[float]] = defaultdict(deque)
        self._lock = asyncio.Lock()

    async def allow(self, client_id: str) -> tuple[bool, int]:
        now = time.monotonic()
        async with self._lock:
            requests = self._requests[client_id]
            while requests and now - requests[0] >= 60:
                requests.popleft()
            if len(requests) >= self.requests_per_minute:
                retry_after = max(1, int(60 - (now - requests[0])) + 1)
                return False, retry_after
            requests.append(now)
            return True, 0


class GenerationGate:
    """Limits active generations and bounds the waiting queue."""

    def __init__(self, max_active: int, max_queue_size: int) -> None:
        self._max_active = max_active
        self._semaphore = asyncio.Semaphore(max_active)
        self._max_queue_size = max_queue_size
        self._waiting = 0
        self._lock = asyncio.Lock()

    async def acquire(self) -> bool:
        async with self._lock:
            if self._semaphore.locked() and self._waiting >= self._max_queue_size:
                return False
            self._waiting += 1
        try:
            await self._semaphore.acquire()
            return True
        finally:
            async with self._lock:
                self._waiting -= 1

    def release(self) -> None:
        self._semaphore.release()

    @property
    def waiting(self) -> int:
        return self._waiting

    @property
    def active(self) -> int:
        # A metrics snapshot is read in the same asyncio event loop.
        return self._max_active - self._semaphore._value  # type: ignore[attr-defined]
