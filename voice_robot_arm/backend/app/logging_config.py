"""Structured logging setup with sensitive-header redaction."""

import logging
import re


_BEARER_PATTERN = re.compile(r"(Bearer\s+)[A-Za-z0-9\-._~+/]+=*", re.IGNORECASE)


class SensitiveDataFilter(logging.Filter):
    """Redact bearer tokens and avoid leaking credentials into log output."""

    def filter(self, record: logging.LogRecord) -> bool:
        if isinstance(record.msg, str):
            record.msg = _BEARER_PATTERN.sub(r"\1[REDACTED]", record.msg)
        if record.args:
            sanitized_args = []
            for arg in record.args if isinstance(record.args, tuple) else (record.args,):
                if isinstance(arg, str):
                    sanitized_args.append(_BEARER_PATTERN.sub(r"\1[REDACTED]", arg))
                else:
                    sanitized_args.append(arg)
            record.args = tuple(sanitized_args)
        return True


def configure_logging(level: int = logging.INFO) -> logging.Logger:
    """Configure application logger with redaction filter."""
    logger = logging.getLogger("voice_robot_arm")
    logger.setLevel(level)
    if not logger.handlers:
        handler = logging.StreamHandler()
        formatter = logging.Formatter(
            "%(asctime)s | %(levelname)s | %(name)s | %(message)s"
        )
        handler.setFormatter(formatter)
        handler.addFilter(SensitiveDataFilter())
        logger.addHandler(handler)
    return logger
