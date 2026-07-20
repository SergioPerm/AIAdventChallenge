from __future__ import annotations

from typing import Any
from urllib.parse import quote

import httpx

from .models import SearchResponse, SearchResult


class WikipediaSearchError(RuntimeError):
    """Raised when Wikipedia cannot provide a valid search response."""


class WikipediaSearchClient:
    def __init__(
        self,
        *,
        timeout: float = 15.0,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._timeout = timeout
        self._http_client = http_client

    async def search(self, query: str, *, limit: int, language: str) -> SearchResponse:
        endpoint = f"https://{language}.wikipedia.org/w/api.php"
        params = {
            "action": "query",
            "generator": "search",
            "gsrsearch": query,
            "gsrlimit": str(limit),
            "prop": "extracts|info",
            "exintro": "1",
            "explaintext": "1",
            "exchars": "1200",
            "inprop": "url",
            "redirects": "1",
            "format": "json",
            "formatversion": "2",
        }

        try:
            if self._http_client is not None:
                response = await self._http_client.get(endpoint, params=params)
            else:
                async with httpx.AsyncClient(
                    timeout=self._timeout,
                    headers={"User-Agent": "AIAdventMCPOrchestration/1.0"},
                ) as client:
                    response = await client.get(endpoint, params=params)
            response.raise_for_status()
            payload = response.json()
        except (httpx.HTTPError, ValueError) as error:
            raise WikipediaSearchError(f"Wikipedia search failed: {error}") from error

        try:
            raw_pages = payload.get("query", {}).get("pages", [])
            if not isinstance(raw_pages, list):
                raise TypeError("query.pages is not a list")
            pages = sorted(raw_pages, key=lambda page: page.get("index", 10**9))
            results = [self._make_result(page, language) for page in pages[:limit]]
        except (AttributeError, KeyError, TypeError) as error:
            raise WikipediaSearchError(
                "Wikipedia returned an unexpected response format."
            ) from error

        return SearchResponse(
            query=query,
            language=language,
            result_count=len(results),
            results=results,
        )

    @staticmethod
    def _make_result(page: dict[str, Any], language: str) -> SearchResult:
        title = str(page["title"]).strip()
        extract = " ".join(str(page.get("extract", "")).split())
        url = str(page.get("fullurl") or "").strip()
        if not url:
            url = f"https://{language}.wikipedia.org/wiki/{quote(title.replace(' ', '_'))}"
        return SearchResult(title=title, extract=extract, url=url)
