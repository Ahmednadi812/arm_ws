"""Tests for the ROS 2 bridge adapter, against a mocked bridge."""

import asyncio
import json

import httpx
import pytest
from fastapi.testclient import TestClient
from pydantic import SecretStr

from app.adapters.base import (
    EmergencyStopActiveError,
    RobotAdapterError,
    RobotDisconnectedError,
)
from app.adapters.external_adapter import ExternalRobotAdapter
from app.config import Settings
from app.main import create_app
from app.models.commands import (
    CommandStatus,
    ExecutionMode,
    GripperState,
    ProvisionalCommandName,
    RobotMotionState,
    SupportedLanguage,
    ValidatedCommand,
)

BASE_URL = "http://bridge.test:8100"
TOKEN = "bridge-token-for-tests"


def _validated(command: ProvisionalCommandName = ProvisionalCommandName.MOVE_LEFT) -> ValidatedCommand:
    return ValidatedCommand(
        command=command,
        parameters={},
        language=SupportedLanguage.EN,
        request_id="req-1",
        source="voice",
    )


def _status_payload() -> dict:
    return {
        "connected": True,
        "hardware_connected": True,
        "motion_state": "IDLE",
        "gripper_state": "OPEN",
        "emergency_stopped": False,
        "physical_estop_verified": True,
        "joint_states": [
            {
                "name": "joint_1",
                "position_rad": 0.35,
                "min_rad": -1.5708,
                "max_rad": 1.5708,
                "axis": "Z",
            },
            {
                "name": "joint_5",
                "position_rad": 1.05,
                "min_rad": 0.0,
                "max_rad": 1.5708,
                "axis": "Z",
                "mimic_of": "joint_4",
            },
            {"name": "joint_2"},
        ],
    }


def _adapter(handler) -> ExternalRobotAdapter:
    return ExternalRobotAdapter(
        BASE_URL,
        TOKEN,
        timeout_seconds=2.0,
        transport=httpx.MockTransport(handler),
    )


def test_status_is_reported_as_real_hardware_and_skips_bad_joints() -> None:
    seen: dict[str, str] = {}

    def handler(request: httpx.Request) -> httpx.Response:
        seen["auth"] = request.headers.get("authorization", "")
        seen["path"] = request.url.path
        return httpx.Response(200, json=_status_payload())

    async def _run() -> None:
        adapter = _adapter(handler)
        try:
            status = await adapter.get_status()
        finally:
            await adapter.aclose()

        assert status.execution_mode == ExecutionMode.HARDWARE
        assert status.is_simulated is False
        assert status.hardware_connected is True
        assert status.motion_state == RobotMotionState.IDLE
        assert status.gripper_state == GripperState.OPEN
        assert status.physical_estop_verified is True
        assert [joint.name for joint in status.joint_states] == ["joint_1", "joint_5"]
        assert status.joint_states[1].mimic_of == "joint_4"

    asyncio.run(_run())
    assert seen["auth"] == f"Bearer {TOKEN}"
    assert seen["path"] == "/status"


def test_send_command_maps_bridge_result_to_command_record() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        body = json.loads(request.read().decode())
        assert body["command"] == "MOVE_LEFT"
        assert body["command_id"] == "cmd_test"
        assert body["parameters"] == {}
        return httpx.Response(
            200,
            json={
                "command_id": "cmd_test",
                "request_id": "req-1",
                "command": "MOVE_LEFT",
                "status": "COMPLETED",
                "hardware_connected": True,
                "message": "Trajectory executed.",
            },
        )

    async def _run() -> None:
        adapter = _adapter(handler)
        try:
            record = await adapter.send_command("cmd_test", _validated())
        finally:
            await adapter.aclose()

        assert record.status == CommandStatus.COMPLETED
        assert record.execution_mode == ExecutionMode.HARDWARE
        assert record.is_simulated is False
        assert record.hardware_connected is True
        assert record.completed_at is not None

    asyncio.run(_run())


@pytest.mark.parametrize(
    ("status_code", "payload", "expected"),
    [
        (409, {"error_code": "ROBOT_BUSY", "message": "busy"}, RobotAdapterError),
        (503, {"error_code": "ROBOT_DISCONNECTED", "message": "down"}, RobotDisconnectedError),
        (502, {"error_code": "BRIDGE_ERROR", "message": "boom"}, RobotAdapterError),
    ],
)
def test_bridge_errors_map_to_adapter_errors(status_code, payload, expected) -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(status_code, json=payload)

    async def _run() -> None:
        adapter = _adapter(handler)
        try:
            with pytest.raises(expected) as excinfo:
                await adapter.send_command("cmd_test", _validated())
        finally:
            await adapter.aclose()
        assert excinfo.value.error_code == payload["error_code"]

    asyncio.run(_run())


def test_latched_stop_maps_to_emergency_stop_active() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(
            409,
            json={
                "error_code": "EMERGENCY_STOP_ACTIVE",
                "message": "E-stop is latched.",
            },
        )

    async def _run() -> None:
        adapter = _adapter(handler)
        try:
            with pytest.raises(EmergencyStopActiveError):
                await adapter.send_command("cmd_test", _validated())
        finally:
            await adapter.aclose()

    asyncio.run(_run())


def test_unreachable_bridge_reports_disconnected() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("connection refused", request=request)

    async def _run() -> None:
        adapter = _adapter(handler)
        try:
            with pytest.raises(RobotDisconnectedError):
                await adapter.get_status()
            health = await adapter.health_check()
        finally:
            await adapter.aclose()
        assert health.connected is False

    asyncio.run(_run())


def test_stop_and_clear_estop_round_trip() -> None:
    calls: list[str] = []

    def handler(request: httpx.Request) -> httpx.Response:
        calls.append(request.url.path)
        if request.url.path == "/stop":
            return httpx.Response(
                200,
                json={
                    "status": "STOPPED",
                    "hardware_connected": True,
                    "emergency_stopped": True,
                    "physical_estop_verified": True,
                    "interrupted_command_id": "cmd_test",
                    "message": "Stop latched.",
                    "request_id": "req-9",
                },
            )
        payload = _status_payload()
        payload["emergency_stopped"] = False
        return httpx.Response(200, json=payload)

    async def _run() -> None:
        adapter = _adapter(handler)
        try:
            stop = await adapter.stop(reason="test", request_id="req-9")
            status = await adapter.clear_estop()
        finally:
            await adapter.aclose()

        assert stop.status == CommandStatus.STOPPED
        assert stop.emergency_stopped is True
        assert stop.execution_mode == ExecutionMode.HARDWARE
        assert status.emergency_stopped is False

    asyncio.run(_run())
    assert calls == ["/stop", "/estop/reset"]


def test_unknown_command_result_returns_none() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(
            404, json={"error_code": "COMMAND_NOT_FOUND", "message": "no such command"}
        )

    async def _run() -> None:
        adapter = _adapter(handler)
        try:
            assert await adapter.get_command_result("cmd_missing") is None
        finally:
            await adapter.aclose()

    asyncio.run(_run())


def test_bridge_auth_failure_is_reported_as_a_credential_problem() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(401, json={"error_code": "BRIDGE_AUTH_FAILED"})

    async def _run() -> None:
        adapter = _adapter(handler)
        try:
            with pytest.raises(RobotAdapterError) as excinfo:
                await adapter.get_status()
        finally:
            await adapter.aclose()
        assert excinfo.value.error_code == "BRIDGE_AUTH_FAILED"
        assert excinfo.value.status_code == 502

    asyncio.run(_run())


def test_bare_404_from_the_bridge_means_no_result() -> None:
    """A plain FastAPI 404 carries no error_code; it still means "not found"."""

    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(404, json={"detail": "Not Found"})

    async def _run() -> None:
        adapter = _adapter(handler)
        try:
            assert await adapter.get_command_result("cmd_missing") is None
        finally:
            await adapter.aclose()

    asyncio.run(_run())


def test_error_detail_is_used_as_the_message() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(502, json={"detail": "controller manager is down"})

    async def _run() -> None:
        adapter = _adapter(handler)
        try:
            with pytest.raises(RobotAdapterError) as excinfo:
                await adapter.get_status()
        finally:
            await adapter.aclose()
        assert "controller manager is down" in excinfo.value.message

    asyncio.run(_run())


@pytest.mark.parametrize(
    ("status_code", "payload"),
    [
        (423, {"error_code": "ESTOP_ACTIVE", "message": "latched"}),
        (423, {"detail": "locked out"}),
        (409, {"code": "EMERGENCY_STOP_ACTIVE", "message": "latched"}),
    ],
)
def test_latched_stop_variants_map_to_emergency_stop_active(
    status_code: int, payload: dict
) -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(status_code, json=payload)

    async def _run() -> None:
        adapter = _adapter(handler)
        try:
            with pytest.raises(EmergencyStopActiveError) as excinfo:
                await adapter.send_command("cmd_test", _validated())
        finally:
            await adapter.aclose()
        assert excinfo.value.status_code == 409

    asyncio.run(_run())


def test_unusable_base_url_reports_disconnected_instead_of_crashing() -> None:
    async def _run() -> None:
        adapter = ExternalRobotAdapter("ftp://bridge.test", TOKEN, timeout_seconds=2.0)
        try:
            with pytest.raises(RobotDisconnectedError):
                await adapter.get_status()
        finally:
            await adapter.aclose()

    asyncio.run(_run())


def test_app_serves_bridge_status_through_the_robot_route(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    seen: list[str] = []

    def handler(request: httpx.Request) -> httpx.Response:
        seen.append(request.headers.get("Authorization", ""))
        return httpx.Response(200, json=_status_payload())

    original_client = httpx.AsyncClient

    class MockedAsyncClient(original_client):  # type: ignore[misc, valid-type]
        def __init__(self, *args, **kwargs) -> None:
            kwargs["transport"] = httpx.MockTransport(handler)
            super().__init__(*args, **kwargs)

    monkeypatch.setattr(httpx, "AsyncClient", MockedAsyncClient)

    settings = Settings(
        environment="testing",
        api_auth_token=SecretStr("test-only-bearer-token-value"),
        robot_adapter_mode="external",
        enable_hardware_mode=True,
        external_robot_base_url=BASE_URL,
        external_robot_token=SecretStr(TOKEN),
    )
    headers = {"Authorization": "Bearer test-only-bearer-token-value"}

    with TestClient(create_app(settings)) as client:
        response = client.get("/robot/status", headers=headers)
        assert response.status_code == 200
        body = response.json()
        assert body["execution_mode"] == "HARDWARE"
        assert body["is_simulated"] is False
        assert body["hardware_connected"] is True
        assert [joint["name"] for joint in body["joint_states"]] == [
            "joint_1",
            "joint_5",
        ]

    assert seen == [f"Bearer {TOKEN}"]
