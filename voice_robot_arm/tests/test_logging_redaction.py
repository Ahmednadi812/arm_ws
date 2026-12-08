"""Tests for log redaction filter."""

import logging

from app.logging_config import SensitiveDataFilter, configure_logging


def _record(msg: str, args: tuple = ()) -> logging.LogRecord:
    return logging.LogRecord(
        name="voice_robot_arm",
        level=logging.INFO,
        pathname=__file__,
        lineno=1,
        msg=msg,
        args=args,
        exc_info=None,
    )


def test_sensitive_data_filter_redacts_bearer_tokens() -> None:
    log_filter = SensitiveDataFilter()
    record = _record("Auth header: Bearer super-secret-token-123")
    assert log_filter.filter(record) is True
    assert "super-secret-token-123" not in record.msg
    assert "Bearer [REDACTED]" in record.msg


def test_sensitive_data_filter_redacts_the_bridge_token_in_args() -> None:
    log_filter = SensitiveDataFilter()
    record = _record("Calling bridge with %s", ("Bearer bridge-token-value-987",))
    assert log_filter.filter(record) is True
    assert "bridge-token-value-987" not in record.args[0]
    assert "Bearer [REDACTED]" in record.args[0]


def test_sensitive_data_filter_redacts_tokens_in_query_strings() -> None:
    log_filter = SensitiveDataFilter()
    record = _record("GET /status?token=bridge-token-value-987&verbose=1")
    assert log_filter.filter(record) is True
    assert "bridge-token-value-987" not in record.msg
    assert "token=[REDACTED]" in record.msg
    assert "verbose=1" in record.msg


BRIDGE_TOKEN = "brdg_secret_token_987654321"


def test_configured_secret_is_redacted_wherever_it_appears() -> None:
    log_filter = SensitiveDataFilter(secrets=[BRIDGE_TOKEN])

    bare = _record(f"bridge token {BRIDGE_TOKEN} rejected")
    assert log_filter.filter(bare) is True
    assert BRIDGE_TOKEN not in bare.msg
    assert "[REDACTED]" in bare.msg

    in_args = _record("calling bridge with %s", (BRIDGE_TOKEN,))
    assert log_filter.filter(in_args) is True
    assert BRIDGE_TOKEN not in in_args.args[0]


def test_dict_style_args_keep_their_shape_and_get_redacted() -> None:
    log_filter = SensitiveDataFilter(secrets=[BRIDGE_TOKEN])
    record = _record(
        "bridge %(token)s at %(url)s",
        {"token": BRIDGE_TOKEN, "url": "http://bridge.test:8100"},
    )
    assert log_filter.filter(record) is True
    assert isinstance(record.args, dict)
    rendered = record.msg % record.args
    assert BRIDGE_TOKEN not in rendered
    assert "http://bridge.test:8100" in rendered


def test_configure_logging_installs_the_secret_on_the_handler() -> None:
    logger = configure_logging(secrets=[BRIDGE_TOKEN])
    installed = [
        secret
        for handler in logger.handlers
        for log_filter in handler.filters
        for secret in getattr(log_filter, "_secrets", [])
    ]
    assert BRIDGE_TOKEN in installed
