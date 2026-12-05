"""System liveness and health routes."""

from fastapi import APIRouter, Depends

from app.adapters.base import RobotAdapter
from app.api.dependencies import get_app_settings, get_robot_adapter
from app.config import Settings
from app.models.commands import HealthResponse


router = APIRouter(tags=["System"])


@router.get("/health", response_model=HealthResponse)
async def health_check(
    settings: Settings = Depends(get_app_settings),
    adapter: RobotAdapter = Depends(get_robot_adapter),
) -> HealthResponse:
    """Return service liveness, adapter mode, and connection readiness."""
    adapter_health = await adapter.health_check()
    auth_configured = bool(settings.api_auth_token.get_secret_value().strip())
    overall_status = "ok" if (adapter_health.connected and auth_configured) else "degraded"
    return HealthResponse(
        status=overall_status,
        app_name=settings.app_name,
        app_version=settings.app_version,
        execution_mode=adapter_health.execution_mode,
        is_simulated=adapter_health.is_simulated,
        robot_adapter=adapter_health.adapter_name,
        adapter_connected=adapter_health.connected,
        auth_configured=auth_configured,
    )
