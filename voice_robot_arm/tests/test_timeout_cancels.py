"""Tests that a command timeout stops the robot instead of only giving up."""

import asyncio

import pytest
from fastapi.testclient import TestClient
from pydantic import SecretStr

from app.adapters.base import AdapterHealth, RobotAdapter, RobotAdapterError
from app.config import Settings
from app.main import create_app
from app.models.commands import (
    CommandRecord,
    CommandRequest,
    CommandStatus,
    ExecutionMode,
    RobotStatusResponse,
    StopResponse,
    ValidatedCommand,
    utc_now,
)
from app.services.command_service import CommandCoordinatorService, CommandTimeoutError
from app.validation.validator import CommandAllowlistValidator

TEST_TOKEN = "test-only-bearer-token-value"


class _SlowAdapter(RobotAdapter):
    """Adapter that never finishes in time, and records the stop it is sent."""

    def __init__(self, stop_raises: bool = False) -> None:
        self.stop_calls: list[str] = []
        self._stop_raises = stop_raises

    @property
    def adapter_name(self) -> str:
        return "slow_test_adapter"

    @property
    def execution_mode(self) -> ExecutionMode:
        return ExecutionMode.HARDWARE

    @property
    def is_simulated(self) -> bool:
        return False

    async def health_check(self) -> AdapterHealth:
        return AdapterHealth(
            adapter_name=self.adapter_name,
            execution_mode=self.execution_mode,
            is_simulated=False,
            connected=True,
        )

    async def get_status(self) -> RobotStatusResponse:
        return RobotStatusResponse(
            execution_mode=self.execution_mode,
            is_simulated=False,
            hardware_connected=True,
            adapter_name=self.adapter_name,
            connected=True,
            motion_state="IDLE",
            gripper_state="UNKNOWN",
            emergency_stopped=False,
        )

    async def send_command(
        self, command_id: str, command: ValidatedCommand
    ) -> CommandRecord:
        await asyncio.sleep(5.0)
        raise AssertionError("should have timed out")

    async def stop(self, reason: str, request_id: str) -> StopResponse:
        self.stop_calls.append(reason)
        if self._stop_raises:
            raise RobotAdapterError("ROBOT_DISCONNECTED", "bridge went away", 503)
        return StopResponse(
            status=CommandStatus.STOPPED,
            execution_mode=self.execution_mode,
            is_simulated=False,
            hardware_connected=True,
            emergency_stopped=True,
            message="Stop accepted by the bridge.",
            request_id=request_id,
        )

    async def get_command_result(self, command_id: str) -> CommandRecord | None:
        return None


def _service(adapter: RobotAdapter) -> CommandCoordinatorService:
    return CommandCoordinatorService(
        adapter=adapter,
        validator=CommandAllowlistValidator(),
        command_timeout_seconds=0.05,
    )


def _request() -> CommandRequest:
    return CommandRequest(
        command="MOVE_LEFT", parameters={}, language="en", request_id="req-timeout"
    )


def test_timeout_sends_one_stop_and_reports_it_confirmed() -> None:
    adapter = _SlowAdapter()

    async def _run() -> None:
        with pytest.raises(CommandTimeoutError) as excinfo:
            await _service(adapter).submit_command(_request())
        error = excinfo.value
        assert error.stop_confirmed is True
        assert "Stop accepted by the bridge." in error.stop_message

    asyncio.run(_run())
    assert len(adapter.stop_calls) == 1
    assert "timed out" in adapter.stop_calls[0]


def test_timeout_still_reports_when_the_stop_fails() -> None:
    adapter = _SlowAdapter(stop_raises=True)

    async def _run() -> None:
        with pytest.raises(CommandTimeoutError) as excinfo:
            await _service(adapter).submit_command(_request())
        error = excinfo.value
        assert error.stop_confirmed is False
        assert "ROBOT_DISCONNECTED" in error.stop_message

    asyncio.run(_run())
    assert len(adapter.stop_calls) == 1


def test_timeout_over_http_reports_the_stop_in_the_error_body() -> None:
    settings = Settings(
        environment="testing",
        api_auth_token=SecretStr(TEST_TOKEN),
        robot_adapter_mode="simulator",
        command_timeout_seconds=0.05,
        simulator_default_delay_seconds=0.3,
    )
    with TestClient(create_app(settings)) as client:
        response = client.post(
            "/command",
            headers={"Authorization": f"Bearer {TEST_TOKEN}"},
            json={"command": "MOVE_UP", "parameters": {}, "language": "en"},
        )
        assert response.status_code == 504
        body = response.json()
        assert body["error_code"] == "COMMAND_TIMEOUT"
        assert body["details"]["stop_confirmed"] is True
        assert body["details"]["command_id"]
