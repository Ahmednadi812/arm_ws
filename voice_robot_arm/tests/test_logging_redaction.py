"""Tests for log redaction filter."""

import logging

from app.logging_config import SensitiveDataFilter


def test_sensitive_data_filter_redacts_bearer_tokens() -> None:
    log_filter = SensitiveDataFilter()
    record = logging.LogRecord(
        name="voice_robot_arm",
        level=logging.INFO,
        pathname=__file__,
        lineno=1,
        msg="Auth header: Bearer super-secret-token-123",
        args=(),
        exc_info=None,
    )
    assert log_filter.filter(record) is True
    assert "super-secret-token-123" not in record.msg
    assert "Bearer [REDACTED]" in record.msg
