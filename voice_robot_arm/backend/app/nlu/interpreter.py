"""Deterministic allowlisted command interpreter for English and Arabic (including ar-EG).

This module NEVER invents commands, joint angles, speeds, or hardware instructions.
Any ambiguous, negated, parameterized/numeric, or unrecognized phrase is rejected
with a clear explanation so the user can retry or edit the transcript.
"""

from dataclasses import dataclass
import re

from app.models.commands import (
    InterpretationStatus,
    ProvisionalCommandName,
    SupportedLanguage,
)


_ARABIC_DIACRITICS_RE = re.compile(r"[\u064B-\u065F\u0670\u0640]")
_PUNCTUATION_RE = re.compile(r"[^\w\s\u0600-\u06FF]")
_WHITESPACE_RE = re.compile(r"\s+")
_DIGITS_RE = re.compile(r"[\d\u0660-\u0669]")

_UNSUPPORTED_TERMS_EN: tuple[str, ...] = (
    "degree",
    "degrees",
    "angle",
    "angles",
    "joint",
    "joints",
    "motor",
    "motors",
    "pwm",
    "speed",
    "velocity",
    "cm",
    "mm",
    "meter",
    "meters",
    "percent",
    "rotate",
    "spin",
    "wave",
    "calibrate",
    "gcode",
    "ros",
    "arduino",
)

_UNSUPPORTED_TERMS_AR: tuple[str, ...] = (
    "درجه",
    "درجات",
    "زاويه",
    "زوايا",
    "مفصل",
    "مفاصل",
    "موتور",
    "مواتير",
    "محرك",
    "سرعه",
    "سنتي",
    "سم",
    "ملي",
    "متر",
    "بالميه",
    "دور",
    "معايره",
)

_NEGATION_TERMS_EN: tuple[str, ...] = (
    "dont",
    "don't",
    "do not",
    "not",
    "never",
    "cancel",
    "undo",
)

_NEGATION_TERMS_AR: tuple[str, ...] = (
    "لا",
    "مش",
    "متحركش",
    "ماتحركش",
    "متفتحش",
    "ماتفتحش",
    "متقفلش",
    "ماتقفلش",
    "بلاش",
)

_CONFLICTING_TOKEN_PAIRS: tuple[tuple[tuple[str, ...], tuple[str, ...]], ...] = (
    (("open", "release", "افتح", "وافتح", "فك", "وفك"), ("close", "grab", "grip", "اقفل", "واقفل", "اغلق", "واغلق", "امسك", "وامسك")),
    (("left", "يسار", "لليسار", "شمال", "وشمال"), ("right", "يمين", "لليمين", "ويمين")),
    (("up", "فوق", "لفوق", "اعلي", "للاعلي"), ("down", "تحت", "لتحت", "اسفل", "للاسفل")),
    (("forward", "امام", "للامام", "قدام", "لقدام"), ("back", "backward", "خلف", "للخلف", "ورا", "لورا")),
)


_INCOMPLETE_TOKENS: frozenset[str] = frozenset(
    {
        "move",
        "go",
        "arm",
        "robot",
        "open",
        "close",
        "gripper",
        "حرك",
        "الذراع",
        "الروبوت",
        "افتح",
        "اقفل",
        "اغلق",
        "الماسك",
        "الجريبر",
        "القبضه",
    }
)

_PEN_OBJECT_TOKENS: frozenset[str] = frozenset(
    {"pen", "pin", "pan", "pens", "pins", "object", "قلم", "القلم", "الشيء", "الجسم"}
)
_PICK_ACTION_TOKENS: frozenset[str] = frozenset(
    {"grab", "grip", "pick", "pickup", "hold", "take", "get", "امسك", "التقط", "شيل", "هات", "ناولني", "خد"}
)
_PLACE_ACTION_TOKENS: frozenset[str] = frozenset(
    {"place", "drop", "release", "leave", "put", "سيب", "حط", "ضع", "اترك", "نزل", "فك"}
)


_COMMAND_PHRASES: dict[ProvisionalCommandName, tuple[str, ...]] = {
    ProvisionalCommandName.MOVE_LEFT: (
        "move_left",
        "move left",
        "move arm left",
        "move the arm left",
        "move the arm to the left",
        "move to the left",
        "go left",
        "shift left",
        "turn left",
        "left",
        "حرك الذراع لليسار",
        "حرك الذراع يسار",
        "حرك لليسار",
        "حرك يسار",
        "اتجه لليسار",
        "لليسار",
        "يسار",
        "حرك شمال",
        "لف شمال",
        "روح شمال",
        "حود شمال",
        "وديه شمال",
        "شمال",
    ),
    ProvisionalCommandName.MOVE_RIGHT: (
        "move_right",
        "move right",
        "move arm right",
        "move the arm right",
        "move the arm to the right",
        "move to the right",
        "go right",
        "shift right",
        "turn right",
        "right",
        "حرك الذراع لليمين",
        "حرك الذراع يمين",
        "حرك لليمين",
        "حرك يمين",
        "اتجه لليمين",
        "لليمين",
        "يمين",
        "لف يمين",
        "روح يمين",
        "حود يمين",
        "وديه يمين",
    ),
    ProvisionalCommandName.MOVE_UP: (
        "move_up",
        "move up",
        "move arm up",
        "move the arm up",
        "go up",
        "raise arm",
        "raise the arm",
        "lift up",
        "up",
        "حرك للاعلي",
        "حرك اعلي",
        "ارفع الذراع",
        "ارفع لفوق",
        "اطلع لفوق",
        "طلع لفوق",
        "للاعلى",
        "للاعلي",
        "لفوق",
        "فوق",
    ),
    ProvisionalCommandName.MOVE_DOWN: (
        "move_down",
        "move down",
        "move arm down",
        "move the arm down",
        "go down",
        "lower arm",
        "lower the arm",
        "down",
        "حرك للاسفل",
        "حرك اسفل",
        "نزل الذراع",
        "نزل لتحت",
        "انزل لتحت",
        "للاسفل",
        "لتحت",
        "تحت",
    ),
    ProvisionalCommandName.MOVE_FORWARD: (
        "move_forward",
        "move forward",
        "move arm forward",
        "move the arm forward",
        "go forward",
        "push forward",
        "forward",
        "حرك للامام",
        "حرك امام",
        "اطلع لقدام",
        "روح قدام",
        "حرك قدام",
        "للامام",
        "لقدام",
        "قدام",
    ),
    ProvisionalCommandName.MOVE_BACKWARD: (
        "move_backward",
        "move backward",
        "move arm backward",
        "move the arm backward",
        "move back",
        "go back",
        "go backward",
        "backward",
        "back",
        "حرك للخلف",
        "رجع الذراع للخلف",
        "رجع للخلف",
        "ارجع للخلف",
        "ارجع لورا",
        "رجع لورا",
        "للخلف",
        "لورا",
        "ورا",
    ),
    ProvisionalCommandName.OPEN_GRIPPER: (
        "open_gripper",
        "open gripper",
        "open the gripper",
        "open hand",
        "open the hand",
        "release gripper",
        "release",
        "افتح الماسك",
        "افتح الجريبر",
        "افتح القبضه",
        "افتح الكماشه",
        "افتح الايد",
        "افتح ايد الروبوت",
        "فك الماسك",
        "سيب",
    ),
    ProvisionalCommandName.CLOSE_GRIPPER: (
        "close_gripper",
        "close gripper",
        "close the gripper",
        "close hand",
        "close the hand",
        "grab",
        "grip",
        "اقفل الماسك",
        "اغلق الماسك",
        "اقفل الجريبر",
        "اغلق الجريبر",
        "اقفل القبضه",
        "اغلق القبضه",
        "اقفل الكماشه",
        "اقفل الايد",
        "امسك",
        "اقبض",
    ),
    ProvisionalCommandName.HOME: (
        "home",
        "go home",
        "return home",
        "return to home",
        "reset position",
        "home position",
        "نقطه البدايه",
        "ارجع للبدايه",
        "رجع للبدايه",
        "وضع البدايه",
        "الوضع الاصلي",
        "ارجع للوضع الاصلي",
        "البيت",
        "هوم",
    ),
    ProvisionalCommandName.WAKE_UP: (
        "wake_up",
        "wake up",
        "wakeup",
        "weekup",
        "wake",
        "get ready",
        "ready position",
        "stand by",
        "task zero",
        "اصحي",
        "استيقظ",
        "صحصح",
        "استعد",
        "وضع الاستعداد",
        "خليك جاهز",
        "تاسك صفر",
        "مهمه صفر",
    ),
    ProvisionalCommandName.PICK_OBJECT: (
        "pick_object",
        "pick pen",
        "pick the pen",
        "pick a pen",
        "pick pin",
        "pick the pin",
        "pick a pin",
        "pick up",
        "pick up pen",
        "pick up the pen",
        "pick up a pen",
        "pick up pin",
        "pick up the pin",
        "pick up a pin",
        "pickup",
        "pickup pen",
        "pickup pin",
        "grip pen",
        "grip the pen",
        "grip a pen",
        "grip pin",
        "grip the pin",
        "grip a pin",
        "grip object",
        "grab pen",
        "grab the pen",
        "grab a pen",
        "grab pin",
        "grab the pin",
        "grab a pin",
        "grab pan",
        "grab object",
        "pick object",
        "hold pen",
        "hold the pen",
        "hold a pen",
        "hold pin",
        "hold the pin",
        "take pen",
        "take the pen",
        "take a pen",
        "take pin",
        "take the pin",
        "get pen",
        "get the pen",
        "get pin",
        "get the pin",
        "task one",
        "امسك القلم",
        "امسك قلم",
        "التقط القلم",
        "التقط قلم",
        "التقط",
        "شيل القلم",
        "شيل قلم",
        "شيل",
        "هات القلم",
        "هات قلم",
        "ناولني القلم",
        "خد القلم",
        "خد قلم",
        "امسك الشيء",
        "امسك الجسم",
        "التقط الجسم",
        "وضع الالتقاط",
        "تاسك واحد",
        "مهمه واحد",
    ),
    ProvisionalCommandName.PLACE_OBJECT: (
        "place_object",
        "place",
        "place pen",
        "place the pen",
        "place a pen",
        "place pin",
        "place the pin",
        "place a pin",
        "put down",
        "put down pen",
        "put down the pen",
        "put down a pen",
        "put down pin",
        "put down the pin",
        "put down a pin",
        "drop pen",
        "drop the pen",
        "drop a pen",
        "drop pin",
        "drop the pin",
        "drop a pin",
        "release pen",
        "release the pen",
        "release a pen",
        "release pin",
        "release the pin",
        "release a pin",
        "leave pen",
        "leave a pen",
        "leave the pen",
        "leave pin",
        "leave the pin",
        "task three",
        "حط القلم",
        "حط قلم",
        "ضع القلم",
        "ضع قلم",
        "سيب القلم",
        "سيب قلم",
        "اترك القلم",
        "اترك قلم",
        "نزل القلم",
        "نزل قلم",
        "فك القلم",
        "فك قلم",
        "وضع الافلات",
        "حط الشيء",
        "تاسك تلاته",
        "تاسك ثلاثه",
        "مهمه تلاته",
        "مهمه ثلاثه",
    ),
    ProvisionalCommandName.SLEEP: (
        "sleep",
        "go to sleep",
        "sleep mode",
        "sleep position",
        "rest mode",
        "park arm",
        "stand down",
        "task two",
        "نام",
        "نيم الذراع",
        "وضع النوم",
        "روح نام",
        "استريح",
        "وضع الراحه",
        "تاسك اتنين",
        "تاسك اثنين",
        "مهمه اتنين",
        "مهمه اثنين",
    ),
    ProvisionalCommandName.STOP: (
        "stop",
        "emergency stop",
        "halt",
        "abort",
        "freeze",
        "توقف",
        "ايقاف طارئ",
        "ايقاف",
        "وقف الذراع",
        "وقف",
        "اقف",
        "قف",
        "استوب",
    ),
}


_ARABIC_DIGITS_TRANS = str.maketrans("٠١٢٣٤٥٦٧٨٩", "0123456789")

_EXACT_TASK_DIGIT_MAP: dict[str, ProvisionalCommandName] = {
    "task 0": ProvisionalCommandName.WAKE_UP,
    "task 1": ProvisionalCommandName.PICK_OBJECT,
    "task 2": ProvisionalCommandName.SLEEP,
    "task 3": ProvisionalCommandName.PLACE_OBJECT,
    "تاسك 0": ProvisionalCommandName.WAKE_UP,
    "تاسك 1": ProvisionalCommandName.PICK_OBJECT,
    "تاسك 2": ProvisionalCommandName.SLEEP,
    "تاسك 3": ProvisionalCommandName.PLACE_OBJECT,
    "مهمه 0": ProvisionalCommandName.WAKE_UP,
    "مهمه 1": ProvisionalCommandName.PICK_OBJECT,
    "مهمه 2": ProvisionalCommandName.SLEEP,
    "مهمه 3": ProvisionalCommandName.PLACE_OBJECT,
}


def normalize_phrase(text: str) -> str:
    """Normalize English and Arabic text deterministically."""
    cleaned = _ARABIC_DIACRITICS_RE.sub("", text.strip().lower()).translate(
        _ARABIC_DIGITS_TRANS
    )
    cleaned = (
        cleaned.replace("أ", "ا")
        .replace("إ", "ا")
        .replace("آ", "ا")
        .replace("ة", "ه")
        .replace("ى", "ي")
    )
    cleaned = cleaned.replace("_", " ")
    cleaned = _PUNCTUATION_RE.sub(" ", cleaned)
    return _WHITESPACE_RE.sub(" ", cleaned).strip()


_NORMALIZED_PHRASE_INDEX: dict[ProvisionalCommandName, tuple[str, ...]] = {
    cmd: tuple(
        sorted(
            {normalize_phrase(phrase) for phrase in phrases},
            key=len,
            reverse=True,
        )
    )
    for cmd, phrases in _COMMAND_PHRASES.items()
}


@dataclass(frozen=True)
class InterpretationOutcome:
    """Deterministic result from interpreting a natural-language phrase."""

    status: InterpretationStatus
    normalized_transcript: str
    command: ProvisionalCommandName | None
    explanation: str
    candidates: tuple[ProvisionalCommandName, ...] = ()


def _contains_token_or_phrase(normalized_text: str, candidates: tuple[str, ...]) -> bool:
    padded = f" {normalized_text} "
    return any(f" {term} " in padded for term in candidates)


class BilingualCommandInterpreter:
    """Maps English and Arabic speech transcripts strictly to allowlisted commands."""

    def interpret(
        self, transcript: str, language: SupportedLanguage
    ) -> InterpretationOutcome:
        normalized = normalize_phrase(transcript)
        if not normalized:
            return InterpretationOutcome(
                status=InterpretationStatus.UNRECOGNIZED,
                normalized_transcript="",
                command=None,
                explanation=(
                    "No spoken or typed command text was detected."
                    if language == SupportedLanguage.EN
                    else "لم يتم اكتشاف أي نص أو أمر منطوق."
                ),
            )

        if _contains_token_or_phrase(
            normalized, _NEGATION_TERMS_EN + _NEGATION_TERMS_AR
        ):
            return InterpretationOutcome(
                status=InterpretationStatus.AMBIGUOUS,
                normalized_transcript=normalized,
                command=None,
                explanation=(
                    "Negated or cancellation wording detected; no motion command was matched for safety."
                    if language == SupportedLanguage.EN
                    else "تم اكتشاف صيغة نفي أو تراجع؛ لم يتم تنفيذ أي أمر حرصاً على الأمان."
                ),
            )

        if normalized in _EXACT_TASK_DIGIT_MAP:
            matched = _EXACT_TASK_DIGIT_MAP[normalized]
            return InterpretationOutcome(
                status=InterpretationStatus.VALID,
                normalized_transcript=normalized,
                command=matched,
                explanation=(
                    f"Matched '{transcript.strip()}' to provisional command {matched.value}."
                    if language == SupportedLanguage.EN
                    else f"تم تفسير '{transcript.strip()}' إلى الأمر المؤقت {matched.value}."
                ),
            )

        if _DIGITS_RE.search(transcript) or _contains_token_or_phrase(
            normalized, _UNSUPPORTED_TERMS_EN + _UNSUPPORTED_TERMS_AR
        ):
            return InterpretationOutcome(
                status=InterpretationStatus.UNSUPPORTED,
                normalized_transcript=normalized,
                command=None,
                explanation=(
                    "Numeric angles, distances, joint indices, or unsupported actions are not allowed by the provisional command list."
                    if language == SupportedLanguage.EN
                    else "الزوايا أو المسافات الرقمية أو أسماء المفاصل أو الأوامر غير المدرجة غير مدعومة في القائمة المؤقتة."
                ),
            )

        for group_a, group_b in _CONFLICTING_TOKEN_PAIRS:
            if _contains_token_or_phrase(normalized, group_a) and _contains_token_or_phrase(
                normalized, group_b
            ):
                return InterpretationOutcome(
                    status=InterpretationStatus.AMBIGUOUS,
                    normalized_transcript=normalized,
                    command=None,
                    explanation=(
                        "Conflicting directions or actions detected in one phrase. Please issue a single clear command."
                        if language == SupportedLanguage.EN
                        else "تم اكتشاف اتجاهين أو فعلين متعارضين في نفس العبارة. يرجى قول أمر واحد واضح."
                    ),
                )

        matched_phrases: dict[ProvisionalCommandName, str] = {}
        padded = f" {normalized} "

        # Exact normalized match first
        for cmd, phrases in _NORMALIZED_PHRASE_INDEX.items():
            if normalized in phrases:
                matched_phrases[cmd] = normalized

        if not matched_phrases:
            for cmd, phrases in _NORMALIZED_PHRASE_INDEX.items():
                for phrase in phrases:
                    if f" {phrase} " in padded:
                        matched_phrases[cmd] = phrase
                        break

        if len(matched_phrases) > 1:
            dominant = {
                cmd: p
                for cmd, p in matched_phrases.items()
                if not any(
                    other_cmd != cmd
                    and len(other_p) > len(p)
                    and f" {p} " in f" {other_p} "
                    for other_cmd, other_p in matched_phrases.items()
                )
            }
            if dominant:
                matched_phrases = dominant

        matched_commands = list(matched_phrases.keys())

        tokens = frozenset(normalized.split())
        if tokens & _PEN_OBJECT_TOKENS:
            has_pick = bool(tokens & _PICK_ACTION_TOKENS)
            has_place = bool(tokens & _PLACE_ACTION_TOKENS)
            if has_pick and not has_place and set(matched_commands) <= {
                ProvisionalCommandName.CLOSE_GRIPPER,
                ProvisionalCommandName.PICK_OBJECT,
            }:
                matched_commands = [ProvisionalCommandName.PICK_OBJECT]
            elif has_place and not has_pick and set(matched_commands) <= {
                ProvisionalCommandName.OPEN_GRIPPER,
                ProvisionalCommandName.PLACE_OBJECT,
            }:
                matched_commands = [ProvisionalCommandName.PLACE_OBJECT]

        if len(matched_commands) > 1:
            return InterpretationOutcome(
                status=InterpretationStatus.AMBIGUOUS,
                normalized_transcript=normalized,
                command=None,
                explanation=(
                    f"Ambiguous phrase matched multiple commands ({', '.join(c.value for c in matched_commands)}). Please say one command at a time."
                    if language == SupportedLanguage.EN
                    else f"العبارة غير واضحة وتطابق أكثر من أمر ({', '.join(c.value for c in matched_commands)}). يرجى قول أمر واحد فقط."
                ),
                candidates=tuple(matched_commands),
            )

        if len(matched_commands) == 1:
            matched = matched_commands[0]
            return InterpretationOutcome(
                status=InterpretationStatus.VALID,
                normalized_transcript=normalized,
                command=matched,
                explanation=(
                    f"Matched '{transcript.strip()}' to provisional command {matched.value}."
                    if language == SupportedLanguage.EN
                    else f"تم تفسير '{transcript.strip()}' إلى الأمر المؤقت {matched.value}."
                ),
            )

        if normalized in _INCOMPLETE_TOKENS:
            return InterpretationOutcome(
                status=InterpretationStatus.UNRECOGNIZED,
                normalized_transcript=normalized,
                command=None,
                explanation=(
                    "Incomplete command: please specify direction or target (e.g. 'move left' or 'open gripper')."
                    if language == SupportedLanguage.EN
                    else "الأمر غير مكتمل: يرجى تحديد الاتجاه أو العنصر (مثل: حرك لليسار أو افتح الماسك)."
                ),
            )

        return InterpretationOutcome(
            status=InterpretationStatus.UNRECOGNIZED,
            normalized_transcript=normalized,
            command=None,
            explanation=(
                "Could not map phrase to any supported provisional command. Try again or edit the text manually."
                if language == SupportedLanguage.EN
                else "تعذر ربط العبارة بأي أمر مدعوم. حاول مرة أخرى أو عدّل النص يدوياً."
            ),
        )
