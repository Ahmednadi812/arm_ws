"""Static Three.js 3D visualizer and Web Control & Voice UI endpoints."""

from pathlib import Path

from fastapi import APIRouter
from fastapi.responses import FileResponse


router = APIRouter(tags=["Visualizer"])
_VIEWER_INDEX = (
    Path(__file__).resolve().parents[2] / "static" / "sim_viewer" / "index.html"
)
_CONTROL_APP_INDEX = (
    Path(__file__).resolve().parents[2] / "static" / "control_app" / "index.html"
)


@router.get("/visualizer", include_in_schema=False)
async def get_sim_visualizer() -> FileResponse:
    """Serve the locally hosted Three.js 3D robot visualizer."""
    return FileResponse(_VIEWER_INDEX, media_type="text/html")


@router.get("/app", include_in_schema=False)
async def get_control_app() -> FileResponse:
    """Serve the bilingual Web Control & Voice UI for operating the robot."""
    return FileResponse(_CONTROL_APP_INDEX, media_type="text/html")
