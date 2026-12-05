"""Authenticated WebSocket endpoint streaming live robot/simulator state."""

import asyncio
import hmac
import logging

from fastapi import APIRouter, WebSocket, WebSocketDisconnect, status

from app.adapters.base import RobotAdapter
from app.adapters.simulator_adapter import SimulatorRobotAdapter
from app.config import Settings


logger = logging.getLogger("voice_robot_arm")
router = APIRouter(tags=["WebSocket"])


def _extract_ws_token(websocket: WebSocket) -> tuple[str | None, str | None]:
    """Extract Bearer token from Authorization header or Sec-WebSocket-Protocol."""
    auth_header = websocket.headers.get("authorization")
    if auth_header and auth_header.lower().startswith("bearer "):
        return auth_header[7:].strip(), None

    protocols = websocket.headers.get("sec-websocket-protocol")
    if protocols:
        parts = [p.strip() for p in protocols.split(",") if p.strip()]
        # Support subprotocol pair: ["bearer", "<token>"] or "bearer.<token>"
        if len(parts) >= 2 and parts[0].lower() == "bearer":
            return parts[1], "bearer"
        for p in parts:
            if p.startswith("bearer."):
                return p[7:], p
    return None, None


@router.websocket("/ws/simulator")
async def simulator_state_stream(websocket: WebSocket) -> None:
    """Stream real-time simulator status and joint state snapshots."""
    settings: Settings = websocket.app.state.settings
    adapter: RobotAdapter = websocket.app.state.robot_adapter

    expected_token = settings.api_auth_token.get_secret_value().strip()
    if not expected_token:
        await websocket.close(
            code=status.WS_1008_POLICY_VIOLATION,
            reason="AUTH_NOT_CONFIGURED",
        )
        return

    provided_token, accepted_subprotocol = _extract_ws_token(websocket)
    if not provided_token or not hmac.compare_digest(
        provided_token.encode("utf-8"), expected_token.encode("utf-8")
    ):
        await websocket.close(
            code=status.WS_1008_POLICY_VIOLATION,
            reason="INVALID_AUTH_TOKEN",
        )
        return

    await websocket.accept(subprotocol=accepted_subprotocol)
    logger.info("WebSocket client connected to /ws/simulator")

    initial_status = await adapter.get_status()
    await websocket.send_json(
        {"type": "state_snapshot", "data": initial_status.model_dump(mode="json")}
    )

    queue: asyncio.Queue[dict] | None = None
    if isinstance(adapter, SimulatorRobotAdapter):
        queue = adapter.simulator.subscribe()

    async def _forward_updates() -> None:
        if queue is None:
            while True:
                await asyncio.sleep(15.0)
                await websocket.send_json({"type": "heartbeat"})
        while True:
            try:
                event = await asyncio.wait_for(queue.get(), timeout=15.0)
                await websocket.send_json(event)
            except asyncio.TimeoutError:
                await websocket.send_json({"type": "heartbeat"})

    async def _receive_client() -> None:
        while True:
            msg = await websocket.receive_json()
            if isinstance(msg, dict) and msg.get("type") == "ping":
                await websocket.send_json({"type": "pong"})

    sender_task = asyncio.create_task(_forward_updates())
    receiver_task = asyncio.create_task(_receive_client())
    try:
        done, pending = await asyncio.wait(
            {sender_task, receiver_task},
            return_when=asyncio.FIRST_COMPLETED,
        )
        for task in pending:
            task.cancel()
        for task in done:
            exc = task.exception()
            if exc and not isinstance(exc, WebSocketDisconnect):
                logger.debug("WebSocket stream ended: %s", type(exc).__name__)
    except WebSocketDisconnect:
        pass
    finally:
        for task in (sender_task, receiver_task):
            if not task.done():
                task.cancel()
        if queue is not None and isinstance(adapter, SimulatorRobotAdapter):
            adapter.simulator.unsubscribe(queue)
        logger.info("WebSocket client disconnected from /ws/simulator")
