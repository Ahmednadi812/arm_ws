"""Modular RobotAdapter boundary separating the backend from hardware/ROS 2."""

from abc import ABC, abstractmethod
from dataclasses import dataclass

from app.models.commands import (
    CommandRecord,
    ExecutionMode,
    RobotStatusResponse,
    StopResponse,
    ValidatedCommand,
)


class RobotAdapterError(Exception):
    """Base error raised by a robot adapter."""

    def __init__(
        self,
        error_code: str,
        message: str,
        status_code: int = 502,
        details: dict | None = None,
    ):
        super().__init__(message)
        self.error_code = error_code
        self.message = message
        self.status_code = status_code
        self.details = details or {}


class RobotDisconnectedError(RobotAdapterError):
    """Raised when the robot or simulator is disconnected."""

    def __init__(self, message: str = "Robot connection is currently unavailable."):
        super().__init__(
            error_code="ROBOT_DISCONNECTED",
            message=message,
            status_code=503,
        )


class EmergencyStopActiveError(RobotAdapterError):
    """Raised when a motion command is attempted while E-Stop is latched."""

    def __init__(
        self,
        message: str = "Emergency stop is active; clear E-Stop before issuing motion commands.",
    ):
        super().__init__(
            error_code="EMERGENCY_STOP_ACTIVE",
            message=message,
            status_code=409,
        )


class AdapterNotConfiguredError(RobotAdapterError):
    """Raised when the external real-robot adapter has not been specified yet."""

    def __init__(
        self,
        message: str = (
            "External robot adapter is not configured. Waiting for robot team API "
            "specifications documented in docs/INTEGRATION_REQUIREMENTS.md."
        ),
    ):
        super().__init__(
            error_code="HARDWARE_ADAPTER_NOT_CONFIGURED",
            message=message,
            status_code=503,
        )


class EstopResetUnsupportedError(RobotAdapterError):
    """Raised when an adapter cannot clear a latched emergency stop."""

    def __init__(
        self,
        message: str = (
            "This adapter cannot clear a latched emergency stop. Clear it on the "
            "robot side, then refresh status."
        ),
    ):
        super().__init__(
            error_code="ESTOP_RESET_UNSUPPORTED",
            message=message,
            status_code=501,
        )


@dataclass(frozen=True)
class AdapterHealth:
    """Health summary reported by an adapter implementation."""

    adapter_name: str
    execution_mode: ExecutionMode
    is_simulated: bool
    connected: bool


class RobotAdapter(ABC):
    """Replaceable contract between FastAPI backend and robot execution layer."""

    @property
    @abstractmethod
    def adapter_name(self) -> str:
        """Human-readable adapter identifier."""

    @property
    @abstractmethod
    def execution_mode(self) -> ExecutionMode:
        """Return whether this adapter is simulated or external hardware."""

    @property
    @abstractmethod
    def is_simulated(self) -> bool:
        """Explicit boolean so simulated results are never confused with hardware."""

    @abstractmethod
    async def health_check(self) -> AdapterHealth:
        """Check adapter readiness without mutating robot state."""

    @abstractmethod
    async def get_status(self) -> RobotStatusResponse:
        """Return current robot or simulator status."""

    @abstractmethod
    async def send_command(
        self, command_id: str, command: ValidatedCommand
    ) -> CommandRecord:
        """Execute a strictly validated command and return its execution record."""

    @abstractmethod
    async def stop(self, reason: str, request_id: str) -> StopResponse:
        """Trigger high-priority stop immediately."""

    async def clear_estop(self) -> RobotStatusResponse:
        """Clear a latched emergency stop and return fresh status.

        Concrete on purpose: an adapter that cannot clear a stop (the unconfigured
        stub) keeps working and answers 501, while the simulator and the ROS 2
        bridge override it with a real implementation.
        """
        raise EstopResetUnsupportedError()

    @abstractmethod
    async def get_command_result(self, command_id: str) -> CommandRecord | None:
        """Look up a previously submitted command execution result by ID."""
