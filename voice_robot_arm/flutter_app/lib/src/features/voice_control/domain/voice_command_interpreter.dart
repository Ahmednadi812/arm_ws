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
    'WAKE_UP',
    'PICK_OBJECT',
    'PLACE_OBJECT',
    'SLEEP',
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

  static const Set<String> _penObjectTokens = {
    'pen',
    'pin',
    'pan',
    'pens',
    'pins',
    'object',
    'قلم',
    'القلم',
    'الشيء',
    'الجسم',
  };

  static const Set<String> _pickActionTokens = {
    'grab',
    'grip',
    'pick',
    'pickup',
    'hold',
    'take',
    'get',
    'امسك',
    'التقط',
    'شيل',
    'هات',
    'ناولني',
    'خد',
  };

  static const Set<String> _placeActionTokens = {
    'place',
    'drop',
    'release',
    'leave',
    'put',
    'سيب',
    'حط',
    'ضع',
    'اترك',
    'نزل',
    'فك',
  };

  static const Set<String> _gripperObjectTokens = {
    'gripper',
    'hand',
    'الماسك',
    'القبضه',
    'الكماشه',
    'الايد',
    'اليد',
    'ايد',
    'يد',
  };

  static const Set<String> _openGripperVerbs = {
    'open',
    'release',
    'unlock',
    'loosen',
    'unclamp',
    'افتح',
    'فك',
    'سيب',
    'حرر',
  };

  static const Set<String> _closeGripperVerbs = {
    'close',
    'shut',
    'clamp',
    'lock',
    'squeeze',
    'tighten',
    'اقفل',
    'اغلق',
    'ضم',
    'امسك',
    'اقبض',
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
    'WAKE_UP': [
      'wake up',
      'wakeup',
      'weekup',
      'wake',
      'get ready',
      'ready position',
      'stand by',
      'task zero',
      'اصحي',
      'استيقظ',
      'صحصح',
      'استعد',
      'وضع الاستعداد',
      'خليك جاهز',
      'تاسك صفر',
      'مهمه صفر',
    ],
    'PICK_OBJECT': [
      'pick pen',
      'pick the pen',
      'pick a pen',
      'pick pin',
      'pick the pin',
      'pick a pin',
      'pick up',
      'pick up pen',
      'pick up the pen',
      'pick up a pen',
      'pick up pin',
      'pick up the pin',
      'pick up a pin',
      'pickup',
      'pickup pen',
      'pickup pin',
      'grip pen',
      'grip the pen',
      'grip a pen',
      'grip pin',
      'grip the pin',
      'grip a pin',
      'grip object',
      'grab pen',
      'grab the pen',
      'grab a pen',
      'grab pin',
      'grab the pin',
      'grab a pin',
      'grab pan',
      'grab object',
      'pick object',
      'hold pen',
      'hold the pen',
      'hold a pen',
      'hold pin',
      'hold the pin',
      'take pen',
      'take the pen',
      'take a pen',
      'take pin',
      'take the pin',
      'get pen',
      'get the pen',
      'get pin',
      'get the pin',
      'task one',
      'امسك القلم',
      'امسك قلم',
      'التقط القلم',
      'التقط قلم',
      'التقط',
      'شيل القلم',
      'شيل قلم',
      'شيل',
      'هات القلم',
      'هات قلم',
      'ناولني القلم',
      'خد القلم',
      'خد قلم',
      'امسك الشيء',
      'امسك الجسم',
      'التقط الجسم',
      'وضع الالتقاط',
      'تاسك واحد',
      'مهمه واحد',
    ],
    'PLACE_OBJECT': [
      'place',
      'place pen',
      'place the pen',
      'place a pen',
      'place pin',
      'place the pin',
      'place a pin',
      'put down',
      'put down pen',
      'put down the pen',
      'put down a pen',
      'put down pin',
      'put down the pin',
      'put down a pin',
      'drop pen',
      'drop the pen',
      'drop a pen',
      'drop pin',
      'drop the pin',
      'drop a pin',
      'release pen',
      'release the pen',
      'release a pen',
      'release pin',
      'release the pin',
      'release a pin',
      'leave pen',
      'leave a pen',
      'leave the pen',
      'leave pin',
      'leave the pin',
      'task three',
      'حط القلم',
      'حط قلم',
      'ضع القلم',
      'ضع قلم',
      'سيب القلم',
      'سيب قلم',
      'اترك القلم',
      'اترك قلم',
      'نزل القلم',
      'نزل قلم',
      'فك القلم',
      'فك قلم',
      'وضع الافلات',
      'حط الشيء',
      'تاسك تلاته',
      'تاسك ثلاثه',
      'مهمه تلاته',
      'مهمه ثلاثه',
    ],
    'SLEEP': [
      'sleep',
      'go to sleep',
      'sleep mode',
      'sleep position',
      'rest mode',
      'park arm',
      'stand down',
      'task two',
      'نام',
      'نيم الذراع',
      'وضع النوم',
      'روح نام',
      'استريح',
      'وضع الراحه',
      'تاسك اتنين',
      'تاسك اثنين',
      'مهمه اتنين',
      'مهمه اثنين',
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

  static const Map<String, String> _exactTaskDigitMap = {
    'task 0': 'WAKE_UP',
    'task 1': 'PICK_OBJECT',
    'task 2': 'SLEEP',
    'task 3': 'PLACE_OBJECT',
    'تاسك 0': 'WAKE_UP',
    'تاسك 1': 'PICK_OBJECT',
    'تاسك 2': 'SLEEP',
    'تاسك 3': 'PLACE_OBJECT',
    'مهمه 0': 'WAKE_UP',
    'مهمه 1': 'PICK_OBJECT',
    'مهمه 2': 'SLEEP',
    'مهمه 3': 'PLACE_OBJECT',
  };

  static String normalize(String input) {
    var cleaned = input.trim().toLowerCase();
    cleaned = cleaned.replaceAll(_arabicDiacritics, '');
    const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
    for (var i = 0; i < arabicDigits.length; i++) {
      cleaned = cleaned.replaceAll(arabicDigits[i], '$i');
    }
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

  static const List<(String, String)> _multiwordRepairs = [
    ('week up', 'wake up'),
    ('weak up', 'wake up'),
    ('for word', 'forward'),
    ('back word', 'backward'),
    ('pick it up', 'pick up'),
    ('put it down', 'put down'),
  ];

  static const Map<String, String> _tokenAliases = {
    // Gripper EN
    'grapper': 'gripper',
    'grappers': 'gripper',
    'grabber': 'gripper',
    'grabbers': 'gripper',
    'griper': 'gripper',
    'gripers': 'gripper',
    'grippers': 'gripper',
    'creeper': 'gripper',
    'clipper': 'gripper',
    'claw': 'gripper',
    'claws': 'gripper',
    'clamp': 'gripper',
    'jaw': 'gripper',
    'jaws': 'gripper',
    'pincer': 'gripper',
    'pincers': 'gripper',
    'pliers': 'gripper',
    // Gripper AR
    'جريبر': 'الماسك',
    'الجريبر': 'الماسك',
    'جرابر': 'الماسك',
    'الجرابر': 'الماسك',
    'قريبر': 'الماسك',
    'القريبر': 'الماسك',
    'كريبر': 'الماسك',
    'الكريبر': 'الماسك',
    'غريبر': 'الماسك',
    'الغريبر': 'الماسك',
    'ماسك': 'الماسك',
    'قبضه': 'الماسك',
    'كماشه': 'الماسك',
    'ملقاط': 'الماسك',
    'الملقاط': 'الماسك',
    // Pen EN
    'pin': 'pen',
    'pins': 'pen',
    'pan': 'pen',
    'ben': 'pen',
    'pens': 'pen',
    'pencil': 'pen',
    'marker': 'pen',
    'stylus': 'pen',
    // Pen AR
    'قلم': 'القلم',
    'البن': 'القلم',
    'الالم': 'القلم',
    'قلمه': 'القلم',
    // Directions / Wake / Stop
    'write': 'right',
    'rite': 'right',
    'wright': 'right',
    'rightward': 'right',
    'rightwards': 'right',
    'leftward': 'left',
    'leftwards': 'left',
    'forwards': 'forward',
    'foreword': 'forward',
    'backwards': 'backward',
    'upward': 'up',
    'upwards': 'up',
    'downward': 'down',
    'downwards': 'down',
    'weekup': 'wakeup',
    'ستوب': 'استوب',
    // Conjugated Arabic verbs
    'تفتح': 'افتح',
    'نفتح': 'افتح',
    'تفك': 'فك',
    'تقفل': 'اقفل',
    'نقفل': 'اقفل',
    'تغلق': 'اغلق',
    'تمسك': 'امسك',
    'تلتقط': 'التقط',
    'تشيل': 'شيل',
    'تسيب': 'سيب',
    'تحط': 'حط',
    'تضع': 'ضع',
    'تترك': 'اترك',
    'تنزل': 'نزل',
    'ترفع': 'ارفع',
    'تطلع': 'اطلع',
    'ترجع': 'ارجع',
    'تحرك': 'حرك',
    'تقف': 'قف',
  };

  static const List<String> _fuzzyTargets = [
    'gripper',
    'forward',
    'backward',
    'release',
    'emergency',
    'wakeup',
    'pickup',
    'object',
    'return',
    'الماسك',
    'الذراع',
    'لليسار',
    'لليمين',
    'للاعلي',
    'للاسفل',
    'للامام',
    'للخلف',
    'البدايه',
    'الاستعداد',
    'الالتقاط',
    'الافلات',
    'الراحه',
    'استيقظ',
  ];

  static final Set<String> _knownSafeTokens = {
    for (final phrases in _commandPhrases.values)
      for (final phrase in phrases)
        ...normalize(phrase).split(' ').where((t) => t.isNotEmpty),
    for (final term in _negationTerms)
      ...normalize(term).split(' ').where((t) => t.isNotEmpty),
    for (final term in _unsupportedTerms)
      ...normalize(term).split(' ').where((t) => t.isNotEmpty),
    ..._exactTaskDigitMap.keys.expand((k) => k.split(' ')),
  };

  static bool _isEditDistanceOne(String a, String b) {
    if (a == b) return false;
    var la = a.length;
    var lb = b.length;
    if ((la - lb).abs() > 1) return false;
    if (la == lb) {
      var diffs = 0;
      for (var i = 0; i < la; i++) {
        if (a.codeUnitAt(i) != b.codeUnitAt(i)) {
          diffs++;
          if (diffs > 1) return false;
        }
      }
      return diffs == 1;
    }
    var shortStr = a;
    var longStr = b;
    if (la > lb) {
      shortStr = b;
      longStr = a;
      la = shortStr.length;
      lb = longStr.length;
    }
    var i = 0;
    var j = 0;
    var diffs = 0;
    while (i < la && j < lb) {
      if (shortStr.codeUnitAt(i) == longStr.codeUnitAt(j)) {
        i++;
        j++;
      } else {
        diffs++;
        if (diffs > 1) return false;
        j++;
      }
    }
    return true;
  }

  static String canonicalize(String normalized) {
    if (normalized.isEmpty) return normalized;
    var text = ' $normalized ';
    for (final (bad, good) in _multiwordRepairs) {
      if (text.contains(' $bad ')) {
        text = text.replaceAll(' $bad ', ' $good ');
      }
    }
    final outTokens = <String>[];
    for (final tok in text.trim().split(' ')) {
      if (tok.isEmpty) continue;
      final mapped = _tokenAliases[tok];
      if (mapped != null) {
        outTokens.add(mapped);
        continue;
      }
      if (tok.length >= 5 && !_knownSafeTokens.contains(tok)) {
        final matches = _fuzzyTargets
            .where((target) => _isEditDistanceOne(tok, target))
            .toList();
        if (matches.length == 1) {
          outTokens.add(matches.first);
          continue;
        }
      }
      outTokens.add(tok);
    }
    return outTokens.join(' ');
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
    final rawNormalized = normalize(transcript);

    if (rawNormalized.isEmpty) {
      return LocalInterpretationResult(
        status: InterpretationStatus.unrecognized,
        normalizedTranscript: '',
        command: null,
        explanation: isAr
            ? 'لم يتم اكتشاف أي نص أو أمر منطوق.'
            : 'No spoken or typed command text was detected.',
      );
    }

    final normalized = canonicalize(rawNormalized);

    if (_containsAny(rawNormalized, _negationTerms) ||
        _containsAny(normalized, _negationTerms)) {
      return LocalInterpretationResult(
        status: InterpretationStatus.ambiguous,
        normalizedTranscript: normalized,
        command: null,
        explanation: isAr
            ? 'تم اكتشاف نفي أو تراجع؛ لم يتم قبول أي أمر حرصاً على الأمان.'
            : 'Negation detected; no motion command was matched for safety.',
      );
    }

    final exactTask = _exactTaskDigitMap[normalized];
    if (exactTask != null && activeAllowlist.contains(exactTask)) {
      return LocalInterpretationResult(
        status: InterpretationStatus.valid,
        normalizedTranscript: normalized,
        command: exactTask,
        explanation: isAr
            ? 'تمت مطابقة "${transcript.trim()}" مع الأمر المعتمد $exactTask.'
            : 'Matched "${transcript.trim()}" to allowlisted command $exactTask.',
      );
    }

    if (_digits.hasMatch(transcript) ||
        _containsAny(rawNormalized, _unsupportedTerms) ||
        _containsAny(normalized, _unsupportedTerms)) {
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

    final matchedPhrases = <String, String>{};
    final padded = ' $normalized ';
    for (final entry in _commandPhrases.entries) {
      if (!activeAllowlist.contains(entry.key)) continue;
      final normalizedPhrases = entry.value.map(normalize).toList()
        ..sort((a, b) => b.length.compareTo(a.length));
      if (normalizedPhrases.contains(normalized) ||
          normalize(entry.key) == normalized) {
        matchedPhrases[entry.key] = normalized;
      } else {
        for (final p in normalizedPhrases) {
          if (padded.contains(' $p ')) {
            matchedPhrases[entry.key] = p;
            break;
          }
        }
      }
    }

    if (matchedPhrases.length > 1) {
      final dominant = <String, String>{};
      for (final entry in matchedPhrases.entries) {
        final isSubsumed = matchedPhrases.entries.any(
          (other) =>
              other.key != entry.key &&
              other.value.length > entry.value.length &&
              ' ${other.value} '.contains(' ${entry.value} '),
        );
        if (!isSubsumed) {
          dominant[entry.key] = entry.value;
        }
      }
      if (dominant.isNotEmpty) {
        matchedPhrases
          ..clear()
          ..addAll(dominant);
      }
    }

    var matched = matchedPhrases.keys.toList();

    final tokens = normalized.split(' ').toSet();
    if (tokens.any(_penObjectTokens.contains)) {
      final hasPick = tokens.any(_pickActionTokens.contains);
      final hasPlace = tokens.any(_placeActionTokens.contains);
      if (hasPick &&
          !hasPlace &&
          matched.every((c) => c == 'CLOSE_GRIPPER' || c == 'PICK_OBJECT') &&
          activeAllowlist.contains('PICK_OBJECT')) {
        matched = ['PICK_OBJECT'];
      } else if (hasPlace &&
          !hasPick &&
          matched.every((c) => c == 'OPEN_GRIPPER' || c == 'PLACE_OBJECT') &&
          activeAllowlist.contains('PLACE_OBJECT')) {
        matched = ['PLACE_OBJECT'];
      }
    } else if (tokens.any(_gripperObjectTokens.contains)) {
      final hasOpen = tokens.any(_openGripperVerbs.contains);
      final hasClose = tokens.any(_closeGripperVerbs.contains);
      if (hasOpen &&
          !hasClose &&
          matched.every((c) => c == 'OPEN_GRIPPER') &&
          activeAllowlist.contains('OPEN_GRIPPER')) {
        matched = ['OPEN_GRIPPER'];
      } else if (hasClose &&
          !hasOpen &&
          matched.every((c) => c == 'CLOSE_GRIPPER') &&
          activeAllowlist.contains('CLOSE_GRIPPER')) {
        matched = ['CLOSE_GRIPPER'];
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
      final repairedNoteEn =
          normalized != rawNormalized ? " (auto-corrected to '$normalized')" : '';
      final repairedNoteAr =
          normalized != rawNormalized ? " (تم تصحيح النطق تلقائياً إلى '$normalized')" : '';
      return LocalInterpretationResult(
        status: InterpretationStatus.valid,
        normalizedTranscript: normalized,
        command: cmd,
        explanation: isAr
            ? 'تمت مطابقة "${transcript.trim()}"$repairedNoteAr مع الأمر المعتمد $cmd.'
            : 'Matched "${transcript.trim()}"$repairedNoteEn to allowlisted command $cmd.',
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
