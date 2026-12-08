"""Application settings loaded from environment variables and optional .env file."""

from functools import lru_cache
from pathlib import Path
from typing import Literal

from pydantic import Field, SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


WORKSPACE_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_ENV_FILE = WORKSPACE_ROOT / ".env"


class Settings(BaseSettings):
    """Typed backend configuration without hardcoded production secrets."""

    model_config = SettingsConfigDict(
        env_file=str(DEFAULT_ENV_FILE),
        env_file_encoding="utf-8",
        extra="ignore",
        case_sensitive=False,
    )

    app_name: str = Field(default="VoiceRobotArm Backend")
    app_version: str = Field(default="0.1.0")
    environment: Literal["development", "testing", "production"] = Field(
        default="development"
    )

    host: str = Field(default="127.0.0.1")
    port: int = Field(default=8000, ge=1, le=65535)

    # Fail-closed auth: must be explicitly supplied via environment/.env
    api_auth_token: SecretStr = Field(default=SecretStr(""))

    robot_adapter_mode: Literal["simulator", "external"] = Field(default="simulator")
    enable_hardware_mode: bool = Field(default=False)

    command_timeout_seconds: float = Field(default=5.0, gt=0.0, le=60.0)
    hardware_command_timeout_seconds: float = Field(default=20.0, gt=0.0, le=600.0)
    idempotency_ttl_seconds: float = Field(default=300.0, ge=0.0, le=86400.0)
    max_history_items: int = Field(default=100, ge=1, le=1000)

    simulator_default_delay_seconds: float = Field(default=0.05, ge=0.0, le=30.0)

    external_robot_base_url: str = Field(default="")
    external_robot_token: SecretStr = Field(default=SecretStr(""))
    external_robot_timeout_seconds: float = Field(default=5.0, gt=0.0, le=60.0)

    cors_allowed_origins: list[str] = Field(
        default_factory=lambda: [
            "http://localhost",
            "http://127.0.0.1",
        ]
    )


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    """Return cached runtime settings instance."""
    return Settings()
