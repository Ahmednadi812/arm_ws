import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/speech_models.dart';

abstract interface class PermissionService {
  Future<MicPermissionState> checkMicrophonePermission();
  Future<MicPermissionState> requestMicrophonePermission();
  Future<bool> openSystemSettings();
}

class PermissionHandlerService implements PermissionService {
  @override
  Future<MicPermissionState> checkMicrophonePermission() async {
    final status = await Permission.microphone.status;
    return _mapStatus(status);
  }

  @override
  Future<MicPermissionState> requestMicrophonePermission() async {
    final status = await Permission.microphone.request();
    return _mapStatus(status);
  }

  @override
  Future<bool> openSystemSettings() => openAppSettings();

  MicPermissionState _mapStatus(PermissionStatus status) {
    if (status.isGranted || status.isLimited) {
      return MicPermissionState.granted;
    }
    if (status.isPermanentlyDenied || status.isRestricted) {
      return MicPermissionState.permanentlyDenied;
    }
    return MicPermissionState.denied;
  }
}

class SpeechInitResult {
  final bool available;
  final List<SpeechLocaleInfo> locales;

  const SpeechInitResult({required this.available, required this.locales});
}

abstract interface class SpeechRecognitionService {
  Future<SpeechInitResult> initialize({
    required void Function(SpeechTranscriptEvent event) onResult,
    required void Function(String status) onStatus,
    required void Function(SpeechFailure failure) onError,
    required void Function(double level) onSoundLevel,
  });

  Future<void> startListening({
    required String localeId,
    required bool preferOffline,
  });

  Future<void> stopListening();
  Future<void> cancelListening();
  String? resolveBestLocaleId(
    AppLanguage language,
    List<SpeechLocaleInfo> availableLocales,
  );
}

class AndroidSpeechToTextService implements SpeechRecognitionService {
  final SpeechToText _speech;
  void Function(SpeechTranscriptEvent event)? _onResult;
  void Function(String status)? _onStatus;
  void Function(SpeechFailure failure)? _onError;
  void Function(double level)? _onSoundLevel;

  AndroidSpeechToTextService({SpeechToText? speech})
      : _speech = speech ?? SpeechToText();

  @override
  Future<SpeechInitResult> initialize({
    required void Function(SpeechTranscriptEvent event) onResult,
    required void Function(String status) onStatus,
    required void Function(SpeechFailure failure) onError,
    required void Function(double level) onSoundLevel,
  }) async {
    _onResult = onResult;
    _onStatus = onStatus;
    _onError = onError;
    _onSoundLevel = onSoundLevel;

    final available = await _speech.initialize(
      onStatus: (status) => _onStatus?.call(status),
      onError: (error) => _onError?.call(mapSpeechError(error)),
      options: [SpeechToText.androidNoBluetooth],
    );

    if (!available) {
      return const SpeechInitResult(available: false, locales: []);
    }

    final rawLocales = await _speech.locales();
    final mappedLocales = rawLocales
        .map((l) => SpeechLocaleInfo(localeId: l.localeId, name: l.name))
        .toList();
    return SpeechInitResult(available: true, locales: mappedLocales);
  }

  @override
  Future<void> startListening({
    required String localeId,
    required bool preferOffline,
  }) async {
    await _speech.listen(
      onResult: (SpeechRecognitionResult result) {
        _onResult?.call(
          SpeechTranscriptEvent(
            recognizedWords: result.recognizedWords,
            finalResult: result.finalResult,
          ),
        );
      },
      onSoundLevelChange: (double level) => _onSoundLevel?.call(level),
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        partialResults: true,
        onDevice: preferOffline,
        cancelOnError: true,
        listenMode: ListenMode.confirmation,
        listenFor: const Duration(seconds: 20),
        pauseFor: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Future<void> stopListening() async {
    await _speech.stop();
  }

  @override
  Future<void> cancelListening() async {
    await _speech.cancel();
  }

  @override
  String? resolveBestLocaleId(
    AppLanguage language,
    List<SpeechLocaleInfo> availableLocales,
  ) {
    if (availableLocales.isEmpty) {
      return null;
    }

    String norm(String id) => id.trim().toLowerCase().replaceAll('-', '_');

    if (language == AppLanguage.ar) {
      for (final item in availableLocales) {
        if (norm(item.localeId) == 'ar_eg') {
          return item.localeId;
        }
      }
      for (final item in availableLocales) {
        final n = norm(item.localeId);
        if (n == 'ar' || n.startsWith('ar_')) {
          return item.localeId;
        }
      }
      return null;
    }

    for (final item in availableLocales) {
      if (norm(item.localeId) == 'en_us') {
        return item.localeId;
      }
    }
    for (final item in availableLocales) {
      final n = norm(item.localeId);
      if (n == 'en' || n.startsWith('en_')) {
        return item.localeId;
      }
    }
    return null;
  }

  static SpeechFailure mapSpeechError(SpeechRecognitionError error) {
    final msg = error.errorMsg.toLowerCase();
    if (msg.contains('permission')) {
      return SpeechFailure(
        type: SpeechErrorType.permissionDenied,
        rawCode: error.errorMsg,
        messageEn: 'Microphone permission is required for voice commands.',
        messageAr: 'إذن الميكروفون مطلوب لاستخدام الأوامر الصوتية.',
      );
    }
    if (msg.contains('no_match')) {
      return SpeechFailure(
        type: SpeechErrorType.noSpeechDetected,
        rawCode: error.errorMsg,
        messageEn: 'No clear speech was detected. Please try again or type the command.',
        messageAr: 'لم يتم التعرف على كلام واضح. حاول مجدداً أو اكتب الأمر يدوياً.',
      );
    }
    if (msg.contains('speech_timeout')) {
      return SpeechFailure(
        type: SpeechErrorType.timeout,
        rawCode: error.errorMsg,
        messageEn: 'Listening timed out before a command was heard.',
        messageAr: 'انتهت مهلة الاستماع قبل سماع أي أمر.',
      );
    }
    if (msg.contains('language_not_supported') || msg.contains('language_unavailable')) {
      return SpeechFailure(
        type: SpeechErrorType.unsupportedLanguage,
        rawCode: error.errorMsg,
        messageEn: 'The selected speech recognition language is unavailable or offline pack is missing on this device.',
        messageAr: 'لغة التعرف المحددة غير مدعومة أو حزمة العمل دون إنترنت غير مثبتة على هذا الجهاز.',
      );
    }
    if (msg.contains('network') || msg.contains('server')) {
      return SpeechFailure(
        type: SpeechErrorType.networkError,
        rawCode: error.errorMsg,
        messageEn: 'Android speech service reported a network/service error. Check internet or switch language/manual input.',
        messageAr: 'حدث خطأ في خدمة التعرف الصوتي أو الاتصال بالشبكة. تأكد من الإنترنت أو استخدم الإدخال اليدوي.',
      );
    }
    if (msg.contains('audio') || msg.contains('busy')) {
      return SpeechFailure(
        type: SpeechErrorType.audioError,
        rawCode: error.errorMsg,
        messageEn: 'Microphone audio input is busy or unavailable right now.',
        messageAr: 'مدخل الميكروفون مشغول أو غير متاح حالياً.',
      );
    }
    return SpeechFailure(
      type: SpeechErrorType.unknown,
      rawCode: error.errorMsg,
      messageEn: 'Speech recognition failed (${error.errorMsg}).',
      messageAr: 'فشل التعرف الصوتي (${error.errorMsg}).',
    );
  }
}
