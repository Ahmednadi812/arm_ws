enum MicPermissionState {
  unknown,
  granted,
  denied,
  permanentlyDenied,
}

enum SpeechSessionPhase {
  idle,
  requestingPermission,
  initializing,
  listening,
  processing,
  recognized,
  cancelled,
  error,
}

enum SpeechErrorType {
  permissionDenied,
  permissionPermanentlyDenied,
  serviceUnavailable,
  noSpeechDetected,
  timeout,
  unsupportedLanguage,
  networkError,
  audioError,
  unknown,
}

class SpeechFailure {
  final SpeechErrorType type;
  final String rawCode;
  final String messageEn;
  final String messageAr;

  const SpeechFailure({
    required this.type,
    required this.rawCode,
    required this.messageEn,
    required this.messageAr,
  });

  String localizedMessage(bool isArabic) => isArabic ? messageAr : messageEn;
}

class SpeechLocaleInfo {
  final String localeId;
  final String name;

  const SpeechLocaleInfo({required this.localeId, required this.name});
}

class SpeechTranscriptEvent {
  final String recognizedWords;
  final bool finalResult;

  const SpeechTranscriptEvent({
    required this.recognizedWords,
    required this.finalResult,
  });
}
