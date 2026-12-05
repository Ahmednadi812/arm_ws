"""Authentication and dependency injection helpers."""

import hmac

from fastapi import Depends, HTTPException, Request, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.adapters.base import RobotAdapter
from app.config import Settings
from app.nlu.interpreter import BilingualCommandInterpreter
from app.services.command_service import CommandCoordinatorService
from app.validation.validator import CommandAllowlistValidator


_bearer_scheme = HTTPBearer(auto_error=False)


def get_app_settings(request: Request) -> Settings:
    """Retrieve Settings attached to FastAPI app state."""
    return request.app.state.settings


def get_robot_adapter(request: Request) -> RobotAdapter:
    """Retrieve active RobotAdapter attached to FastAPI app state."""
    return request.app.state.robot_adapter


def get_command_service(request: Request) -> CommandCoordinatorService:
    """Retrieve CommandCoordinatorService attached to FastAPI app state."""
    return request.app.state.command_service


def get_command_validator(request: Request) -> CommandAllowlistValidator:
    """Retrieve CommandAllowlistValidator attached to FastAPI app state."""
    return request.app.state.command_validator


def get_command_interpreter(request: Request) -> BilingualCommandInterpreter:
    """Retrieve BilingualCommandInterpreter attached to FastAPI app state."""
    return request.app.state.command_interpreter


def require_api_auth(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer_scheme),
    settings: Settings = Depends(get_app_settings),
) -> None:
    """Verify constant-time Bearer token authentication (fail-closed if unconfigured)."""
    expected_token = settings.api_auth_token.get_secret_value().strip()
    if not expected_token:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail={
                "error_code": "AUTH_NOT_CONFIGURED",
                "message": "Server API_AUTH_TOKEN is not configured; refusing unauthenticated access.",
            },
        )

    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={
                "error_code": "MISSING_AUTH_TOKEN",
                "message": "Valid Bearer token authentication is required.",
            },
            headers={"WWW-Authenticate": "Bearer"},
        )

    if not hmac.compare_digest(credentials.credentials.encode("utf-8"), expected_token.encode("utf-8")):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={
                "error_code": "INVALID_AUTH_TOKEN",
                "message": "Invalid authentication token.",
            },
            headers={"WWW-Authenticate": "Bearer"},
        )
