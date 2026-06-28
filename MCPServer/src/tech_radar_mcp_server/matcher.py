from __future__ import annotations

import re


def normalize_topic(topic: str) -> str:
    return " ".join(topic.strip().lower().split())


def match_topics(title: str | None, topics: list[str]) -> list[str]:
    if not title:
        return []

    normalized_title = " ".join(title.lower().split())
    matches: list[str] = []
    for raw_topic in topics:
        topic = normalize_topic(raw_topic)
        if not topic:
            continue
        if " " in topic:
            matched = topic in normalized_title
        else:
            matched = re.search(rf"(?<!\w){re.escape(topic)}(?!\w)", normalized_title) is not None
        if matched and topic not in matches:
            matches.append(topic)
    return matches
