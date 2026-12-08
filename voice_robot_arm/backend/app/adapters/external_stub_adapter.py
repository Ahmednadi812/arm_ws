"""Placeholder adapter for future integration with the hardware/ROS 2 team.

This module intentionally does NOT contain ROS 2, MoveIt 2, Arduino serial,
or assumed external endpoint code. It remains a clean placeholder until the
robot team provides the official API specification.
"""

from app.adapters.base import AdapterHealth, AdapterNotConfiguredError, RobotAdapter
from app.models.commands import (
    CommandRecord,
    ExecutionMode,
    GripperState,
    RobotMotionState,
    RobotStatusResponse,
    StopResponse,
    ValidatedCommand,
)


class ExternalRobotStubAdapter(RobotAdapter):
    """Unconfigured placeholder implementing the RobotAdapter contract."""

    def __init__(self, base_url: str = "", missing: list[str] | None = None) -> None:
        self._base_url = base_url.strip()
        self._missing = list(missing or [])

    def _configuration_message(self) -> str:
        base = (
            "External robot adapter is not configured. Waiting for robot team API "
            "specifications documented in docs/INTEGRATION_REQUIREMENTS.md."
        )
        if self._missing:
            return (
                f"Hardware mode is not fully configured; missing: "
                f"{', '.join(self._missing)}. {base}"
            )
        return base

    @property
    def adapter_name(self) -> str:
        return "external_robot_stub"

    @property
    def execution_mode(self) -> ExecutionMode:
        return ExecutionMode.HARDWARE_UNCONFIGURED

    @property
    def is_simulated(self) -> bool:
        return False

    async def health_check(self) -> AdapterHealth:
        return AdapterHealth(
            adapter_name=self.adapter_name,
            execution_mode=self.execution_mode,
            is_simulated=False,
            connected=False,
        )

    async def get_status(self) -> RobotStatusResponse:
        return RobotStatusResponse(
            execution_mode=self.execution_mode,
            is_simulated=False,
            hardware_connected=False,
            adapter_name=self.adapter_name,
            connected=False,
            motion_state=RobotMotionState.DISCONNECTED,
            gripper_state=GripperState.UNKNOWN,
            emergency_stopped=False,
            physical_estop_verified=False,
            warnings=[
                "Real robot integration is not yet configured.",
                *(
                    [f"Missing configuration: {', '.join(self._missing)}."]
                    if self._missing
                    else []
                ),
                "Pending API specification from the hardware/ROS 2 team (see docs/INTEGRATION_REQUIREMENTS.md).",
            ],
        )

    async def send_command(
        self, command_id: str, command: ValidatedCommand
    ) -> CommandRecord:
        raise AdapterNotConfiguredError(self._configuration_message())

    async def stop(self, reason: str, request_id: str) -> StopResponse:
        raise AdapterNotConfiguredError(
            self._configuration_message()
            + " External robot E-Stop endpoint is not configured; physical hardware "
            "stop cannot be triggered or verified until hardware team integration "
            "is complete."
        )

    async def get_command_result(self, command_id: str) -> CommandRecord | None:
        return None
