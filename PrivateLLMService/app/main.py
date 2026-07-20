from __future__ import annotations

import asyncio
import hmac
import logging
import time
from contextlib import asynccontextmanager
from pathlib import Path
from typing import Any, Literal

import httpx
from fastapi import Depends, FastAPI, Header, HTTPException, Request
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, ConfigDict, Field, model_validator

from .limits import GenerationGate, RateLimiter
from .ollama import OllamaClient
from .settings import Settings

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s [DAY30_SERVICE] %(message)s")
logger = logging.getLogger(__name__)

ROOT = Path(__file__).resolve().parents[1]
settings = Settings.from_environment()
rate_limiter = RateLimiter(settings.rate_limit_per_minute)
generation_gate = GenerationGate(settings.max_concurrent_generations, settings.max_queue_size)
service_stats = {"requests": 0, "successful": 0, "failed": 0, "rate_limited": 0, "started_at": time.time()}


class ChatMessage(BaseModel):
    model_config = ConfigDict(extra="forbid")
    role: Literal["system", "user", "assistant"]
    content: str = Field(min_length=1)


class ChatCompletionRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    model: str | None = None
    messages: list[ChatMessage] = Field(min_length=1)
    temperature: float | None = Field(default=None, ge=0, le=2)
    max_tokens: int | None = Field(default=None, ge=1)
    top_p: float | None = Field(default=None, gt=0, le=1)
    seed: int | None = None
    reasoning_effort: Literal["none", "low", "medium", "high"] = "none"
    stream: bool = False

    @model_validator(mode="after")
    def streaming_is_not_enabled(self) -> "ChatCompletionRequest":
        if self.stream:
            raise ValueError("stream=true is not enabled in Day 30; use a normal completion")
        return self


def _client_id(request: Request) -> str:
    return request.client.host if request.client else "unknown"


def _available_allowed_models(installed_models: list[dict[str, Any]]) -> list[str]:
    """Ollama's tags API commonly appends ':latest'; configs use the short name."""
    installed_names = {
        str(model.get("name", "")).removesuffix(":latest")
        for model in installed_models
    }
    return [model for model in settings.allowed_models if model.removesuffix(":latest") in installed_names]


async def require_api_key(
    authorization: str | None = Header(default=None),
    x_api_key: str | None = Header(default=None),
) -> None:
    supplied = x_api_key
    if not supplied and authorization and authorization.lower().startswith("bearer "):
        supplied = authorization[7:]
    if not supplied or not hmac.compare_digest(supplied, settings.service_api_key):
        raise HTTPException(status_code=401, detail="A valid X-API-Key or Bearer token is required")


@asynccontextmanager
async def lifespan(app: FastAPI):
    app.state.ollama = OllamaClient(settings.ollama_base_url, settings.request_timeout_seconds)
    logger.info("started ollama=%s models=%s", settings.ollama_base_url, ",".join(settings.allowed_models))
    yield
    await app.state.ollama.close()


app = FastAPI(title="AIAdvent private LLM service", version="0.1.0", lifespan=lifespan)
app.mount("/static", StaticFiles(directory=ROOT / "web"), name="static")


@app.get("/", include_in_schema=False)
async def web_chat() -> FileResponse:
    return FileResponse(ROOT / "web" / "index.html")


@app.get("/healthz")
async def healthz(request: Request) -> JSONResponse:
    try:
        models = await request.app.state.ollama.models()
        available = _available_allowed_models(models)
        return JSONResponse({"status": "ok", "ollama": "reachable", "available_models": available})
    except httpx.HTTPError:
        return JSONResponse(status_code=503, content={"status": "degraded", "ollama": "unreachable"})


@app.get("/v1/models", dependencies=[Depends(require_api_key)])
async def list_models(request: Request) -> dict[str, Any]:
    try:
        available = _available_allowed_models(await request.app.state.ollama.models())
    except httpx.HTTPError as error:
        raise HTTPException(status_code=503, detail="Ollama is unavailable") from error
    data = [
        {"id": model, "object": "model", "owned_by": "local-ollama"}
        for model in available
    ]
    return {"object": "list", "data": data}


@app.get("/metrics", dependencies=[Depends(require_api_key)])
async def metrics() -> dict[str, Any]:
    return {
        **service_stats,
        "uptime_seconds": round(time.time() - service_stats["started_at"], 1),
        "active_generations": generation_gate.active,
        "queued_generations": generation_gate.waiting,
        "rate_limit_per_minute": settings.rate_limit_per_minute,
    }


@app.post("/v1/chat/completions", dependencies=[Depends(require_api_key)])
async def chat_completions(payload: ChatCompletionRequest, request: Request) -> dict[str, Any]:
    service_stats["requests"] += 1
    raw_body = await request.body()
    if len(raw_body) > settings.max_input_bytes:
        raise HTTPException(status_code=413, detail=f"Request must be at most {settings.max_input_bytes} bytes")
    if len(payload.messages) > settings.max_messages:
        raise HTTPException(status_code=400, detail=f"At most {settings.max_messages} messages are allowed")
    if any(len(message.content) > settings.max_message_chars for message in payload.messages):
        raise HTTPException(status_code=400, detail=f"Each message must be at most {settings.max_message_chars} characters")

    allowed, retry_after = await rate_limiter.allow(_client_id(request))
    if not allowed:
        service_stats["rate_limited"] += 1
        return JSONResponse(
            status_code=429,
            content={"error": {"message": "Rate limit exceeded", "type": "rate_limit_error"}},
            headers={"Retry-After": str(retry_after)},
        )

    model = payload.model or settings.default_model
    if model not in settings.allowed_models:
        raise HTTPException(status_code=400, detail="Requested model is not permitted by this private service")

    if not await generation_gate.acquire():
        raise HTTPException(status_code=503, detail="Generation queue is full; retry shortly")
    started = time.perf_counter()
    try:
        upstream: dict[str, Any] = {
            "model": model,
            "messages": [message.model_dump() for message in payload.messages],
            "stream": False,
            "max_tokens": min(payload.max_tokens or settings.max_output_tokens, settings.max_output_tokens),
            "reasoning_effort": payload.reasoning_effort,
        }
        for field in ("temperature", "top_p", "seed"):
            value = getattr(payload, field)
            if value is not None:
                upstream[field] = value
        response = await request.app.state.ollama.chat(upstream)
        service_stats["successful"] += 1
        logger.info("chat success model=%s latency=%.2fs", model, time.perf_counter() - started)
        return response
    except httpx.TimeoutException as error:
        service_stats["failed"] += 1
        logger.warning("chat timed out model=%s", model)
        raise HTTPException(status_code=504, detail="Ollama generation timed out") from error
    except httpx.HTTPStatusError as error:
        service_stats["failed"] += 1
        logger.warning("ollama error status=%s", error.response.status_code)
        raise HTTPException(status_code=502, detail="Ollama rejected the request") from error
    except httpx.HTTPError as error:
        service_stats["failed"] += 1
        logger.warning("ollama connection failed")
        raise HTTPException(status_code=503, detail="Ollama is unavailable") from error
    except asyncio.CancelledError:
        logger.info("client disconnected while generation was pending")
        raise
    finally:
        generation_gate.release()
