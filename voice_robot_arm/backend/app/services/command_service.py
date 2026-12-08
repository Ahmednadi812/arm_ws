"""Command lifecycle coordinator with idempotency, timeouts, and safety checks."""

import asyncio
from collections import deque
from dataclasses import dataclass
import logging
import time
from uuid import uuid4

from app.adapters.base import RobotAdapter, RobotAdapterError
from app.models.commands import (
    CommandHistoryResponse,
    CommandRecord,
    CommandRequest,
    CommandStatus,
    StopRequest,
    StopResponse,
    SupportedLanguage,
    utc_now,
)
from app.validation.validator import CommandAllowlistValidator, CommandValidationError


logger = logging.getLogger("voice_robot_arm")


class CommandTimeoutError(Exception):
    """Raised when robot execution exceeds the configured timeout."""

    def __init__(
        self,
        command_id: str,
        timeout_seconds: float,
        stop_confirmed: bool = False,
        stop_message: str = "",
    ) -> None:
        super().__init__(
            f"Command '{command_id}' timed out after {timeout_seconds:.2f}s."
        )
        self.command_id = command_id
        self.timeout_seconds = timeout_seconds
        self.stop_confirmed = stop_confirmed
        self.stop_message = stop_message


class IdempotencyConflictError(Exception):
    """Raised when a client reuses a request_id for a different command."""

    def __init__(self, request_id: str) -> None:
        super().__init__(
            f"request_id '{request_id}' was already used for a different command."
        )
        self.request_id = request_id


@dataclass
class _CachedIdempotencyEntry:
    command_key: str
    record: CommandRecord
    expires_at: float


class CommandCoordinatorService:
    """Orchestrates command validation, execution, history, and emergency stop."""

    def __init__(
        self,
        adapter: RobotAdapter,
        validator: CommandAllowlistValidator,
        command_timeout_seconds: float = 5.0,
        idempotency_ttl_seconds: float = 300.0,
        max_history_items: int = 100,
    ) -> None:
        self._adapter = adapter
        self._validator = validator
        self._command_timeout_seconds = command_timeout_seconds
        self._idempotency_ttl_seconds = idempotency_ttl_seconds
        self._history: deque[CommandRecord] = deque(maxlen=max_history_items)
        self._by_id: dict[str, CommandRecord] = {}
        self._idempotency_cache: dict[str, _CachedIdempotencyEntry] = {}
        self._cache_lock = asyncio.Lock()

    @property
    def command_timeout_seconds(self) -> float:
        """Timeout applied to one adapter call, exposed for operators and tests."""
        return self._command_timeout_seconds

    async def get_commands_overview(self) -> CommandHistoryResponse:
        """Return provisional command catalog and recent execution history."""
        async with self._cache_lock:
            history_snapshot = list(reversed(self._history))
        return CommandHistoryResponse(
            provisional_notice=(
                "Provisional command allowlist for simulation/scaffolding only. "
                "Final command set will be confirmed by the hardware/ROS 2 team."
            ),
            supported_commands=self._validator.list_supported_commands(),
            history=history_snapshot,
        )

    async def get_command_result(self, command_id: str) -> CommandRecord | None:
        """Return a specific command record from local history or the active adapter."""
        async with self._cache_lock:
            local = self._by_id.get(command_id)
        if local is not None:
            return local
        return await self._adapter.get_command_result(command_id)

    async def submit_command(self, request: CommandRequest) -> CommandRecord:
        """Validate, deduplicate, execute, and record a robot command."""
        resolved_request_id = request.request_id or str(uuid4())
        normalized_key = f"{request.command.strip().upper()}|{sorted(request.parameters.items())}"

        if request.request_id and self._idempotency_ttl_seconds > 0:
            async with self._cache_lock:
                self._purge_expired_idempotency()
                cached = self._idempotency_cache.get(resolved_request_id)
                if cached is not None:
                    if cached.command_key != normalized_key:
                        raise IdempotencyConflictError(resolved_request_id)
                    return cached.record.model_copy(update={"duplicate_replay": True})

        command_id = f"cmd_{uuid4().hex[:12]}"

        try:
            validated = self._validator.validate(request, resolved_request_id)
        except CommandValidationError as exc:
            rejected_record = CommandRecord(
                command_id=command_id,
                request_id=resolved_request_id,
                command=request.command,
                parameters={},
                language=request.language,
                source=request.source,
                status=CommandStatus.REJECTED,
                execution_mode=self._adapter.execution_mode,
                is_simulated=self._adapter.is_simulated,
                hardware_connected=False,
                message=exc.message,
                error_code=exc.error_code,
                completed_at=utc_now(),
            )
            await self._store_record(
                rejected_record,
                idempotency_key=resolved_request_id if request.request_id else None,
                command_key=normalized_key,
            )
            logger.warning(
                "Command rejected [%s]: code=%s", command_id, exc.error_code
            )
            raise

        try:
            record = await asyncio.wait_for(
                self._adapter.send_command(command_id, validated),
                timeout=self._command_timeout_seconds,
            )
        except asyncio.TimeoutError as exc:
            # A timeout means the backend stopped waiting, not that the robot
            # stopped moving. Ask for a stop and record whether it was accepted
            # before reporting the timeout.
            stop_confirmed = False
            stop_message = "Stop request was not attempted."
            try:
                stop_response = await self._adapter.stop(
                    reason=f"Command {command_id} timed out after "
                    f"{self._command_timeout_seconds:.2f}s",
                    request_id=f"{resolved_request_id}-timeout",
                )
                stop_confirmed = True
                stop_message = stop_response.message
            except RobotAdapterError as stop_exc:
                stop_message = (
                    f"Stop request failed: {stop_exc.message} "
                    f"({stop_exc.error_code})"
                )
                logger.error(
                    "Stop after timeout failed [%s]: code=%s",
                    command_id,
                    stop_exc.error_code,
                )
            except Exception as stop_exc:  # noqa: BLE001 - never mask the timeout
                stop_message = f"Stop request failed: {type(stop_exc).__name__}"
                logger.exception("Stop after timeout raised [%s]", command_id)

            timed_out_record = CommandRecord(
                command_id=command_id,
                request_id=resolved_request_id,
                command=validated.command.value,
                parameters={},
                language=validated.language,
                source=validated.source,
                status=CommandStatus.TIMED_OUT,
                execution_mode=self._adapter.execution_mode,
                is_simulated=self._adapter.is_simulated,
                hardware_connected=False,
                message=(
                    f"Command timed out after {self._command_timeout_seconds:.2f}s. "
                    f"{stop_message}"
                ),
                error_code="COMMAND_TIMEOUT",
                completed_at=utc_now(),
            )
            await self._store_record(
                timed_out_record,
                idempotency_key=resolved_request_id if request.request_id else None,
                command_key=normalized_key,
            )
            logger.error(
                "Command timed out [%s] stop_confirmed=%s", command_id, stop_confirmed
            )
            raise CommandTimeoutError(
                command_id,
                self._command_timeout_seconds,
                stop_confirmed=stop_confirmed,
                stop_message=stop_message,
            ) from exc
        except RobotAdapterError as exc:
            failed_record = CommandRecord(
                command_id=command_id,
                request_id=resolved_request_id,
                command=validated.command.value,
                parameters={},
                language=validated.language,
                source=validated.source,
                status=CommandStatus.FAILED,
                execution_mode=self._adapter.execution_mode,
                is_simulated=self._adapter.is_simulated,
                hardware_connected=False,
                message=exc.message,
                error_code=exc.error_code,
                completed_at=utc_now(),
            )
            await self._store_record(
                failed_record,
                idempotency_key=resolved_request_id if request.request_id else None,
                command_key=normalized_key,
            )
            logger.warning(
                "Adapter error [%s]: code=%s", command_id, exc.error_code
            )
            raise

        await self._store_record(
            record,
            idempotency_key=resolved_request_id if request.request_id else None,
            command_key=normalized_key,
        )
        logger.info(
            "Command finished [%s]: cmd=%s status=%s simulated=%s",
            command_id,
            record.command,
            record.status.value,
            record.is_simulated,
        )
        return record

    async def trigger_emergency_stop(self, request: StopRequest) -> StopResponse:
        """High-priority stop path bypassing validation queues and idempotency."""
        resolved_request_id = request.request_id or str(uuid4())
        response = await self._adapter.stop(
            reason=request.reason,
            request_id=resolved_request_id,
        )
        stop_record = CommandRecord(
            command_id=f"stop_{uuid4().hex[:10]}",
            request_id=resolved_request_id,
            command="STOP",
            parameters={},
            language=SupportedLanguage.EN,
            source="manual",
            status=CommandStatus.STOPPED,
            execution_mode=response.execution_mode,
            is_simulated=response.is_simulated,
            hardware_connected=response.hardware_connected,
            message=response.message,
            completed_at=utc_now(),
        )
        await self._store_record(stop_record, idempotency_key=None, command_key="")
        logger.warning(
            "Emergency stop invoked: simulated=%s interrupted=%s",
            response.is_simulated,
            response.interrupted_command_id,
        )
        return response

    async def _store_record(
        self,
        record: CommandRecord,
        idempotency_key: str | None,
        command_key: str,
    ) -> None:
        async with self._cache_lock:
            self._history.append(record)
            self._by_id[record.command_id] = record
            if len(self._by_id) > (self._history.maxlen or 100) * 2:
                # Prune stale lookup entries no longer in bounded history
                active_ids = {item.command_id for item in self._history}
                self._by_id = {
                    k: v for k, v in self._by_id.items() if k in active_ids
                }
            if idempotency_key and self._idempotency_ttl_seconds > 0:
                self._purge_expired_idempotency()
                self._idempotency_cache[idempotency_key] = _CachedIdempotencyEntry(
                    command_key=command_key,
                    record=record,
                    expires_at=time.monotonic() + self._idempotency_ttl_seconds,
                )

    def _purge_expired_idempotency(self) -> None:
        now = time.monotonic()
        expired = [
            key
            for key, entry in self._idempotency_cache.items()
            if entry.expires_at <= now
        ]
        for key in expired:
            del self._idempotency_cache[key]
