"""FastAPI application factory and uniform exception handlers."""

from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI, HTTPException, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles

from app.adapters.base import RobotAdapter, RobotAdapterError
from app.adapters.external_stub_adapter import ExternalRobotStubAdapter
from app.adapters.simulator_adapter import SimulatorRobotAdapter
from app.api.routes import robot, simulator, system, visualizer, ws
from app.config import Settings, get_settings
from app.logging_config import configure_logging
from app.models.commands import ErrorResponse, ExecutionMode
from app.nlu.interpreter import BilingualCommandInterpreter
from app.services.command_service import (
    CommandCoordinatorService,
    CommandTimeoutError,
    IdempotencyConflictError,
)
from simulator.engine import LightweightRobotSimulator
from app.validation.validator import CommandAllowlistValidator, CommandValidationError


def build_robot_adapter(settings: Settings) -> RobotAdapter:
    """Construct the active RobotAdapter cleanly separating simulation vs real integration."""
    if settings.robot_adapter_mode == "external":
        # Hardware mode stays safely stubbed even if selected unless verified hardware integration exists
        return ExternalRobotStubAdapter(base_url=settings.external_robot_base_url)
    sim = LightweightRobotSimulator(
        default_delay_seconds=settings.simulator_default_delay_seconds
    )
    return SimulatorRobotAdapter(sim)


def _error_response(
    request: Request,
    status_code: int,
    error_code: str,
    message: str,
    details: dict | None = None,
    headers: dict[str, str] | None = None,
) -> JSONResponse:
    adapter: RobotAdapter | None = getattr(request.app.state, "robot_adapter", None)
    execution_mode = (
        adapter.execution_mode if adapter else ExecutionMode.SIMULATION
    )
    is_simulated = adapter.is_simulated if adapter else True
    payload = ErrorResponse(
        error_code=error_code,
        message=message,
        details=details or {},
        execution_mode=execution_mode,
        is_simulated=is_simulated,
    )
    return JSONResponse(
        status_code=status_code,
        content=payload.model_dump(mode="json"),
        headers=headers,
    )


def create_app(settings: Settings | None = None) -> FastAPI:
    """Create and configure the FastAPI application instance."""
    runtime_settings = settings or get_settings()
    logger = configure_logging()

    adapter = build_robot_adapter(runtime_settings)
    validator = CommandAllowlistValidator()
    interpreter = BilingualCommandInterpreter()
    command_service = CommandCoordinatorService(
        adapter=adapter,
        validator=validator,
        command_timeout_seconds=runtime_settings.command_timeout_seconds,
        idempotency_ttl_seconds=runtime_settings.idempotency_ttl_seconds,
        max_history_items=runtime_settings.max_history_items,
    )

    @asynccontextmanager
    async def lifespan(_app: FastAPI):
        logger.info(
            "Starting %s (adapter=%s, mode=%s)",
            runtime_settings.app_name,
            adapter.adapter_name,
            adapter.execution_mode.value,
        )
        yield
        logger.info("Shutting down %s", runtime_settings.app_name)

    app = FastAPI(
        title=runtime_settings.app_name,
        version=runtime_settings.app_version,
        description=(
            "ROS-independent voice-control command gateway and lightweight "
            "robot simulator backend."
        ),
        lifespan=lifespan,
    )

    app.state.settings = runtime_settings
    app.state.robot_adapter = adapter
    app.state.command_service = command_service
    app.state.command_validator = validator
    app.state.command_interpreter = interpreter

    app.add_middleware(
        CORSMiddleware,
        allow_origins=runtime_settings.cors_allowed_origins,
        allow_credentials=False,
        allow_methods=["GET", "POST"],
        allow_headers=["Authorization", "Content-Type"],
    )

    @app.exception_handler(CommandValidationError)
    async def handle_command_validation_error(
        request: Request, exc: CommandValidationError
    ) -> JSONResponse:
        return _error_response(
            request,
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            error_code=exc.error_code,
            message=exc.message,
            details=exc.details,
        )

    @app.exception_handler(RobotAdapterError)
    async def handle_adapter_error(
        request: Request, exc: RobotAdapterError
    ) -> JSONResponse:
        return _error_response(
            request,
            status_code=exc.status_code,
            error_code=exc.error_code,
            message=exc.message,
            details=exc.details,
        )

    @app.exception_handler(CommandTimeoutError)
    async def handle_timeout_error(
        request: Request, exc: CommandTimeoutError
    ) -> JSONResponse:
        return _error_response(
            request,
            status_code=status.HTTP_504_GATEWAY_TIMEOUT,
            error_code="COMMAND_TIMEOUT",
            message=str(exc),
            details={"command_id": exc.command_id, "timeout_seconds": exc.timeout_seconds},
        )

    @app.exception_handler(IdempotencyConflictError)
    async def handle_idempotency_conflict(
        request: Request, exc: IdempotencyConflictError
    ) -> JSONResponse:
        return _error_response(
            request,
            status_code=status.HTTP_409_CONFLICT,
            error_code="IDEMPOTENCY_CONFLICT",
            message=str(exc),
            details={"request_id": exc.request_id},
        )

    @app.exception_handler(RequestValidationError)
    async def handle_request_validation_error(
        request: Request, exc: RequestValidationError
    ) -> JSONResponse:
        return _error_response(
            request,
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            error_code="MALFORMED_REQUEST",
            message="Request payload failed schema validation.",
            details={"errors": exc.errors()},
        )

    @app.exception_handler(HTTPException)
    async def handle_http_exception(
        request: Request, exc: HTTPException
    ) -> JSONResponse:
        if isinstance(exc.detail, dict):
            error_code = str(exc.detail.get("error_code", "HTTP_ERROR"))
            message = str(exc.detail.get("message", "Request failed."))
            details = {
                k: v for k, v in exc.detail.items() if k not in {"error_code", "message"}
            }
        else:
            error_code = "HTTP_ERROR"
            message = str(exc.detail)
            details = {}
        return _error_response(
            request,
            status_code=exc.status_code,
            error_code=error_code,
            message=message,
            details=details,
            headers=exc.headers,
        )

    static_dir = Path(__file__).resolve().parent / "static"
    app.mount("/static", StaticFiles(directory=str(static_dir)), name="static")

    app.include_router(system.router)
    app.include_router(robot.router)
    app.include_router(ws.router)
    app.include_router(visualizer.router)
    if runtime_settings.robot_adapter_mode == "simulator":
        app.include_router(simulator.router)

    return app


app = create_app()
