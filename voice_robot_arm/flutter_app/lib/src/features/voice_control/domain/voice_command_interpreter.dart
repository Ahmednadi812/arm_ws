import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/command_models.dart';

class LocalInterpretationResult {
  final InterpretationStatus status;
  final String normalizedTranscript;
  final String? command;
  final String explanation;
  final List<String> candidates;

  const LocalInterpretationResult({
    required this.status,
    required this.normalizedTranscript,
    required this.command,
    required this.explanation,
    this.candidates = const [],
  });
}

/// Deterministic allowlist-only interpreter matching backend rules.
///
/// Only maps recognized phrases to commands already present in the allowlist
/// returned by the backend (never invents commands, joint angles, or code).
class VoiceCommandInterpreter {
  static const List<String> defaultAllowlist = [
    'MOVE_LEFT',
    'MOVE_RIGHT',
    'MOVE_UP',
    'MOVE_DOWN',
    'MOVE_FORWARD',
    'MOVE_BACKWARD',
    'OPEN_GRIPPER',
    'CLOSE_GRIPPER',
    'HOME',
    'STOP',
  ];

  static final RegExp _arabicDiacritics = RegExp(r'[\u064B-\u065F\u0670\u0640]');
  static final RegExp _punctuation = RegExp(r'[^\w\s\u0600-\u06FF]');
  static final RegExp _whitespace = RegExp(r'\s+');
  static final RegExp _digits = RegExp(r'[\d\u0660-\u0669]');

  static const List<String> _negationTerms = [
    'dont',
    "don't",
    'do not',
    'not',
    'never',
    'cancel',
    'undo',
    'لا',
    'مش',
    'متحركش',
    'ماتحركش',
    'متفتحش',
    'ماتفتحش',
    'متقفلش',
    'ماتقفلش',
    'بلاش',
  ];

  static const List<String> _unsupportedTerms = [
    'degree',
    'degrees',
    'angle',
    'angles',
    'joint',
    'joints',
    'motor',
    'motors',
    'pwm',
    'speed',
    'velocity',
    'cm',
    'mm',
    'meter',
    'meters',
    'percent',
    'rotate',
    'spin',
    'pick up',
    'pickup',
    'place',
    'drop',
    'wave',
    'calibrate',
    'gcode',
    'ros',
    'arduino',
    'درجه',
    'درجات',
    'زاويه',
    'زوايا',
    'مفصل',
    'مفاصل',
    'موتور',
    'مواتير',
    'محرك',
    'سرعه',
    'سنتي',
    'سم',
    'ملي',
    'متر',
    'بالميه',
    'دور',
    'التقط',
    'شيل',
    'حط',
    'معايره',
  ];

  static const List<(List<String>, List<String>)> _conflictingPairs = [
    (
      ['open', 'release', 'افتح', 'وافتح', 'فك', 'وفك'],
      ['close', 'grab', 'grip', 'اقفل', 'واقفل', 'اغلق', 'واغلق', 'امسك', 'وامسك'],
    ),
    (
      ['left', 'يسار', 'لليسار', 'شمال', 'وشمال'],
      ['right', 'يمين', 'لليمين', 'ويمين'],
    ),
    (
      ['up', 'فوق', 'لفوق', 'اعلي', 'للاعلي'],
      ['down', 'تحت', 'لتحت', 'اسفل', 'للاسفل'],
    ),
    (
      ['forward', 'امام', 'للامام', 'قدام', 'لقدام'],
      ['back', 'backward', 'خلف', 'للخلف', 'ورا', 'لورا'],
    ),
  ];

  static const Set<String> _incompleteTokens = {
    'move',
    'go',
    'arm',
    'robot',
    'open',
    'close',
    'gripper',
    'حرك',
    'الذراع',
    'الروبوت',
    'افتح',
    'اقفل',
    'اغلق',
    'الماسك',
    'الجريبر',
    'القبضه',
  };

  static const Map<String, List<String>> _commandPhrases = {
    'MOVE_LEFT': [
      'move left',
      'move arm left',
      'move the arm left',
      'move the arm to the left',
      'move to the left',
      'go left',
      'shift left',
      'turn left',
      'left',
      'حرك الذراع لليسار',
      'حرك الذراع يسار',
      'حرك لليسار',
      'حرك يسار',
      'اتجه لليسار',
      'لليسار',
      'يسار',
      'حرك شمال',
      'لف شمال',
      'روح شمال',
      'حود شمال',
      'وديه شمال',
      'شمال',
    ],
    'MOVE_RIGHT': [
      'move right',
      'move arm right',
      'move the arm right',
      'move the arm to the right',
      'move to the right',
      'go right',
      'shift right',
      'turn right',
      'right',
      'حرك الذراع لليمين',
      'حرك الذراع يمين',
      'حرك لليمين',
      'حرك يمين',
      'اتجه لليمين',
      'لليمين',
      'يمين',
      'لف يمين',
      'روح يمين',
      'حود يمين',
      'وديه يمين',
    ],
    'MOVE_UP': [
      'move up',
      'move arm up',
      'move the arm up',
      'go up',
      'raise arm',
      'raise the arm',
      'lift up',
      'up',
      'حرك للاعلي',
      'حرك اعلي',
      'ارفع الذراع',
      'ارفع لفوق',
      'اطلع لفوق',
      'طلع لفوق',
      'للاعلي',
      'لفوق',
      'فوق',
    ],
    'MOVE_DOWN': [
      'move down',
      'move arm down',
      'move the arm down',
      'go down',
      'lower arm',
      'lower the arm',
      'down',
      'حرك للاسفل',
      'حرك اسفل',
      'نزل الذراع',
      'نزل لتحت',
      'انزل لتحت',
      'للاسفل',
      'لتحت',
      'تحت',
    ],
    'MOVE_FORWARD': [
      'move forward',
      'move arm forward',
      'move the arm forward',
      'go forward',
      'push forward',
      'forward',
      'حرك للامام',
      'حرك امام',
      'اطلع لقدام',
      'روح قدام',
      'حرك قدام',
      'للامام',
      'لقدام',
      'قدام',
    ],
    'MOVE_BACKWARD': [
      'move backward',
      'move arm backward',
      'move the arm backward',
      'move back',
      'go back',
      'go backward',
      'backward',
      'back',
      'حرك للخلف',
      'رجع الذراع للخلف',
      'رجع للخلف',
      'ارجع للخلف',
      'ارجع لورا',
      'رجع لورا',
      'للخلف',
      'لورا',
      'ورا',
    ],
    'OPEN_GRIPPER': [
      'open gripper',
      'open the gripper',
      'open hand',
      'open the hand',
      'release gripper',
      'release',
      'افتح الماسك',
      'افتح الجريبر',
      'افتح القبضه',
      'افتح الكماشه',
      'افتح الايد',
      'افتح ايد الروبوت',
      'فك الماسك',
      'سيب',
    ],
    'CLOSE_GRIPPER': [
      'close gripper',
      'close the gripper',
      'close hand',
      'close the hand',
      'grab',
      'grip',
      'اقفل الماسك',
      'اغلق الماسك',
      'اقفل الجريبر',
      'اغلق الجريبر',
      'اقفل القبضه',
      'اغلق القبضه',
      'اقفل الكماشه',
      'اقفل الايد',
      'امسك',
      'اقبض',
    ],
    'HOME': [
      'home',
      'go home',
      'return home',
      'return to home',
      'reset position',
      'home position',
      'نقطه البدايه',
      'ارجع للبدايه',
      'رجع للبدايه',
      'وضع البدايه',
      'الوضع الاصلي',
      'ارجع للوضع الاصلي',
      'البيت',
      'هوم',
    ],
    'STOP': [
      'stop',
      'emergency stop',
      'halt',
      'abort',
      'freeze',
      'توقف',
      'ايقاف طارئ',
      'ايقاف',
      'وقف الذراع',
      'وقف',
      'اقف',
      'قف',
      'استوب',
    ],
  };

  static String normalize(String input) {
    var cleaned = input.trim().toLowerCase();
    cleaned = cleaned.replaceAll(_arabicDiacritics, '');
    cleaned = cleaned
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .replaceAll('_', ' ');
    cleaned = cleaned.replaceAll(_punctuation, ' ');
    return cleaned.replaceAll(_whitespace, ' ').trim();
  }

  static bool _containsAny(String normalized, List<String> terms) {
    final padded = ' $normalized ';
    return terms.any((term) => padded.contains(' ${normalize(term)} '));
  }

  LocalInterpretationResult interpret({
    required String transcript,
    required AppLanguage language,
    Set<String>? allowlist,
  }) {
    final isAr = language == AppLanguage.ar;
    final activeAllowlist = (allowlist != null && allowlist.isNotEmpty)
        ? allowlist
        : defaultAllowlist.toSet();
    final normalized = normalize(transcript);

    if (normalized.isEmpty) {
      return LocalInterpretationResult(
        status: InterpretationStatus.unrecognized,
        normalizedTranscript: '',
        command: null,
        explanation: isAr
            ? 'لم يتم اكتشاف أي نص أو أمر منطوق.'
            : 'No spoken or typed command text was detected.',
      );
    }

    if (_containsAny(normalized, _negationTerms)) {
      return LocalInterpretationResult(
        status: InterpretationStatus.ambiguous,
        normalizedTranscript: normalized,
        command: null,
        explanation: isAr
            ? 'تم اكتشاف نفي أو تراجع؛ لم يتم قبول أي أمر حرصاً على الأمان.'
            : 'Negation detected; no motion command was matched for safety.',
      );
    }

    if (_digits.hasMatch(transcript) || _containsAny(normalized, _unsupportedTerms)) {
      return LocalInterpretationResult(
        status: InterpretationStatus.unsupported,
        normalizedTranscript: normalized,
        command: null,
        explanation: isAr
            ? 'الزوايا أو المسافات الرقمية أو المفاصل غير مدعومة في قائمة الأوامر الحالية.'
            : 'Numeric angles, distances, joint indices, or unsupported actions are not in the allowlist.',
      );
    }

    for (final (groupA, groupB) in _conflictingPairs) {
      if (_containsAny(normalized, groupA) && _containsAny(normalized, groupB)) {
        return LocalInterpretationResult(
          status: InterpretationStatus.ambiguous,
          normalizedTranscript: normalized,
          command: null,
          explanation: isAr
              ? 'العبارة تحتوي على اتجاهين أو فعلين متعارضين. يرجى قول أمر واحد واضح.'
              : 'Conflicting directions or actions detected. Please issue one command at a time.',
        );
      }
    }

    final matched = <String>[];
    final padded = ' $normalized ';
    for (final entry in _commandPhrases.entries) {
      if (!activeAllowlist.contains(entry.key)) continue;
      final normalizedPhrases = entry.value.map(normalize).toList();
      if (normalizedPhrases.contains(normalized) ||
          normalize(entry.key) == normalized ||
          normalizedPhrases.any((p) => padded.contains(' $p '))) {
        matched.add(entry.key);
      }
    }

    if (matched.length > 1) {
      return LocalInterpretationResult(
        status: InterpretationStatus.ambiguous,
        normalizedTranscript: normalized,
        command: null,
        candidates: matched,
        explanation: isAr
            ? 'العبارة غامضة وتطابق أكثر من أمر (${matched.join(', ')}).'
            : 'Ambiguous phrase matched multiple commands (${matched.join(', ')}).',
      );
    }

    if (matched.length == 1) {
      final cmd = matched.first;
      return LocalInterpretationResult(
        status: InterpretationStatus.valid,
        normalizedTranscript: normalized,
        command: cmd,
        explanation: isAr
            ? 'تمت مطابقة "${transcript.trim()}" مع الأمر المعتمد $cmd.'
            : 'Matched "${transcript.trim()}" to allowlisted command $cmd.',
      );
    }

    if (_incompleteTokens.contains(normalized)) {
      return LocalInterpretationResult(
        status: InterpretationStatus.unrecognized,
        normalizedTranscript: normalized,
        command: null,
        explanation: isAr
            ? 'الأمر غير مكتمل؛ حدد الاتجاه أو العنصر (مثل: حرك لليسار أو افتح الماسك).'
            : 'Incomplete phrase: specify a direction or target (e.g. "move left" or "open gripper").',
      );
    }

    return LocalInterpretationResult(
      status: InterpretationStatus.unrecognized,
      normalizedTranscript: normalized,
      command: null,
      explanation: isAr
          ? 'العبارة غير مفهومة أو غير مدعومة. جرّب التحدث بوضوح أو عدّل النص يدوياً.'
          : 'Unrecognized command phrase. Try again or edit the text manually.',
    );
  }
}
