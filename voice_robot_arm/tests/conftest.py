"""Shared pytest fixtures for VoiceRobotArm backend tests."""

import sys
from pathlib import Path

from fastapi.testclient import TestClient
from pydantic import SecretStr
import pytest

BACKEND_DIR = Path(__file__).resolve().parents[1] / "backend"
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.config import Settings
from app.main import create_app


TEST_TOKEN = "test-only-bearer-token-value"


@pytest.fixture
def sim_settings() -> Settings:
    """Return isolated Settings configured for lightweight simulator mode."""
    return Settings(
        environment="testing",
        api_auth_token=SecretStr(TEST_TOKEN),
        robot_adapter_mode="simulator",
        command_timeout_seconds=2.0,
        simulator_default_delay_seconds=0.0,
    )


@pytest.fixture
def client(sim_settings: Settings) -> TestClient:
    """FastAPI TestClient backed by LightweightRobotSimulator."""
    app = create_app(sim_settings)
    with TestClient(app) as test_client:
        yield test_client


@pytest.fixture
def auth_headers() -> dict[str, str]:
    """Authorization header matching sim_settings token."""
    return {"Authorization": f"Bearer {TEST_TOKEN}"}
