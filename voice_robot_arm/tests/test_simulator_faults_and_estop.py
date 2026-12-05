"""Tests for simulator faults, disconnects, timeouts, and emergency stop."""

import asyncio

from fastapi.testclient import TestClient
import httpx
from pydantic import SecretStr

from app.config import Settings
from app.main import create_app


def test_simulator_disconnect_and_failure_modes(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    fault_resp = client.post(
        "/simulator/fault",
        headers=auth_headers,
        json={"connected": False},
    )
    assert fault_resp.status_code == 200
    assert fault_resp.json()["connected"] is False
    assert fault_resp.json()["motion_state"] == "DISCONNECTED"

    cmd_while_disconnected = client.post(
        "/command",
        headers=auth_headers,
        json={"command": "MOVE_LEFT", "parameters": {}, "language": "en"},
    )
    assert cmd_while_disconnected.status_code == 503
    assert cmd_while_disconnected.json()["error_code"] == "ROBOT_DISCONNECTED"

    # Reconnect and inject single-command execution failure
    client.post(
        "/simulator/fault",
        headers=auth_headers,
        json={"connected": True, "fail_next_command": True},
    )
    failed_cmd = client.post(
        "/command",
        headers=auth_headers,
        json={"command": "OPEN_GRIPPER", "parameters": {}, "language": "en"},
    )
    assert failed_cmd.status_code == 200
    assert failed_cmd.json()["status"] == "FAILED"
    assert failed_cmd.json()["error_code"] == "SIMULATED_EXECUTION_FAILURE"

    # Subsequent command succeeds once transient failure is consumed
    recovered = client.post(
        "/command",
        headers=auth_headers,
        json={"command": "OPEN_GRIPPER", "parameters": {}, "language": "en"},
    )
    assert recovered.status_code == 200
    assert recovered.json()["status"] == "COMPLETED"


def test_command_timeout_handling(auth_headers: dict[str, str]) -> None:
    settings = Settings(
        environment="testing",
        api_auth_token=SecretStr("test-only-bearer-token-value"),
        robot_adapter_mode="simulator",
        command_timeout_seconds=0.05,
        simulator_default_delay_seconds=0.3,
    )
    app = create_app(settings)
    with TestClient(app) as timeout_client:
        resp = timeout_client.post(
            "/command",
            headers=auth_headers,
            json={"command": "MOVE_UP", "parameters": {}, "language": "en"},
        )
        assert resp.status_code == 504
        assert resp.json()["error_code"] == "COMMAND_TIMEOUT"


def test_emergency_stop_latch_and_reset(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    stop_resp = client.post(
        "/stop",
        headers=auth_headers,
        json={"reason": "Safety test"},
    )
    assert stop_resp.status_code == 200
    stop_body = stop_resp.json()
    assert stop_body["status"] == "STOPPED"
    assert stop_body["emergency_stopped"] is True
    assert stop_body["is_simulated"] is True
    assert stop_body["physical_estop_verified"] is False

    blocked = client.post(
        "/command",
        headers=auth_headers,
        json={"command": "MOVE_LEFT", "parameters": {}, "language": "en"},
    )
    assert blocked.status_code == 409
    assert blocked.json()["error_code"] == "EMERGENCY_STOP_ACTIVE"

    reset_resp = client.post("/simulator/reset", headers=auth_headers)
    assert reset_resp.status_code == 200
    assert reset_resp.json()["emergency_stopped"] is False

    after_reset = client.post(
        "/command",
        headers=auth_headers,
        json={"command": "MOVE_LEFT", "parameters": {}, "language": "en"},
    )
    assert after_reset.status_code == 200
    assert after_reset.json()["status"] == "COMPLETED"


def test_emergency_stop_preempts_inflight_simulated_command(
    auth_headers: dict[str, str],
) -> None:
    async def _run_preemption() -> None:
        settings = Settings(
            environment="testing",
            api_auth_token=SecretStr("test-only-bearer-token-value"),
            robot_adapter_mode="simulator",
            command_timeout_seconds=5.0,
            simulator_default_delay_seconds=1.5,
        )
        app = create_app(settings)
        transport = httpx.ASGITransport(app=app)
        async with httpx.AsyncClient(
            transport=transport, base_url="http://testserver"
        ) as async_client:
            move_task = asyncio.create_task(
                async_client.post(
                    "/command",
                    headers=auth_headers,
                    json={"command": "MOVE_LEFT", "parameters": {}, "language": "en"},
                )
            )
            # Deterministically wait until the simulator enters EXECUTING state
            for _ in range(100):
                status_poll = await async_client.get("/robot/status", headers=auth_headers)
                if status_poll.json()["motion_state"] == "EXECUTING":
                    break
                await asyncio.sleep(0.01)
            else:
                raise AssertionError("Simulator did not enter EXECUTING state in time.")

            stop_resp = await async_client.post(
                "/stop",
                headers=auth_headers,
                json={"reason": "Preempt active motion"},
            )
            assert stop_resp.status_code == 200
            assert stop_resp.json()["status"] == "STOPPED"
            assert stop_resp.json()["interrupted_command_id"] is not None

            move_resp = await asyncio.wait_for(move_task, timeout=1.0)
            assert move_resp.status_code == 200
            assert move_resp.json()["status"] == "STOPPED"
            assert move_resp.json()["error_code"] == "INTERRUPTED_BY_STOP"

            status_resp = await async_client.get("/robot/status", headers=auth_headers)
            assert status_resp.json()["simulated_pose"]["x"] == 0.0

    asyncio.run(_run_preemption())
