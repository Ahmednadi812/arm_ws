"""Tests for health endpoint, fail-closed auth, and Bearer token verification."""

from fastapi.testclient import TestClient
from pydantic import SecretStr

from app.config import Settings
from app.main import create_app


def test_health_reports_simulation_mode(client: TestClient) -> None:
    response = client.get("/health")
    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "ok"
    assert body["execution_mode"] == "SIMULATION"
    assert body["is_simulated"] is True
    assert body["adapter_connected"] is True
    assert body["auth_configured"] is True


def test_protected_endpoints_reject_missing_and_invalid_tokens(client: TestClient) -> None:
    for path in ("/robot/status", "/commands"):
        missing = client.get(path)
        assert missing.status_code == 401
        assert missing.json()["error_code"] == "MISSING_AUTH_TOKEN"

        invalid = client.get(path, headers={"Authorization": "Bearer wrong-token"})
        assert invalid.status_code == 401
        assert invalid.json()["error_code"] == "INVALID_AUTH_TOKEN"


def test_fail_closed_when_api_token_is_empty() -> None:
    settings = Settings(
        environment="testing",
        api_auth_token=SecretStr(""),
        robot_adapter_mode="simulator",
        simulator_default_delay_seconds=0.0,
    )
    app = create_app(settings)
    with TestClient(app) as unconfigured_client:
        health = unconfigured_client.get("/health")
        assert health.status_code == 200
        assert health.json()["status"] == "degraded"
        assert health.json()["auth_configured"] is False

        status_resp = unconfigured_client.get(
            "/robot/status", headers={"Authorization": "Bearer anything"}
        )
        assert status_resp.status_code == 503
        assert status_resp.json()["error_code"] == "AUTH_NOT_CONFIGURED"
