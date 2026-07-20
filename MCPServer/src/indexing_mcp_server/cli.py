from __future__ import annotations

import argparse
import asyncio
import json
import os
from pathlib import Path

from .embedders import DeterministicEmbeddingProvider, OllamaEmbeddingProvider
from .models import BuildConfig
from .pipeline import IndexingPipeline


def parser() -> argparse.ArgumentParser:
    result = argparse.ArgumentParser(description="Build the AIAdvent local document index")
    result.add_argument("corpus", type=Path)
    result.add_argument("--fixed-size", type=int, default=220)
    result.add_argument("--fixed-overlap", type=int, default=40)
    result.add_argument("--structural-max", type=int, default=320)
    result.add_argument("--structural-overlap", type=int, default=30)
    result.add_argument("--model", default="embeddinggemma")
    result.add_argument("--batch-size", type=int, default=16)
    result.add_argument(
        "--fake-embedder",
        action="store_true",
        help="Use only for deterministic tests; production builds use Ollama",
    )
    return result


async def run() -> None:
    arguments = parser().parse_args()
    embedder = (
        DeterministicEmbeddingProvider()
        if arguments.fake_embedder
        else OllamaEmbeddingProvider(
            model=arguments.model,
            base_url=os.getenv("OLLAMA_BASE_URL", "http://127.0.0.1:11434"),
        )
    )
    try:
        response = await IndexingPipeline().build(
            config=BuildConfig(
                corpus_root=arguments.corpus,
                fixed_size_words=arguments.fixed_size,
                fixed_overlap_words=arguments.fixed_overlap,
                structural_max_words=arguments.structural_max,
                structural_overlap_words=arguments.structural_overlap,
                embedding_model=arguments.model,
                embedding_batch_size=arguments.batch_size,
            ),
            embedder=embedder,
        )
        print(json.dumps(response.model_dump(), ensure_ascii=False, indent=2))
    finally:
        await embedder.close()


def main() -> None:
    asyncio.run(run())


if __name__ == "__main__":
    main()

