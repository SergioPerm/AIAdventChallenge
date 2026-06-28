from pydantic import BaseModel, ConfigDict, Field


class RepositorySummary(BaseModel):
    """Structured GitHub repository data returned by the MCP tool."""

    model_config = ConfigDict(extra="forbid")

    full_name: str = Field(description="Repository name in owner/repository form")
    description: str | None = Field(description="Repository description")
    html_url: str = Field(description="Public GitHub URL")
    stars: int = Field(ge=0, description="Number of stargazers")
    forks: int = Field(ge=0, description="Number of forks")
    open_issues: int = Field(ge=0, description="Number of open issues and pull requests")
    primary_language: str | None = Field(description="Primary programming language")
    default_branch: str = Field(description="Default Git branch")
    license: str | None = Field(description="SPDX license identifier when available")
    is_archived: bool = Field(description="Whether the repository is archived")
    updated_at: str = Field(description="Last GitHub update time in ISO-8601 format")

