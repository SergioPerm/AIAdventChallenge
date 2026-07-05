from __future__ import annotations

import re
from collections.abc import Sequence

from .models import RetrievalHit, SimilarityHit


_TOKEN_PATTERN = re.compile(r"[A-Za-zА-Яа-яЁё0-9]+")
_CAMEL_BOUNDARY = re.compile(r"(?<=[a-zа-яё0-9])(?=[A-ZА-ЯЁ])")
_STOP_WORDS = {
    "a",
    "an",
    "and",
    "are",
    "as",
    "at",
    "be",
    "by",
    "for",
    "from",
    "how",
    "in",
    "is",
    "it",
    "of",
    "on",
    "or",
    "the",
    "to",
    "what",
    "where",
    "which",
    "with",
    "а",
    "без",
    "в",
    "где",
    "для",
    "и",
    "из",
    "как",
    "какие",
    "какой",
    "на",
    "по",
    "при",
    "с",
    "что",
    "это",
}


def tokenize(text: str) -> set[str]:
    expanded = _CAMEL_BOUNDARY.sub(" ", text.replace("_", " ").replace("-", " "))
    return {
        token.lower()
        for token in _TOKEN_PATTERN.findall(expanded)
        if len(token) > 1 and token.lower() not in _STOP_WORDS
    }


def _coverage(query_tokens: set[str], value: str) -> float:
    if not query_tokens:
        return 0.0
    return len(query_tokens & tokenize(value)) / len(query_tokens)


def _to_hit(
    item: SimilarityHit,
    *,
    rank: int | None,
    lexical_score: float,
    metadata_score: float,
    rerank_score: float,
    passed_threshold: bool,
    filter_reason: str | None,
) -> RetrievalHit:
    return RetrievalHit(
        rank=rank,
        candidate_rank=item.candidate_rank,
        score=round(rerank_score, 6),
        similarity_score=round(item.similarity_score, 6),
        lexical_score=round(lexical_score, 6),
        metadata_score=round(metadata_score, 6),
        passed_threshold=passed_threshold,
        filter_reason=filter_reason,
        chunk_id=item.chunk_id,
        strategy=item.strategy,
        source=item.source,
        file_name=item.file_name,
        title=item.title,
        section=item.section,
        chunk_index=item.chunk_index,
        start_offset=item.start_offset,
        end_offset=item.end_offset,
        word_count=item.word_count,
        text=item.text,
    )


def _source_diverse(items: Sequence[tuple[SimilarityHit, float, float, float]], limit: int):
    selected: list[tuple[SimilarityHit, float, float, float]] = []
    selected_ids: set[str] = set()
    sources: set[str] = set()
    for item in items:
        if item[0].source in sources:
            continue
        selected.append(item)
        selected_ids.add(item[0].chunk_id)
        sources.add(item[0].source)
        if len(selected) == limit:
            return selected
    for item in items:
        if item[0].chunk_id in selected_ids:
            continue
        selected.append(item)
        if len(selected) == limit:
            break
    return selected


def basic_retrieval(
    candidates: Sequence[SimilarityHit],
    *,
    top_k: int,
) -> tuple[list[RetrievalHit], list[RetrievalHit]]:
    scored = [(item, 0.0, 0.0, item.similarity_score) for item in candidates]
    selected = _source_diverse(scored, top_k)
    selected_ids = {item[0].chunk_id for item in selected}
    hits = [
        _to_hit(
            item,
            rank=rank,
            lexical_score=0.0,
            metadata_score=0.0,
            rerank_score=score,
            passed_threshold=True,
            filter_reason=None,
        )
        for rank, (item, _, _, score) in enumerate(selected, start=1)
    ]
    filtered = [
        _to_hit(
            item,
            rank=None,
            lexical_score=0.0,
            metadata_score=0.0,
            rerank_score=item.similarity_score,
            passed_threshold=True,
            filter_reason="outside final top-k",
        )
        for item in candidates
        if item.chunk_id not in selected_ids
    ]
    return hits, filtered


def enhanced_retrieval(
    candidates: Sequence[SimilarityHit],
    *,
    retrieval_query: str,
    similarity_threshold: float,
    top_k: int,
) -> tuple[list[RetrievalHit], list[RetrievalHit], int]:
    query_tokens = tokenize(retrieval_query)
    passed: list[tuple[SimilarityHit, float, float, float]] = []
    filtered: list[RetrievalHit] = []

    for item in candidates:
        lexical = _coverage(query_tokens, item.text)
        metadata = _coverage(
            query_tokens,
            f"{item.source} {item.file_name} {item.title} {item.section}",
        )
        rerank_score = 0.85 * item.similarity_score + 0.10 * lexical + 0.05 * metadata
        if item.similarity_score < similarity_threshold:
            filtered.append(
                _to_hit(
                    item,
                    rank=None,
                    lexical_score=lexical,
                    metadata_score=metadata,
                    rerank_score=rerank_score,
                    passed_threshold=False,
                    filter_reason=(
                        f"similarity {item.similarity_score:.4f} < threshold "
                        f"{similarity_threshold:.4f}"
                    ),
                )
            )
        else:
            passed.append((item, lexical, metadata, rerank_score))

    passed.sort(key=lambda value: (-value[3], value[0].candidate_rank, value[0].chunk_id))
    selected = _source_diverse(passed, top_k)
    selected_ids = {item[0].chunk_id for item in selected}
    hits = [
        _to_hit(
            item,
            rank=rank,
            lexical_score=lexical,
            metadata_score=metadata,
            rerank_score=score,
            passed_threshold=True,
            filter_reason=None,
        )
        for rank, (item, lexical, metadata, score) in enumerate(selected, start=1)
    ]
    filtered.extend(
        _to_hit(
            item,
            rank=None,
            lexical_score=lexical,
            metadata_score=metadata,
            rerank_score=score,
            passed_threshold=True,
            filter_reason="passed threshold but ranked outside final top-k",
        )
        for item, lexical, metadata, score in passed
        if item.chunk_id not in selected_ids
    )
    filtered.sort(key=lambda value: value.candidate_rank)
    return hits, filtered, len(passed)
