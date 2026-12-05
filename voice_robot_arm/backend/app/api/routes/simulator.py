"""Simulator-only fault injection and reset endpoints.

These routes are mounted ONLY when ROBOT_ADAPTER_MODE=simulator and are
explicitly isolated from real hardware integration.
"""

from fastapi import APIRouter, Depends, HTTPException, status

from app.adapters.base import RobotAdapter
from app.adapters.simulator_adapter import SimulatorRobotAdapter
from app.api.dependencies import get_robot_adapter, require_api_auth
from app.models.commands import RobotStatusResponse, SimulatorFaultUpdateRequest


router = APIRouter(
    prefix="/simulator",
    tags=["Simulator Controls"],
    dependencies=[Depends(require_api_auth)],
)


def _require_simulator(
    adapter: RobotAdapter = Depends(get_robot_adapter),
) -> SimulatorRobotAdapter:
    if not isinstance(adapter, SimulatorRobotAdapter):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={
                "error_code": "SIMULATOR_DISABLED",
                "message": "Simulator controls are unavailable outside simulator mode.",
            },
        )
    return adapter


@router.get("/state", response_model=RobotStatusResponse)
async def get_simulator_state(
    adapter: SimulatorRobotAdapter = Depends(_require_simulator),
) -> RobotStatusResponse:
    """Inspect detailed simulator state."""
    return await adapter.get_status()


@router.post("/fault", response_model=RobotStatusResponse)
async def configure_simulator_faults(
    payload: SimulatorFaultUpdateRequest,
    adapter: SimulatorRobotAdapter = Depends(_require_simulator),
) -> RobotStatusResponse:
    """Inject simulated disconnect, delay, or execution failure for testing."""
    return await adapter.simulator.update_faults(payload)


@router.post("/reset", response_model=RobotStatusResponse)
async def reset_simulator(
    adapter: SimulatorRobotAdapter = Depends(_require_simulator),
) -> RobotStatusResponse:
    """Reset simulator state, clear fault flags, and release simulated E-Stop."""
    return await adapter.simulator.reset()
