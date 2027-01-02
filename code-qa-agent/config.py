from typing import Literal

from pydantic import BaseModel, ConfigDict
from pydantic_settings import BaseSettings


class McpServerSettings(BaseModel):
    model_config = ConfigDict(extra="forbid")

    type: Literal["remote"] = "remote"
    url: str
    headers: dict[str, str] | None = None
    allowed_tools: list[str] | None = None


class Settings(BaseSettings):
    llm_provider: str = "openai"
    llm_model: str = "gpt-4o"
    llm_api_key: str = ""
    llm_base_url: str | None = None
    backup_llm_provider: str = ""
    backup_llm_model: str = ""
    backup_llm_api_key: str = ""
    backup_llm_base_url: str | None = None
    workspace_path: str = "/workspace"
    system_prompt_path: str = "system_prompt.md"
    max_search_results: int = 50
    max_file_lines: int = 300
    max_tool_result_chars: int = 500000
    auth_users: dict[str, str] = {}
    max_iterations: int = 200
    mcp_servers: dict[str, McpServerSettings] = {}

    db_host: str = "localhost"
    db_port: int = 5432
    db_name: str = "code_qa_agent"
    db_user: str = "code_qa_agent"
    db_password: str = "code_qa_agent"

    @property
    def has_backup_llm(self) -> bool:
        return bool(self.backup_llm_model)

    @property
    def database_url(self) -> str:
        return (
            f"postgresql+asyncpg://{self.db_user}:{self.db_password}"
            f"@{self.db_host}:{self.db_port}/{self.db_name}"
        )

    @property
    def database_sync_url(self) -> str:  # pragma: no cover
        return (
            f"postgresql+psycopg2://{self.db_user}:{self.db_password}"
            f"@{self.db_host}:{self.db_port}/{self.db_name}"
        )

    # extra="ignore": .env 中还存在 CHAINLIT_AUTH_SECRET 等非 CQA_ 前缀的配置
    model_config = {"env_prefix": "CQA_", "env_file": ".env", "extra": "ignore"}


settings = Settings()
