from __future__ import annotations

import json
import math
import statistics
from dataclasses import dataclass
from pathlib import Path

from .embedders import EmbeddingProvider
from .models import EmbeddedChunk, StrategyMetrics


@dataclass(slots=True, frozen=True)
class EvaluationQuestion:
    query: str
    expected_source: str


@dataclass(slots=True, frozen=True)
class EvaluationResult:
    query: str
    expected_source: str
    top_sources: tuple[str, ...]
    reciprocal_rank: float


def load_questions(path: Path) -> list[EvaluationQuestion]:
    if not path.exists():
        return []
    data = json.loads(path.read_text(encoding="utf-8"))
    return [
        EvaluationQuestion(query=str(item["query"]), expected_source=str(item["expected_source"]))
        for item in data
    ]


def _dot(first: tuple[float, ...] | list[float], second: list[float]) -> float:
    return sum(left * right for left, right in zip(first, second, strict=False))


async def evaluate_strategy(
    *,
    strategy: str,
    embedded_chunks: list[EmbeddedChunk],
    questions: list[EvaluationQuestion],
    embedder: EmbeddingProvider,
    batch_size: int,
) -> tuple[StrategyMetrics, list[EvaluationResult]]:
    strategy_chunks = [item for item in embedded_chunks if item.chunk.strategy == strategy]
    sizes = [item.chunk.word_count for item in strategy_chunks]
    results: list[EvaluationResult] = []
    if questions and strategy_chunks:
        query_vectors: list[list[float]] = []
        for start in range(0, len(questions), batch_size):
            query_vectors.extend(
                await embedder.embed_batch(
                    [item.query for item in questions[start : start + batch_size]]
                )
            )
        for question, query_vector in zip(questions, query_vectors, strict=True):
            ranked = sorted(
                strategy_chunks,
                key=lambda item: _dot(item.vector, query_vector),
                reverse=True,
            )
            top_sources = tuple(item.chunk.source for item in ranked[:3])
            expected_rank = next(
                (
                    index
                    for index, item in enumerate(ranked, start=1)
                    if item.chunk.source == question.expected_source
                ),
                None,
            )
            results.append(
                EvaluationResult(
                    query=question.query,
                    expected_source=question.expected_source,
                    top_sources=top_sources,
                    reciprocal_rank=1.0 / expected_rank if expected_rank else 0.0,
                )
            )

    recall = (
        sum(item.expected_source in item.top_sources for item in results) / len(results)
        if results
        else 0.0
    )
    mrr = statistics.fmean(item.reciprocal_rank for item in results) if results else 0.0
    top1 = (
        sum(bool(item.top_sources) and item.top_sources[0] == item.expected_source for item in results)
        / len(results)
        if results
        else 0.0
    )
    sorted_sizes = sorted(sizes)
    p95_index = max(0, math.ceil(len(sorted_sizes) * 0.95) - 1) if sorted_sizes else 0
    metrics = StrategyMetrics(
        strategy=strategy,
        chunk_count=len(strategy_chunks),
        min_words=min(sizes, default=0),
        mean_words=round(statistics.fmean(sizes), 2) if sizes else 0.0,
        median_words=round(statistics.median(sizes), 2) if sizes else 0.0,
        p95_words=float(sorted_sizes[p95_index]) if sorted_sizes else 0.0,
        max_words=max(sizes, default=0),
        text_words_with_overlap=sum(sizes),
        unique_sections=len({item.chunk.section for item in strategy_chunks}),
        recall_at_3=round(recall, 4),
        mrr=round(mrr, 4),
        top1_accuracy=round(top1, 4),
    )
    return metrics, results
