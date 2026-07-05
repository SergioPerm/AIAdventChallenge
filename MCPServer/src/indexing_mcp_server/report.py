from __future__ import annotations

import json
from pathlib import Path
from typing import Any

from .evaluator import EvaluationResult
from .models import Chunk, Corpus, StrategyMetrics


def write_report(
    *,
    path: Path,
    corpus: Corpus,
    fixed: StrategyMetrics,
    structural: StrategyMetrics,
    fixed_evaluation: list[EvaluationResult],
    structural_evaluation: list[EvaluationResult],
    chunks: list[Chunk],
    embedding_model: str,
    embedding_dimension: int,
    duration_seconds: float,
    embedding_seconds: float,
) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fixed_examples = [item for item in chunks if item.strategy == "fixed"][:3]
    structural_by_source = {
        item.source: item for item in chunks if item.strategy == "structural"
    }
    lines = [
        "# Day 21: сравнение стратегий chunking",
        "",
        "## Corpus и индекс",
        "",
        f"- Corpus: `{corpus.root}`",
        f"- Документов: **{len(corpus.documents)}**",
        f"- Пропущено: **{len(corpus.skipped)}**",
        f"- Слов: **{sum(item.word_count for item in corpus.documents)}**",
        f"- Оценка страниц (250 слов/страница): **{sum(item.word_count for item in corpus.documents) / 250:.1f}**",
        f"- Embedding model: `{embedding_model}`",
        f"- Dimension: **{embedding_dimension}**",
        f"- Полное время: **{duration_seconds:.2f} s**",
        f"- Embedding time: **{embedding_seconds:.2f} s**",
        "",
        "## Сводная таблица",
        "",
        "| Метрика | Fixed | Structural |",
        "|---|---:|---:|",
        f"| Чанков | {fixed.chunk_count} | {structural.chunk_count} |",
        f"| Min слов | {fixed.min_words} | {structural.min_words} |",
        f"| Mean слов | {fixed.mean_words:.2f} | {structural.mean_words:.2f} |",
        f"| Median слов | {fixed.median_words:.2f} | {structural.median_words:.2f} |",
        f"| P95 слов | {fixed.p95_words:.2f} | {structural.p95_words:.2f} |",
        f"| Max слов | {fixed.max_words} | {structural.max_words} |",
        f"| Слов с учётом overlap | {fixed.text_words_with_overlap} | {structural.text_words_with_overlap} |",
        f"| Уникальных sections | {fixed.unique_sections} | {structural.unique_sections} |",
        f"| Recall@3 | {fixed.recall_at_3:.4f} | {structural.recall_at_3:.4f} |",
        f"| MRR | {fixed.mrr:.4f} | {structural.mrr:.4f} |",
        f"| Top-1 accuracy | {fixed.top1_accuracy:.4f} | {structural.top1_accuracy:.4f} |",
        "",
        "## Retrieval evaluation",
        "",
        "| Запрос | Ожидаемый source | Fixed top-1 | Structural top-1 |",
        "|---|---|---|---|",
    ]
    structural_lookup = {item.query: item for item in structural_evaluation}
    for fixed_result in fixed_evaluation:
        structural_result = structural_lookup.get(fixed_result.query)
        lines.append(
            "| "
            + " | ".join(
                [
                    _escape(fixed_result.query),
                    f"`{fixed_result.expected_source}`",
                    f"`{fixed_result.top_sources[0] if fixed_result.top_sources else '—'}`",
                    f"`{structural_result.top_sources[0] if structural_result and structural_result.top_sources else '—'}`",
                ]
            )
            + " |"
        )

    lines.extend(["", "## Side-by-side примеры", ""])
    for index, fixed_chunk in enumerate(fixed_examples, start=1):
        structural_chunk = structural_by_source.get(fixed_chunk.source)
        lines.extend(
            [
                f"### {index}. `{fixed_chunk.source}`",
                "",
                f"Fixed: `{fixed_chunk.chunk_id}` · section `{fixed_chunk.section}` · {fixed_chunk.word_count} слов",
                "",
                "```text",
                fixed_chunk.text[:700],
                "```",
                "",
            ]
        )
        if structural_chunk:
            lines.extend(
                [
                    f"Structural: `{structural_chunk.chunk_id}` · section `{structural_chunk.section}` · {structural_chunk.word_count} слов",
                    "",
                    "```text",
                    structural_chunk.text[:700],
                    "```",
                    "",
                ]
            )

    winner = "structural" if structural.mrr >= fixed.mrr else "fixed"
    lines.extend(
        [
            "## Вывод",
            "",
            f"На этом corpus более высокий или равный MRR показывает **{winner}**. ",
            "Fixed chunking даёт предсказуемые размеры и служит baseline. Structural chunking сохраняет границы заголовков и declarations, но создаёт менее равномерные чанки. Итоговый выбор следует делать по retrieval-метрикам и характеру документов, а не только по среднему размеру.",
            "",
        ]
    )
    if corpus.skipped:
        lines.extend(["## Пропущенные документы", ""])
        lines.extend(f"- `{item.source}` — {item.reason}" for item in corpus.skipped)
        lines.append("")
    path.write_text("\n".join(lines), encoding="utf-8")


def write_manifest(path: Path, payload: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )


def write_preview(path: Path, chunks: list[Chunk], per_strategy: int = 8) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    selected: list[Chunk] = []
    for strategy in ("fixed", "structural"):
        selected.extend([item for item in chunks if item.strategy == strategy][:per_strategy])
    with path.open("w", encoding="utf-8") as handle:
        for chunk in selected:
            handle.write(
                json.dumps(
                    {
                        "chunk_id": chunk.chunk_id,
                        "source": chunk.source,
                        "file_name": chunk.file_name,
                        "title": chunk.title,
                        "section": chunk.section,
                        "strategy": chunk.strategy,
                        "word_count": chunk.word_count,
                        "text": chunk.text,
                        "metadata": chunk.metadata,
                    },
                    ensure_ascii=False,
                    sort_keys=True,
                )
                + "\n"
            )


def _escape(value: str) -> str:
    return value.replace("|", "\\|").replace("\n", " ")

