from __future__ import annotations

import os
from dataclasses import dataclass


def _integer(name: str, default: int) -> int:
    value = os.getenv(name)
    if value is None:
        return default
    try:
        return int(value)
    except ValueError as error:
        raise RuntimeError(f"{name} must be an integer") from error


@dataclass(frozen=True)
class Settings:
    service_api_key: str
    ollama_base_url: str
    default_model: str
    allowed_models: tuple[str, ...]
    rate_limit_per_minute: int
    max_concurrent_generations: int
    max_queue_size: int
    max_input_bytes: int
    max_messages: int
    max_message_chars: int
    max_output_tokens: int
    request_timeout_seconds: int

    @classmethod
    def from_environment(cls) -> "Settings":
        api_key = os.getenv("SERVICE_API_KEY", "").strip()
        if not api_key:
            raise RuntimeError(
                "SERVICE_API_KEY is required. Copy .env.example to .env and generate a secret."
            )
        default_model = os.getenv("DEFAULT_MODEL", "day29-qwen3-rag").strip()
        models = tuple(
            model.strip()
            for model in os.getenv("ALLOWED_MODELS", default_model).split(",")
            if model.strip()
        )
        if default_model not in models:
            models = (default_model, *models)
        return cls(
            service_api_key=api_key,
            ollama_base_url=os.getenv("OLLAMA_BASE_URL", "http://127.0.0.1:11434").rstrip("/"),
            default_model=default_model,
            allowed_models=models,
            rate_limit_per_minute=_integer("RATE_LIMIT_PER_MINUTE", 20),
            max_concurrent_generations=_integer("MAX_CONCURRENT_GENERATIONS", 2),
            max_queue_size=_integer("MAX_QUEUE_SIZE", 4),
            max_input_bytes=_integer("MAX_INPUT_BYTES", 32_768),
            max_messages=_integer("MAX_MESSAGES", 20),
            max_message_chars=_integer("MAX_MESSAGE_CHARS", 12_000),
            max_output_tokens=_integer("MAX_OUTPUT_TOKENS", 384),
            request_timeout_seconds=_integer("REQUEST_TIMEOUT_SECONDS", 90),
        )
