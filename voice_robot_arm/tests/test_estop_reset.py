"""Tests for clearing a latched emergency stop in both adapter modes."""

from fastapi.testclient import TestClient
from pydantic import SecretStr

from app.config import Settings
from app.main import create_app

TEST_TOKEN = "test-only-bearer-token-value"
HEADERS = {"Authorization": f"Bearer {TEST_TOKEN}"}


def _app(robot_adapter_mode: str = "simulator") -> TestClient:
    settings = Settings(
        environment="testing",
        api_auth_token=SecretStr(TEST_TOKEN),
        robot_adapter_mode=robot_adapter_mode,
        simulator_default_delay_seconds=0.0,
    )
    return TestClient(create_app(settings))


def test_estop_reset_releases_the_latch_without_resetting_joints() -> None:
    with _app() as client:
        moved = client.post(
            "/command",
            headers=HEADERS,
            json={"command": "MOVE_LEFT", "parameters": {}, "language": "en"},
        )
        assert moved.status_code == 200
        joint_1_after_move = client.get("/robot/status", headers=HEADERS).json()[
            "joint_states"
        ][0]["position_rad"]
        assert joint_1_after_move != 0.0

        stopped = client.post("/stop", headers=HEADERS, json={"reason": "test"})
        assert stopped.status_code == 200
        assert stopped.json()["emergency_stopped"] is True

        blocked = client.post(
            "/command",
            headers=HEADERS,
            json={"command": "MOVE_LEFT", "parameters": {}, "language": "en"},
        )
        assert blocked.status_code == 409
        assert blocked.json()["error_code"] == "EMERGENCY_STOP_ACTIVE"

        cleared = client.post("/robot/estop/reset", headers=HEADERS)
        assert cleared.status_code == 200
        body = cleared.json()
        assert body["emergency_stopped"] is False
        assert body["motion_state"] == "IDLE"
        # Clearing the latch must not pretend the arm moved back.
        assert body["joint_states"][0]["position_rad"] == joint_1_after_move

        after_reset = client.post(
            "/command",
            headers=HEADERS,
            json={"command": "MOVE_LEFT", "parameters": {}, "language": "en"},
        )
        assert after_reset.status_code == 200
        assert after_reset.json()["status"] == "COMPLETED"


def test_estop_reset_requires_authentication() -> None:
    with _app() as client:
        assert client.post("/robot/estop/reset").status_code == 401


def test_simulator_full_reset_still_works_alongside_the_new_route() -> None:
    with _app() as client:
        client.post("/stop", headers=HEADERS, json={"reason": "test"})
        reset = client.post("/simulator/reset", headers=HEADERS)
        assert reset.status_code == 200
        assert reset.json()["emergency_stopped"] is False
        assert reset.json()["joint_states"][0]["position_rad"] == 0.0


def test_estop_reset_is_501_when_no_hardware_adapter_is_configured() -> None:
    with _app(robot_adapter_mode="external") as client:
        response = client.post("/robot/estop/reset", headers=HEADERS)
        assert response.status_code == 501
        assert response.json()["error_code"] == "ESTOP_RESET_UNSUPPORTED"
