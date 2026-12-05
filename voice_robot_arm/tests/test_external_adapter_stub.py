"""Tests verifying strict separation of external hardware adapter stub."""

from fastapi.testclient import TestClient
from pydantic import SecretStr

from app.config import Settings
from app.main import create_app


def test_external_mode_does_not_expose_simulator_and_fails_safely() -> None:
    token = "test-external-token"
    settings = Settings(
        environment="testing",
        api_auth_token=SecretStr(token),
        robot_adapter_mode="external",
    )
    app = create_app(settings)
    headers = {"Authorization": f"Bearer {token}"}

    with TestClient(app) as client:
        health = client.get("/health")
        assert health.status_code == 200
        assert health.json()["execution_mode"] == "HARDWARE_UNCONFIGURED"
        assert health.json()["is_simulated"] is False

        status_resp = client.get("/robot/status", headers=headers)
        assert status_resp.status_code == 200
        assert status_resp.json()["hardware_connected"] is False
        assert status_resp.json()["motion_state"] == "DISCONNECTED"

        sim_route = client.get("/simulator/state", headers=headers)
        assert sim_route.status_code == 404

        cmd_resp = client.post(
            "/command",
            headers=headers,
            json={"command": "MOVE_LEFT", "parameters": {}, "language": "en"},
        )
        assert cmd_resp.status_code == 503
        assert cmd_resp.json()["error_code"] == "HARDWARE_ADAPTER_NOT_CONFIGURED"

        stop_resp = client.post("/stop", headers=headers)
        assert stop_resp.status_code == 503
        assert stop_resp.json()["error_code"] == "HARDWARE_ADAPTER_NOT_CONFIGURED"
