"""Structured logging setup with secret and sensitive-header redaction."""

import logging
import re
from typing import Iterable


_BEARER_PATTERN = re.compile(r"(Bearer\s+)[A-Za-z0-9\-._~+/]+=*", re.IGNORECASE)
_TOKEN_QUERY_PATTERN = re.compile(
    r"([?&](?:token|access_token|api_token|bridge_token)=)[^&\s]+", re.IGNORECASE
)


def _redact(text: str, secrets: Iterable[str] = ()) -> str:
    """Strip configured secrets, bearer tokens and token query params."""
    redacted = text
    for secret in secrets:
        if secret:
            redacted = redacted.replace(secret, "[REDACTED]")
    redacted = _BEARER_PATTERN.sub(r"\1[REDACTED]", redacted)
    return _TOKEN_QUERY_PATTERN.sub(r"\1[REDACTED]", redacted)


class SensitiveDataFilter(logging.Filter):
    """Redact bearer tokens, token query params and configured secrets.

    Configured secrets are replaced wherever they appear, because a credential
    that reaches a log line is a leak whether or not it follows the word
    "Bearer". The bridge token is passed in by `configure_logging` from the
    loaded settings.
    """

    def __init__(self, secrets: Iterable[str] | None = None) -> None:
        super().__init__()
        self._secrets = [item for item in (secrets or ()) if item]

    def set_secrets(self, secrets: Iterable[str]) -> None:
        """Replace the redacted secret list, for settings reloads."""
        self._secrets = [item for item in secrets if item]

    def filter(self, record: logging.LogRecord) -> bool:
        if isinstance(record.msg, str):
            record.msg = _redact(record.msg, self._secrets)
        if record.args:
            if isinstance(record.args, dict):
                record.args = {
                    key: _redact(value, self._secrets) if isinstance(value, str) else value
                    for key, value in record.args.items()
                }
            elif isinstance(record.args, tuple):
                record.args = tuple(
                    _redact(arg, self._secrets) if isinstance(arg, str) else arg
                    for arg in record.args
                )
            elif isinstance(record.args, str):
                record.args = _redact(record.args, self._secrets)
        return True


def configure_logging(
    secrets: Iterable[str] | None = None, level: int = logging.INFO
) -> logging.Logger:
    """Configure the application logger with the redaction filter.

    The filter sits on the handler, not on the logger: a filter attached to a
    logger never sees records logged by child loggers.
    """
    logger = logging.getLogger("voice_robot_arm")
    logger.setLevel(level)
    redaction_filter = SensitiveDataFilter(secrets=secrets)
    if not logger.handlers:
        handler = logging.StreamHandler()
        formatter = logging.Formatter(
            "%(asctime)s | %(levelname)s | %(name)s | %(message)s"
        )
        handler.setFormatter(formatter)
        logger.addHandler(handler)
    for handler in logger.handlers:
        if redaction_filter not in handler.filters:
            handler.addFilter(redaction_filter)
    return logger
