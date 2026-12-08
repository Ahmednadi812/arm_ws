"""RobotAdapter implementation delegating to LightweightRobotSimulator."""

from app.adapters.base import AdapterHealth, RobotAdapter
from app.models.commands import (
    CommandRecord,
    ExecutionMode,
    RobotStatusResponse,
    StopResponse,
    ValidatedCommand,
)
from simulator.engine import LightweightRobotSimulator


class SimulatorRobotAdapter(RobotAdapter):
    """Bridges the backend RobotAdapter contract to the local simulator."""

    def __init__(self, simulator: LightweightRobotSimulator) -> None:
        self._simulator = simulator

    @property
    def simulator(self) -> LightweightRobotSimulator:
        """Expose underlying simulator only for dedicated simulation dev routes."""
        return self._simulator

    @property
    def adapter_name(self) -> str:
        return "lightweight_python_simulator"

    @property
    def execution_mode(self) -> ExecutionMode:
        return ExecutionMode.SIMULATION

    @property
    def is_simulated(self) -> bool:
        return True

    async def health_check(self) -> AdapterHealth:
        status = await self._simulator.get_status()
        return AdapterHealth(
            adapter_name=self.adapter_name,
            execution_mode=self.execution_mode,
            is_simulated=True,
            connected=status.connected,
        )

    async def get_status(self) -> RobotStatusResponse:
        return await self._simulator.get_status()

    async def send_command(
        self, command_id: str, command: ValidatedCommand
    ) -> CommandRecord:
        return await self._simulator.execute_command(command_id, command)

    async def stop(self, reason: str, request_id: str) -> StopResponse:
        return await self._simulator.emergency_stop(reason=reason, request_id=request_id)

    async def get_command_result(self, command_id: str) -> CommandRecord | None:
        return await self._simulator.get_command_result(command_id)

    async def clear_estop(self) -> RobotStatusResponse:
        return await self._simulator.clear_estop()
