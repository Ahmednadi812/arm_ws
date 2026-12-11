"""Strict command allowlist validator (never trusts unvalidated inputs)."""

from app.models.commands import (
    CommandDescriptor,
    CommandRequest,
    ProvisionalCommandName,
    ValidatedCommand,
)


PROVISIONAL_COMMAND_CATALOG: tuple[CommandDescriptor, ...] = (
    CommandDescriptor(
        command=ProvisionalCommandName.MOVE_LEFT,
        description_en="Provisional simulated motion step to the left.",
        description_ar="حركة تجريبية محاكاة نحو اليسار.",
    ),
    CommandDescriptor(
        command=ProvisionalCommandName.MOVE_RIGHT,
        description_en="Provisional simulated motion step to the right.",
        description_ar="حركة تجريبية محاكاة نحو اليمين.",
    ),
    CommandDescriptor(
        command=ProvisionalCommandName.MOVE_UP,
        description_en="Provisional simulated upward motion step.",
        description_ar="حركة تجريبية محاكاة للأعلى.",
    ),
    CommandDescriptor(
        command=ProvisionalCommandName.MOVE_DOWN,
        description_en="Provisional simulated downward motion step.",
        description_ar="حركة تجريبية محاكاة للأسفل.",
    ),
    CommandDescriptor(
        command=ProvisionalCommandName.MOVE_FORWARD,
        description_en="Provisional simulated forward motion step.",
        description_ar="حركة تجريبية محاكاة للأمام.",
    ),
    CommandDescriptor(
        command=ProvisionalCommandName.MOVE_BACKWARD,
        description_en="Provisional simulated backward motion step.",
        description_ar="حركة تجريبية محاكاة للخلف.",
    ),
    CommandDescriptor(
        command=ProvisionalCommandName.OPEN_GRIPPER,
        description_en="Provisional simulated command to open the gripper.",
        description_ar="أمر تجريبي محاكاة لفتح الماسك.",
    ),
    CommandDescriptor(
        command=ProvisionalCommandName.CLOSE_GRIPPER,
        description_en="Provisional simulated command to close the gripper.",
        description_ar="أمر تجريبي محاكاة لإغلاق الماسك.",
    ),
    CommandDescriptor(
        command=ProvisionalCommandName.HOME,
        description_en="Provisional simulated return to logical home position.",
        description_ar="عودة تجريبية محاكاة إلى نقطة البداية.",
    ),
    CommandDescriptor(
        command=ProvisionalCommandName.WAKE_UP,
        description_en="Move arm to ready home pose with gripper open (Task 0).",
        description_ar="الاستعداد والعودة لوضع البداية مع فتح الماسك (مهمة 0).",
    ),
    CommandDescriptor(
        command=ProvisionalCommandName.PICK_OBJECT,
        description_en="Move arm to pick/grab pose and close gripper (Task 1).",
        description_ar="تحريك الذراع لموضع الالتقاط وإغلاق الماسك على القلم أو الجسم (مهمة 1).",
    ),
    CommandDescriptor(
        command=ProvisionalCommandName.PLACE_OBJECT,
        description_en="Move arm to place/release pose and open gripper (Task 3).",
        description_ar="تحريك الذراع لموضع الوضع وفتح الماسك لترك القلم أو الجسم (مهمة 3).",
    ),
    CommandDescriptor(
        command=ProvisionalCommandName.SLEEP,
        description_en="Park arm in compact sleep/rest pose with gripper closed (Task 2).",
        description_ar="وضع الذراع في وضعية النوم والراحة مع إغلاق الماسك (مهمة 2).",
    ),
    CommandDescriptor(
        command=ProvisionalCommandName.STOP,
        description_en="Provisional high-priority stop command.",
        description_ar="أمر إيقاف عالي الأولوية.",
    ),
)

_ALLOWED_COMMANDS: frozenset[str] = frozenset(
    item.value for item in ProvisionalCommandName
)


class CommandValidationError(Exception):
    """Raised when a command fails allowlist or parameter safety checks."""

    def __init__(self, error_code: str, message: str, details: dict | None = None):
        super().__init__(message)
        self.error_code = error_code
        self.message = message
        self.details = details or {}


class CommandAllowlistValidator:
    """Validates incoming command requests against the strict allowlist."""

    def list_supported_commands(self) -> list[CommandDescriptor]:
        """Return copies of provisional command descriptors."""
        return [item.model_copy() for item in PROVISIONAL_COMMAND_CATALOG]

    def validate(self, request: CommandRequest, resolved_request_id: str) -> ValidatedCommand:
        """Validate command name and ensure no arbitrary hardware parameters exist."""
        normalized_name = request.command.strip().upper()
        if normalized_name not in _ALLOWED_COMMANDS:
            raise CommandValidationError(
                error_code="UNKNOWN_COMMAND",
                message=f"Command '{request.command}' is not in the approved allowlist.",
                details={
                    "rejected_command": request.command,
                    "allowed_commands": sorted(_ALLOWED_COMMANDS),
                },
            )

        if request.parameters:
            raise CommandValidationError(
                error_code="DISALLOWED_PARAMETERS",
                message=(
                    "Arbitrary parameters (such as joint angles, motor speeds, or code) "
                    "are rejected by the provisional safety allowlist."
                ),
                details={
                    "rejected_keys": sorted(request.parameters.keys()),
                },
            )

        return ValidatedCommand(
            command=ProvisionalCommandName(normalized_name),
            parameters={},
            language=request.language,
            request_id=resolved_request_id,
            source=request.source,
        )
