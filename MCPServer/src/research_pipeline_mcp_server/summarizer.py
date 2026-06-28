from __future__ import annotations

import json
import re
from collections.abc import Iterable
from typing import Any

from .models import SummaryResponse, SummarySource

_SENTENCE_BOUNDARY = re.compile(r"(?<=[.!?…])\s+(?=[A-ZА-ЯЁ0-9])")
_CITATION = re.compile(r"\[(?:\d+|citation needed)\]", re.IGNORECASE)


def summarize_content(
    content: str,
    *,
    max_points: int,
    requested_title: str | None = None,
) -> SummaryResponse:
    title, texts, sources = _parse_content(content, requested_title)
    key_points = _unique_sentences(texts)[:max_points]

    if not key_points:
        key_points = ["The supplied content did not contain enough text to summarize."]

    overview = " ".join(key_points[:2])
    markdown = _render_markdown(title, overview, key_points, sources)
    return SummaryResponse(
        title=title,
        overview=overview,
        key_points=key_points,
        sources=sources,
        markdown=markdown,
    )


def _parse_content(
    content: str,
    requested_title: str | None,
) -> tuple[str, list[str], list[SummarySource]]:
    stripped = content.strip()
    title = (requested_title or "Research Note").strip() or "Research Note"
    texts: list[str] = []
    sources: list[SummarySource] = []

    try:
        payload: Any = json.loads(stripped)
    except json.JSONDecodeError:
        payload = None

    if isinstance(payload, dict) and isinstance(payload.get("results"), list):
        query = payload.get("query")
        if requested_title is None and isinstance(query, str) and query.strip():
            title = query.strip()
        for item in payload["results"]:
            if not isinstance(item, dict):
                continue
            item_title = str(item.get("title", "")).strip()
            extract = str(item.get("extract", "")).strip()
            url = str(item.get("url", "")).strip()
            if extract:
                texts.append(extract)
            if item_title and url:
                sources.append(SummarySource(title=item_title, url=url))
    else:
        texts.append(stripped)

    return title, texts, _unique_sources(sources)


def _unique_sentences(texts: Iterable[str]) -> list[str]:
    sentences: list[str] = []
    seen: set[str] = set()
    for text in texts:
        cleaned = _CITATION.sub("", " ".join(text.split()))
        for sentence in _SENTENCE_BOUNDARY.split(cleaned):
            normalized = sentence.strip(" \n\t-•")
            if len(normalized) < 30:
                continue
            key = normalized.casefold()
            if key in seen:
                continue
            seen.add(key)
            sentences.append(normalized)
    return sentences


def _unique_sources(sources: Iterable[SummarySource]) -> list[SummarySource]:
    unique: list[SummarySource] = []
    seen: set[str] = set()
    for source in sources:
        if source.url in seen:
            continue
        seen.add(source.url)
        unique.append(source)
    return unique


def _render_markdown(
    title: str,
    overview: str,
    key_points: list[str],
    sources: list[SummarySource],
) -> str:
    lines = [f"# {title}", "", overview, "", "## Key points", ""]
    lines.extend(f"- {point}" for point in key_points)
    if sources:
        lines.extend(["", "## Sources", ""])
        lines.extend(f"- [{source.title}]({source.url})" for source in sources)
    return "\n".join(lines).rstrip() + "\n"
