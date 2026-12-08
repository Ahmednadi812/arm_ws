"""Tests for the hardware-mode gate that decides which adapter is active."""

from fastapi.testclient import TestClient
from pydantic import SecretStr

from app.adapters.external_adapter import ExternalRobotAdapter
from app.adapters.external_stub_adapter import ExternalRobotStubAdapter
from app.adapters.simulator_adapter import SimulatorRobotAdapter
from app.config import Settings
from app.main import build_robot_adapter, create_app, missing_hardware_settings
from app.models.commands import ExecutionMode

BRIDGE_URL = "http://bridge.test:8100"
BRIDGE_TOKEN = "bridge-token-for-tests"


def _settings(**overrides) -> Settings:
    base = {
        "environment": "testing",
        "api_auth_token": SecretStr("test-only-bearer-token-value"),
        "simulator_default_delay_seconds": 0.0,
    }
    base.update(overrides)
    return Settings(**base)


def test_simulator_is_the_default_and_ignores_the_hardware_flag() -> None:
    adapter = build_robot_adapter(_settings(robot_adapter_mode="simulator"))
    assert isinstance(adapter, SimulatorRobotAdapter)
    assert adapter.execution_mode == ExecutionMode.SIMULATION

    # Turning the hardware flag on must never select hardware without external mode.
    adapter_with_flag = build_robot_adapter(
        _settings(robot_adapter_mode="simulator", enable_hardware_mode=True)
    )
    assert isinstance(adapter_with_flag, SimulatorRobotAdapter)


def test_external_mode_without_the_flag_fails_closed() -> None:
    settings = _settings(
        robot_adapter_mode="external",
        enable_hardware_mode=False,
        external_robot_base_url=BRIDGE_URL,
        external_robot_token=SecretStr(BRIDGE_TOKEN),
    )
    assert missing_hardware_settings(settings) == ["ENABLE_HARDWARE_MODE=true"]

    adapter = build_robot_adapter(settings)
    assert isinstance(adapter, ExternalRobotStubAdapter)
    assert adapter.execution_mode == ExecutionMode.HARDWARE_UNCONFIGURED


def test_missing_bridge_url_or_token_fails_closed() -> None:
    no_url = _settings(
        robot_adapter_mode="external",
        enable_hardware_mode=True,
        external_robot_token=SecretStr(BRIDGE_TOKEN),
    )
    assert "EXTERNAL_ROBOT_BASE_URL" in missing_hardware_settings(no_url)
    assert isinstance(build_robot_adapter(no_url), ExternalRobotStubAdapter)

    no_token = _settings(
        robot_adapter_mode="external",
        enable_hardware_mode=True,
        external_robot_base_url=BRIDGE_URL,
    )
    assert "EXTERNAL_ROBOT_TOKEN" in missing_hardware_settings(no_token)
    assert isinstance(build_robot_adapter(no_token), ExternalRobotStubAdapter)


def test_fully_configured_hardware_mode_uses_the_bridge_adapter() -> None:
    adapter = build_robot_adapter(
        _settings(
            robot_adapter_mode="external",
            enable_hardware_mode=True,
            external_robot_base_url=BRIDGE_URL,
            external_robot_token=SecretStr(BRIDGE_TOKEN),
        )
    )
    assert isinstance(adapter, ExternalRobotAdapter)
    assert adapter.is_simulated is False
    assert adapter.execution_mode == ExecutionMode.HARDWARE


def test_hardware_mode_gets_a_longer_command_timeout() -> None:
    """Real motion outlives the 5 s simulator default, so the hardware mode uses its own."""
    hardware_settings = _settings(
        robot_adapter_mode="external",
        enable_hardware_mode=True,
        external_robot_base_url=BRIDGE_URL,
        external_robot_token=SecretStr(BRIDGE_TOKEN),
        hardware_command_timeout_seconds=25.0,
    )
    hardware_app = create_app(hardware_settings)
    assert hardware_app.state.command_service.command_timeout_seconds == 25.0

    simulator_settings = _settings(command_timeout_seconds=2.0)
    simulator_app = create_app(simulator_settings)
    assert simulator_app.state.command_service.command_timeout_seconds == 2.0



def test_unconfigured_hardware_mode_names_what_is_missing_over_http() -> None:
    settings = _settings(robot_adapter_mode="external", enable_hardware_mode=False)
    headers = {"Authorization": "Bearer test-only-bearer-token-value"}

    with TestClient(create_app(settings)) as client:
        health = client.get("/health")
        assert health.json()["execution_mode"] == "HARDWARE_UNCONFIGURED"
        assert health.json()["is_simulated"] is False

        command = client.post(
            "/command",
            headers=headers,
            json={"command": "MOVE_LEFT", "parameters": {}, "language": "en"},
        )
        assert command.status_code == 503
        assert command.json()["error_code"] == "HARDWARE_ADAPTER_NOT_CONFIGURED"
        assert "ENABLE_HARDWARE_MODE" in command.json()["message"]

        simulator_route = client.get("/simulator/state", headers=headers)
        assert simulator_route.status_code == 404
