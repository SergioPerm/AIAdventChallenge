from __future__ import annotations

import asyncio
import hashlib
import math
import re
from typing import Protocol

import httpx


class EmbeddingProvider(Protocol):
    model_name: str
    dimension: int | None

    async def health_check(self) -> None: ...

    async def embed_batch(self, texts: list[str]) -> list[list[float]]: ...

    async def close(self) -> None: ...


def normalize_vector(vector: list[float]) -> tuple[list[float], float]:
    norm = math.sqrt(sum(value * value for value in vector))
    if norm == 0:
        raise ValueError("Embedding provider returned an all-zero vector")
    return [value / norm for value in vector], norm


class OllamaEmbeddingProvider:
    def __init__(
        self,
        *,
        model: str = "embeddinggemma",
        base_url: str = "http://127.0.0.1:11434",
        timeout_seconds: float = 120,
        max_retries: int = 3,
    ) -> None:
        self.model_name = model
        self.base_url = base_url.rstrip("/")
        self.max_retries = max_retries
        self.dimension: int | None = None
        self._client = httpx.AsyncClient(timeout=timeout_seconds)

    async def health_check(self) -> None:
        try:
            response = await self._client.get(f"{self.base_url}/api/tags")
            response.raise_for_status()
        except httpx.HTTPError as error:
            raise RuntimeError(
                f"Cannot reach Ollama at {self.base_url}. Start Ollama and retry: {error}"
            ) from error
        models = [item.get("name", "") for item in response.json().get("models", [])]
        normalized = self.model_name.split(":", 1)[0]
        if not any(name == self.model_name or name.split(":", 1)[0] == normalized for name in models):
            raise RuntimeError(
                f"Ollama model '{self.model_name}' is not installed. Run: ollama pull {self.model_name}"
            )

    async def embed_batch(self, texts: list[str]) -> list[list[float]]:
        if not texts:
            return []
        last_error: Exception | None = None
        for attempt in range(self.max_retries):
            try:
                response = await self._client.post(
                    f"{self.base_url}/api/embed",
                    # embeddinggemma has a finite context window. Truncation keeps a large
                    # changed-files query usable instead of turning it into an HTTP 400.
                    json={"model": self.model_name, "input": texts, "truncate": True},
                )
                response.raise_for_status()
                embeddings = response.json().get("embeddings", [])
                if len(embeddings) != len(texts):
                    raise RuntimeError(
                        f"Ollama returned {len(embeddings)} vectors for {len(texts)} inputs"
                    )
                normalized: list[list[float]] = []
                for raw_vector in embeddings:
                    vector, _ = normalize_vector([float(value) for value in raw_vector])
                    if self.dimension is None:
                        self.dimension = len(vector)
                    if len(vector) != self.dimension:
                        raise RuntimeError("Ollama returned inconsistent embedding dimensions")
                    normalized.append(vector)
                return normalized
            except (httpx.HTTPError, RuntimeError, ValueError) as error:
                last_error = error
                if attempt + 1 < self.max_retries:
                    await asyncio.sleep(0.3 * (2**attempt))
        raise RuntimeError(
            f"Ollama embedding failed after {self.max_retries} attempts: {last_error}"
        ) from last_error

    async def close(self) -> None:
        await self._client.aclose()


class DeterministicEmbeddingProvider:
    """Network-free semantic-ish test double; never used for a production build."""

    def __init__(self, dimension: int = 64) -> None:
        self.model_name = f"deterministic-test-{dimension}"
        self.dimension: int | None = dimension

    async def health_check(self) -> None:
        return None

    async def embed_batch(self, texts: list[str]) -> list[list[float]]:
        result: list[list[float]] = []
        for text in texts:
            vector = [0.0] * int(self.dimension or 64)
            for token in re.findall(r"[\w]+", text.lower(), flags=re.UNICODE):
                digest = hashlib.sha256(token.encode("utf-8")).digest()
                index = int.from_bytes(digest[:4], "little") % len(vector)
                vector[index] += 1.0
            if not any(vector):
                vector[0] = 1.0
            normalized, _ = normalize_vector(vector)
            result.append(normalized)
        return result

    async def close(self) -> None:
        return None
