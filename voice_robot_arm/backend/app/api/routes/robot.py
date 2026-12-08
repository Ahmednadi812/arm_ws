"""Authenticated robot command, status, and emergency-stop endpoints."""

from fastapi import APIRouter, Depends, HTTPException, status

from app.adapters.base import RobotAdapter
from app.api.dependencies import (
    get_command_interpreter,
    get_command_service,
    get_command_validator,
    get_robot_adapter,
    require_api_auth,
)
from app.models.commands import (
    CommandHistoryResponse,
    CommandRecord,
    CommandRequest,
    CommandValidationResponse,
    InterpretationStatus,
    InterpretRequest,
    InterpretResponse,
    RobotStatusResponse,
    StopRequest,
    StopResponse,
)
from app.nlu.interpreter import BilingualCommandInterpreter
from app.services.command_service import CommandCoordinatorService
from app.validation.validator import CommandAllowlistValidator


router = APIRouter(
    tags=["Robot Control"],
    dependencies=[Depends(require_api_auth)],
)


@router.get("/robot/status", response_model=RobotStatusResponse)
async def get_robot_status(
    adapter: RobotAdapter = Depends(get_robot_adapter),
) -> RobotStatusResponse:
    """Return live robot or simulator status."""
    return await adapter.get_status()


@router.post("/robot/estop/reset", response_model=RobotStatusResponse)
async def clear_emergency_stop(
    adapter: RobotAdapter = Depends(get_robot_adapter),
) -> RobotStatusResponse:
    """Clear a latched emergency stop in either mode and return fresh status.

    `/simulator/reset` stays as the simulator-only full reset; this route is the
    one the app uses, because it also exists when a real robot is attached.
    """
    return await adapter.clear_estop()


@router.get("/commands", response_model=CommandHistoryResponse)
async def list_commands(
    service: CommandCoordinatorService = Depends(get_command_service),
) -> CommandHistoryResponse:
    """List provisional allowlisted commands and recent execution history."""
    return await service.get_commands_overview()


@router.get("/commands/{command_id}", response_model=CommandRecord)
async def get_command_result(
    command_id: str,
    service: CommandCoordinatorService = Depends(get_command_service),
) -> CommandRecord:
    """Retrieve execution outcome for a specific command ID."""
    record = await service.get_command_result(command_id)
    if record is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail={
                "error_code": "COMMAND_NOT_FOUND",
                "message": f"No command found with id '{command_id}'.",
            },
        )
    return record


@router.post("/command/interpret", response_model=InterpretResponse)
async def interpret_voice_command(
    payload: InterpretRequest,
    adapter: RobotAdapter = Depends(get_robot_adapter),
    interpreter: BilingualCommandInterpreter = Depends(get_command_interpreter),
    validator: CommandAllowlistValidator = Depends(get_command_validator),
) -> InterpretResponse:
    """Interpret a natural-language phrase and validate it without executing."""
    outcome = interpreter.interpret(payload.transcript, payload.language)
    backend_validated = False

    if outcome.status == InterpretationStatus.VALID and outcome.command is not None:
        validator.validate(
            CommandRequest(
                command=outcome.command.value,
                parameters={},
                language=payload.language,
                source="voice_placeholder",
            ),
            resolved_request_id="interpret-preview",
        )
        backend_validated = True

    return InterpretResponse(
        interpretation_status=outcome.status,
        transcript=payload.transcript,
        normalized_transcript=outcome.normalized_transcript,
        language=payload.language,
        command=outcome.command,
        parameters={},
        backend_validated=backend_validated,
        explanation=outcome.explanation,
        candidates=list(outcome.candidates),
        execution_mode=adapter.execution_mode,
        is_simulated=adapter.is_simulated,
    )


@router.post("/command/validate", response_model=CommandValidationResponse)
async def validate_command_only(
    payload: CommandRequest,
    adapter: RobotAdapter = Depends(get_robot_adapter),
    validator: CommandAllowlistValidator = Depends(get_command_validator),
) -> CommandValidationResponse:
    """Validate a command against backend allowlist rules without executing."""
    validated = validator.validate(
        payload,
        resolved_request_id=payload.request_id or "validation-preview",
    )
    return CommandValidationResponse(
        valid=True,
        command=validated.command,
        parameters=validated.parameters,
        language=validated.language,
        execution_mode=adapter.execution_mode,
        is_simulated=adapter.is_simulated,
        message=(
            f"Command {validated.command.value} passed backend allowlist validation "
            "(not executed yet; awaiting user confirmation)."
        ),
    )


@router.post("/command", response_model=CommandRecord)
async def send_command(
    payload: CommandRequest,
    service: CommandCoordinatorService = Depends(get_command_service),
) -> CommandRecord:
    """Validate and dispatch a structured command through the active RobotAdapter."""
    return await service.submit_command(payload)


@router.post("/stop", response_model=StopResponse)
async def emergency_stop(
    payload: StopRequest | None = None,
    service: CommandCoordinatorService = Depends(get_command_service),
) -> StopResponse:
    """High-priority stop endpoint."""
    return await service.trigger_emergency_stop(payload or StopRequest())
