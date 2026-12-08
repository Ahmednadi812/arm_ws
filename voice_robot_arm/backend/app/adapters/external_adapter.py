"""HTTP bridge adapter for a real ROS 2 robot.

This replaces `ExternalRobotStubAdapter` once a bridge is running on the ROS 2
host. It contains no ROS 2 code: it only speaks the authenticated HTTP contract
documented in `docs/BRIDGE_API.md`.

Nothing here is allowed to fall back to the simulator. If the bridge is
unreachable or misconfigured, the adapter fails closed with a structured error.
"""

import logging
from typing import Any

import httpx

from app.adapters.base import (
    AdapterHealth,
    EmergencyStopActiveError,
    RobotAdapter,
    RobotAdapterError,
    RobotDisconnectedError,
)
from app.models.commands import (
    CommandRecord,
    CommandStatus,
    ExecutionMode,
    GripperState,
    JointStateInfo,
    RobotMotionState,
    RobotStatusResponse,
    StopResponse,
    SupportedLanguage,
    ValidatedCommand,
    utc_now,
)

logger = logging.getLogger("voice_robot_arm")

BRIDGE_ADAPTER_NAME = "external_ros2_bridge"

_TERMINAL_STATUSES = frozenset(
    {
        CommandStatus.COMPLETED,
        CommandStatus.REJECTED,
        CommandStatus.STOPPED,
        CommandStatus.FAILED,
        CommandStatus.TIMED_OUT,
    }
)


def _coerce_enum(value: Any, enum_cls, default):
    """Return `enum_cls(value)` or `default` when the bridge sends junk."""
    if value is None:
        return default
    try:
        return enum_cls(value)
    except ValueError:
        logger.warning("Bridge sent unknown %s value: %r", enum_cls.__name__, value)
        return default


class ExternalRobotAdapter(RobotAdapter):
    """RobotAdapter backed by the authenticated ROS 2 bridge over HTTP."""

    def __init__(
        self,
        base_url: str,
        token: str,
        timeout_seconds: float = 5.0,
        transport: httpx.AsyncBaseTransport | None = None,
    ) -> None:
        self._base_url = base_url.strip().rstrip("/")
        self._token = token.strip()
        self._timeout_seconds = timeout_seconds
        self._client = httpx.AsyncClient(
            base_url=self._base_url,
            timeout=timeout_seconds,
            headers={
                "Authorization": f"Bearer {self._token}",
                "Accept": "application/json",
            },
            transport=transport,
        )

    # ------------------------------------------------------------------ meta

    @property
    def adapter_name(self) -> str:
        return BRIDGE_ADAPTER_NAME

    @property
    def execution_mode(self) -> ExecutionMode:
        return ExecutionMode.HARDWARE

    @property
    def is_simulated(self) -> bool:
        return False

    async def aclose(self) -> None:
        """Close the underlying HTTP client (called on app shutdown)."""
        await self._client.aclose()

    # ------------------------------------------------------------- transport

    async def _request_json(
        self,
        method: str,
        path: str,
        json_body: dict[str, Any] | None = None,
        allow_404: bool = False,
    ) -> dict[str, Any] | None:
        try:
            response = await self._client.request(method, path, json=json_body)
        except httpx.RequestError as exc:
            # Every transport failure counts, including a base URL with an
            # unusable scheme, so a misconfigured bridge is a 503 rather than
            # an unhandled 500.
            raise RobotDisconnectedError(
                f"ROS 2 bridge at {self._base_url} is unreachable ({type(exc).__name__})."
            ) from exc

        if allow_404 and response.status_code == 404:
            return None

        if response.status_code >= 400:
            raise self._error_from_response(response)

        if not response.content:
            return {}
        try:
            payload = response.json()
        except ValueError:
            return {}
        return payload if isinstance(payload, dict) else {}

    def _error_from_response(self, response: httpx.Response) -> RobotAdapterError:
        payload: dict[str, Any] = {}
        try:
            body = response.json()
            if isinstance(body, dict):
                payload = body
        except ValueError:
            pass

        # The bridge may spell the code `error_code` or `code`, and a plain
        # FastAPI error body puts the text in `detail` instead of `message`.
        raw_code = payload.get("error_code") or payload.get("code")
        code = str(raw_code).strip().upper() if raw_code else None
        raw_message = payload.get("message") or payload.get("detail")
        message = (
            raw_message
            if isinstance(raw_message, str) and raw_message.strip()
            else f"Bridge returned HTTP {response.status_code}."
        )
        details = payload.get("details")
        if not isinstance(details, dict):
            details = {}

        # A latched stop is 409 with an E-stop code in this contract, but 423
        # Locked is the more natural status and is accepted as well.
        if response.status_code == 423 or code in {
            "EMERGENCY_STOP_ACTIVE",
            "ESTOP_ACTIVE",
        }:
            return EmergencyStopActiveError(message)
        if response.status_code == 503:
            if code and code != "ROBOT_DISCONNECTED":
                return RobotAdapterError(code, message, 503, details)
            return RobotDisconnectedError(message)
        if response.status_code == 504:
            return RobotAdapterError(code or "BRIDGE_TIMEOUT", message, 504, details)
        if response.status_code == 409:
            return RobotAdapterError(code or "ROBOT_BUSY", message, 409, details)
        if response.status_code in (401, 403):
            return RobotAdapterError(
                code or "BRIDGE_AUTH_FAILED",
                f"Bridge rejected the backend credentials: {message}",
                502,
                details,
            )
        return RobotAdapterError(code or "BRIDGE_ERROR", message, 502, details)

    # -------------------------------------------------------------- payloads

    @staticmethod
    def _joint_states(payload: dict[str, Any]) -> list[JointStateInfo]:
        joints: list[JointStateInfo] = []
        for item in payload.get("joint_states") or []:
            if not isinstance(item, dict):
                continue
            try:
                joints.append(
                    JointStateInfo(
                        name=str(item["name"]),
                        position_rad=float(item["position_rad"]),
                        min_rad=float(item["min_rad"]),
                        max_rad=float(item["max_rad"]),
                        axis=str(item.get("axis", "Z")),
                        mimic_of=item.get("mimic_of"),
                    )
                )
            except (KeyError, TypeError, ValueError):
                logger.warning("Bridge sent an unusable joint entry; skipped.")
        return joints

    def _status_from_payload(self, payload: dict[str, Any]) -> RobotStatusResponse:
        return RobotStatusResponse(
            execution_mode=ExecutionMode.HARDWARE,
            is_simulated=False,
            hardware_connected=bool(payload.get("hardware_connected", False)),
            adapter_name=self.adapter_name,
            connected=bool(payload.get("connected", True)),
            motion_state=_coerce_enum(
                payload.get("motion_state"),
                RobotMotionState,
                RobotMotionState.DISCONNECTED,
            ),
            gripper_state=_coerce_enum(
                payload.get("gripper_state"),
                GripperState,
                GripperState.UNKNOWN,
            ),
            emergency_stopped=bool(payload.get("emergency_stopped", False)),
            physical_estop_verified=bool(payload.get("physical_estop_verified", False)),
            active_command_id=payload.get("active_command_id"),
            last_command=payload.get("last_command"),
            simulated_pose=None,
            joint_states=self._joint_states(payload),
            model_notice=str(
                payload.get("model_notice", "Live telemetry from the ROS 2 bridge.")
            ),
            warnings=[str(item) for item in payload.get("warnings") or []],
        )

    def _record_from_payload(
        self,
        payload: dict[str, Any],
        command_id: str,
        command: ValidatedCommand,
    ) -> CommandRecord:
        status = _coerce_enum(
            payload.get("status"), CommandStatus, CommandStatus.FAILED
        )
        return CommandRecord(
            command_id=str(payload.get("command_id") or command_id),
            request_id=str(payload.get("request_id") or command.request_id),
            command=str(payload.get("command") or command.command.value),
            parameters=command.parameters,
            language=command.language,
            source=command.source,
            status=status,
            execution_mode=ExecutionMode.HARDWARE,
            is_simulated=False,
            hardware_connected=bool(payload.get("hardware_connected", True)),
            message=str(payload.get("message") or ""),
            error_code=payload.get("error_code"),
            completed_at=utc_now() if status in _TERMINAL_STATUSES else None,
        )

    # ------------------------------------------------------------- contract

    async def health_check(self) -> AdapterHealth:
        try:
            payload = await self._request_json("GET", "/health") or {}
        except RobotAdapterError:
            return AdapterHealth(
                adapter_name=self.adapter_name,
                execution_mode=ExecutionMode.HARDWARE,
                is_simulated=False,
                connected=False,
            )
        return AdapterHealth(
            adapter_name=self.adapter_name,
            execution_mode=ExecutionMode.HARDWARE,
            is_simulated=False,
            connected=bool(payload.get("connected", True)),
        )

    async def get_status(self) -> RobotStatusResponse:
        payload = await self._request_json("GET", "/status") or {}
        return self._status_from_payload(payload)

    async def send_command(
        self, command_id: str, command: ValidatedCommand
    ) -> CommandRecord:
        payload = await self._request_json(
            "POST",
            "/command",
            {
                "command_id": command_id,
                "request_id": command.request_id,
                "command": command.command.value,
                "parameters": command.parameters,
                "language": command.language.value,
                "source": command.source,
            },
        ) or {}
        return self._record_from_payload(payload, command_id, command)

    async def stop(self, reason: str, request_id: str) -> StopResponse:
        payload = await self._request_json(
            "POST",
            "/stop",
            {"reason": reason, "request_id": request_id},
        ) or {}
        return StopResponse(
            status=_coerce_enum(
                payload.get("status"), CommandStatus, CommandStatus.STOPPED
            ),
            execution_mode=ExecutionMode.HARDWARE,
            is_simulated=False,
            hardware_connected=bool(payload.get("hardware_connected", True)),
            emergency_stopped=bool(payload.get("emergency_stopped", True)),
            physical_estop_verified=bool(payload.get("physical_estop_verified", False)),
            interrupted_command_id=payload.get("interrupted_command_id"),
            message=str(payload.get("message") or "Bridge acknowledged the stop."),
            request_id=str(payload.get("request_id") or request_id),
        )

    async def clear_estop(self) -> RobotStatusResponse:
        payload = await self._request_json("POST", "/estop/reset", {}) or {}
        return self._status_from_payload(payload)

    async def get_command_result(self, command_id: str) -> CommandRecord | None:
        payload = await self._request_json(
            "GET", f"/commands/{command_id}", allow_404=True
        )
        if not payload:
            return None
        status = _coerce_enum(
            payload.get("status"), CommandStatus, CommandStatus.FAILED
        )
        return CommandRecord(
            command_id=str(payload.get("command_id") or command_id),
            request_id=str(payload.get("request_id") or ""),
            command=str(payload.get("command") or ""),
            parameters={},
            language=_coerce_enum(
                payload.get("language"), SupportedLanguage, SupportedLanguage.EN
            ),
            source=str(payload.get("source") or "manual"),
            status=status,
            execution_mode=ExecutionMode.HARDWARE,
            is_simulated=False,
            hardware_connected=bool(payload.get("hardware_connected", True)),
            message=str(payload.get("message") or ""),
            error_code=payload.get("error_code"),
            completed_at=utc_now() if status in _TERMINAL_STATUSES else None,
        )
