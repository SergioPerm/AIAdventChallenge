import asyncio

from app.limits import GenerationGate, RateLimiter


def test_rate_limiter_rejects_request_above_limit() -> None:
    async def scenario() -> None:
        limiter = RateLimiter(requests_per_minute=2)
        assert (await limiter.allow("phone"))[0]
        assert (await limiter.allow("phone"))[0]
        accepted, retry_after = await limiter.allow("phone")
        assert not accepted
        assert retry_after >= 1

    asyncio.run(scenario())


def test_generation_gate_bounds_waiting_queue() -> None:
    async def scenario() -> None:
        gate = GenerationGate(max_active=1, max_queue_size=0)
        assert await gate.acquire()
        assert not await gate.acquire()
        gate.release()

    asyncio.run(scenario())
