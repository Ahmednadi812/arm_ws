"""Structured command, status, and error schemas."""

from datetime import datetime, timezone
from enum import Enum
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field


def utc_now() -> datetime:
    """Return timezone-aware UTC timestamp."""
    return datetime.now(timezone.utc)


class ProvisionalCommandName(str, Enum):
    """Provisional command allowlist for Phase 3 simulation and API scaffolding.

    NOTE: This list is strictly provisional until the hardware/ROS 2 team
    confirms supported robot operations.
    """

    MOVE_LEFT = "MOVE_LEFT"
    MOVE_RIGHT = "MOVE_RIGHT"
    MOVE_UP = "MOVE_UP"
    MOVE_DOWN = "MOVE_DOWN"
    MOVE_FORWARD = "MOVE_FORWARD"
    MOVE_BACKWARD = "MOVE_BACKWARD"
    OPEN_GRIPPER = "OPEN_GRIPPER"
    CLOSE_GRIPPER = "CLOSE_GRIPPER"
    HOME = "HOME"
    WAKE_UP = "WAKE_UP"
    PICK_OBJECT = "PICK_OBJECT"
    PLACE_OBJECT = "PLACE_OBJECT"
    SLEEP = "SLEEP"
    STOP = "STOP"


class SupportedLanguage(str, Enum):
    """Supported application UI/command languages."""

    EN = "en"
    AR = "ar"


class ExecutionMode(str, Enum):
    """Explicitly separates simulated runs from real hardware integration."""

    SIMULATION = "SIMULATION"
    HARDWARE_UNCONFIGURED = "HARDWARE_UNCONFIGURED"
    HARDWARE = "HARDWARE"


class CommandStatus(str, Enum):
    """Lifecycle states of a robot command."""

    ACCEPTED = "ACCEPTED"
    EXECUTING = "EXECUTING"
    COMPLETED = "COMPLETED"
    REJECTED = "REJECTED"
    STOPPED = "STOPPED"
    FAILED = "FAILED"
    TIMED_OUT = "TIMED_OUT"


class RobotMotionState(str, Enum):
    """High-level logical state of the robot or simulator."""

    IDLE = "IDLE"
    EXECUTING = "EXECUTING"
    STOPPED = "STOPPED"
    ERROR = "ERROR"
    DISCONNECTED = "DISCONNECTED"


class GripperState(str, Enum):
    """Abstract logical gripper state."""

    OPEN = "OPEN"
    CLOSED = "CLOSED"
    UNKNOWN = "UNKNOWN"


class CommandRequest(BaseModel):
    """Incoming structured command request."""

    model_config = ConfigDict(extra="forbid")

    command: str = Field(
        ...,
        min_length=1,
        max_length=64,
        description="Command identifier to validate against the strict allowlist.",
    )
    parameters: dict[str, Any] = Field(
        default_factory=dict,
        description="Optional command parameters (must match allowlisted schema; currently empty).",
    )
    language: SupportedLanguage = Field(
        default=SupportedLanguage.EN,
        description="Originating language tag ('en' or 'ar').",
    )
    request_id: str | None = Field(
        default=None,
        min_length=1,
        max_length=64,
        description="Client-generated idempotency key to prevent duplicate execution.",
    )
    source: Literal["manual", "ui", "voice", "voice_placeholder"] = Field(
        default="manual",
        description="Origin of the command request.",
    )


class ValidatedCommand(BaseModel):
    """Normalized, allowlist-verified command ready for adapter dispatch."""

    model_config = ConfigDict(extra="forbid")

    command: ProvisionalCommandName
    parameters: dict[str, Any] = Field(default_factory=dict)
    language: SupportedLanguage
    request_id: str
    source: Literal["manual", "ui", "voice", "voice_placeholder"]


class StopRequest(BaseModel):
    """Incoming emergency-stop request."""

    model_config = ConfigDict(extra="forbid")

    reason: str = Field(
        default="Operator emergency stop",
        min_length=1,
        max_length=200,
    )
    request_id: str | None = Field(
        default=None,
        min_length=1,
        max_length=64,
    )


class CommandDescriptor(BaseModel):
    """Metadata describing an allowlisted provisional command."""

    command: ProvisionalCommandName
    description_en: str
    description_ar: str
    allowed_parameters: list[str] = Field(default_factory=list)
    provisional: bool = True


class SimulatedWorkspacePose(BaseModel):
    """Abstract normalized simulator pose (NOT real hardware joint angles)."""

    x: float = Field(ge=-1.0, le=1.0)
    y: float = Field(ge=-1.0, le=1.0)
    z: float = Field(ge=-1.0, le=1.0)
    note: str = "Abstract simulated workspace coordinates (not real robot kinematics)"


class JointStateInfo(BaseModel):
    """Simulated joint state matching verified URDF joint names and limits."""

    name: str
    position_rad: float
    min_rad: float
    max_rad: float
    axis: str
    mimic_of: str | None = None


class RobotStatusResponse(BaseModel):
    """Current robot or simulator status returned by GET /robot/status."""

    execution_mode: ExecutionMode
    is_simulated: bool
    hardware_connected: bool
    adapter_name: str
    connected: bool
    motion_state: RobotMotionState
    gripper_state: GripperState
    emergency_stopped: bool
    physical_estop_verified: bool = False
    active_command_id: str | None = None
    last_command: str | None = None
    simulated_pose: SimulatedWorkspacePose | None = None
    joint_states: list[JointStateInfo] = Field(default_factory=list)
    model_notice: str = ""
    warnings: list[str] = Field(default_factory=list)
    timestamp: datetime = Field(default_factory=utc_now)


class CommandRecord(BaseModel):
    """Stored and returned record for a single command execution attempt."""

    command_id: str
    request_id: str
    command: str
    parameters: dict[str, Any] = Field(default_factory=dict)
    language: SupportedLanguage
    source: str
    status: CommandStatus
    execution_mode: ExecutionMode
    is_simulated: bool
    hardware_connected: bool
    message: str
    error_code: str | None = None
    duplicate_replay: bool = False
    created_at: datetime = Field(default_factory=utc_now)
    completed_at: datetime | None = None


class CommandHistoryResponse(BaseModel):
    """Response for GET /commands returning provisional catalog and history."""

    provisional_notice: str
    supported_commands: list[CommandDescriptor]
    history: list[CommandRecord]


class StopResponse(BaseModel):
    """Response for POST /stop emergency stop."""

    status: CommandStatus
    execution_mode: ExecutionMode
    is_simulated: bool
    hardware_connected: bool
    emergency_stopped: bool
    physical_estop_verified: bool = False
    interrupted_command_id: str | None = None
    message: str
    request_id: str
    timestamp: datetime = Field(default_factory=utc_now)


class HealthResponse(BaseModel):
    """Response for GET /health liveness check."""

    status: Literal["ok", "degraded"]
    app_name: str
    app_version: str
    execution_mode: ExecutionMode
    is_simulated: bool
    robot_adapter: str
    adapter_connected: bool
    auth_configured: bool
    timestamp: datetime = Field(default_factory=utc_now)


class SimulatorFaultUpdateRequest(BaseModel):
    """Configuration update for simulator fault and delay injection."""

    model_config = ConfigDict(extra="forbid")

    connected: bool | None = None
    simulated_delay_seconds: float | None = Field(default=None, ge=0.0, le=30.0)
    fail_next_command: bool | None = None
    always_fail: bool | None = None


class ErrorResponse(BaseModel):
    """Uniform structured JSON error payload."""

    error_code: str
    message: str
    details: dict[str, Any] = Field(default_factory=dict)
    execution_mode: ExecutionMode
    is_simulated: bool
    request_id: str | None = None
    timestamp: datetime = Field(default_factory=utc_now)


class InterpretationStatus(str, Enum):
    """Outcome of deterministic bilingual command interpretation."""

    VALID = "VALID"
    AMBIGUOUS = "AMBIGUOUS"
    UNSUPPORTED = "UNSUPPORTED"
    UNRECOGNIZED = "UNRECOGNIZED"


class InterpretRequest(BaseModel):
    """Transcript interpretation request (does NOT execute robot actions)."""

    model_config = ConfigDict(extra="forbid")

    transcript: str = Field(
        ...,
        max_length=300,
        description="Recognized or typed natural-language phrase.",
    )
    language: SupportedLanguage = Field(
        default=SupportedLanguage.EN,
        description="Selected speech recognition language ('en' or 'ar').",
    )


class InterpretResponse(BaseModel):
    """Structured interpretation result paired with backend allowlist validation."""

    interpretation_status: InterpretationStatus
    transcript: str
    normalized_transcript: str
    language: SupportedLanguage
    command: ProvisionalCommandName | None = None
    parameters: dict[str, Any] = Field(default_factory=dict)
    backend_validated: bool = False
    explanation: str
    candidates: list[ProvisionalCommandName] = Field(default_factory=list)
    execution_mode: ExecutionMode
    is_simulated: bool
    timestamp: datetime = Field(default_factory=utc_now)


class CommandValidationResponse(BaseModel):
    """Non-executing dry-run validation response from CommandAllowlistValidator."""

    valid: bool
    command: ProvisionalCommandName
    parameters: dict[str, Any] = Field(default_factory=dict)
    language: SupportedLanguage
    execution_mode: ExecutionMode
    is_simulated: bool
    message: str
    timestamp: datetime = Field(default_factory=utc_now)
