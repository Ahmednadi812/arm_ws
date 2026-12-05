"""Static Three.js 3D visualizer page endpoint."""

from pathlib import Path

from fastapi import APIRouter
from fastapi.responses import FileResponse


router = APIRouter(tags=["Visualizer"])
_VIEWER_INDEX = (
    Path(__file__).resolve().parents[2] / "static" / "sim_viewer" / "index.html"
)


@router.get("/visualizer", include_in_schema=False)
async def get_sim_visualizer() -> FileResponse:
    """Serve the locally hosted Three.js 3D robot visualizer."""
    return FileResponse(_VIEWER_INDEX, media_type="text/html")
