from tech_radar_mcp_server.matcher import match_topics


def test_match_topics_normalizes_phrases_and_uses_word_boundaries() -> None:
    assert match_topics(
        "SwiftUI and MCP for building AI agents",
        ["swift", "swiftui", "MCP", "ai agent"],
    ) == ["swiftui", "mcp", "ai agent"]

    assert match_topics("A swiftbank product launch", ["swift"]) == []
    assert match_topics(None, ["swift"]) == []
