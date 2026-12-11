import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:voice_robot_arm/src/core/config/backend_config.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/core/network/robot_api_client.dart';
import 'package:voice_robot_arm/src/core/network/simulator_ws_client.dart';
import 'package:voice_robot_arm/src/features/voice_control/data/settings_repository.dart';
import 'package:voice_robot_arm/src/features/voice_control/data/speech_recognition_service.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/command_models.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/pipeline_state.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/speech_models.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/voice_command_interpreter.dart';

final permissionServiceProvider = Provider<PermissionService>(
  (ref) => PermissionHandlerService(),
);

final speechRecognitionServiceProvider = Provider<SpeechRecognitionService>(
  (ref) => AndroidSpeechToTextService(),
);

final robotApiClientProvider = Provider<RobotApiClient>(
  (ref) => RobotApiClient(),
);

final simulatorWsClientProvider = Provider<SimulatorWebSocketClient>(
  (ref) {
    final client = IoSimulatorWebSocketClient();
    ref.onDispose(client.dispose);
    return client;
  },
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => const SecureSettingsRepository(),
);

final voiceCommandInterpreterProvider = Provider<VoiceCommandInterpreter>(
  (ref) => VoiceCommandInterpreter(),
);

final voiceControlProvider =
    NotifierProvider<VoiceControlController, VoiceControlState>(
  VoiceControlController.new,
);

class VoiceControlController extends Notifier<VoiceControlState> {
  static const Uuid _uuid = Uuid();

  late PermissionService _permissions;
  late SpeechRecognitionService _speech;
  late RobotApiClient _api;
  late SimulatorWebSocketClient _ws;
  late SettingsRepository _settingsRepo;
  late VoiceCommandInterpreter _interpreter;

  BackendConnectionConfig _connectionConfig = const BackendConnectionConfig(
    baseUrl: BackendDefaults.apiBaseUrl,
    apiToken: '',
  );
  bool _speechInitialized = false;
  bool _sessionCancelled = false;
  bool _inFlightExecution = false;

  @override
  VoiceControlState build() {
    _permissions = ref.watch(permissionServiceProvider);
    _speech = ref.watch(speechRecognitionServiceProvider);
    _api = ref.watch(robotApiClientProvider);
    _ws = ref.watch(simulatorWsClientProvider);
    _settingsRepo = ref.watch(settingsRepositoryProvider);
    _interpreter = ref.watch(voiceCommandInterpreterProvider);
    return const VoiceControlState();
  }

  Future<void> initializeApp() async {
    _connectionConfig = await _settingsRepo.loadConnectionConfig();
    final perm = await _permissions.checkMicrophonePermission();
    state = state.copyWith(
      micPermission: perm,
      connectionConfig: BackendConnectionConfigView(
        baseUrl: _connectionConfig.baseUrl,
        hasToken: _connectionConfig.hasToken,
      ),
    );
    await refreshBackendStatus();
  }

  Future<String?> testConnection({
    required String baseUrl,
    required String apiToken,
  }) async {
    final testCfg = BackendConnectionConfig(
      baseUrl: baseUrl.trim(),
      apiToken: apiToken.trim(),
    );
    try {
      final health = await _api.getHealth(testCfg.baseUrl);
      if (!testCfg.hasToken) {
        return 'Backend reachable (${health.executionMode.wireValue}), enter API Token.';
      }
      final robotStatus = await _api.getRobotStatus(testCfg);
      return 'Connected (${robotStatus.executionMode.wireValue}, ${robotStatus.motionState})';
    } on ApiException catch (e) {
      return _friendlyApiError(e);
    }
  }

  Future<void> updateConnectionSettings({
    required String baseUrl,
    required String apiToken,
  }) async {
    _connectionConfig = BackendConnectionConfig(
      baseUrl: baseUrl.trim(),
      apiToken: apiToken.trim(),
    );
    await _settingsRepo.saveConnectionConfig(_connectionConfig);
    state = state.copyWith(
      connectionConfig: BackendConnectionConfigView(
        baseUrl: _connectionConfig.baseUrl,
        hasToken: _connectionConfig.hasToken,
      ),
    );
    await _ws.disconnect();
    await refreshBackendStatus();
  }

  Future<void> refreshBackendStatus() async {
    state = state.copyWith(
      backendStatus: BackendConnectionStatus.checking,
      isBusyBackend: true,
    );
    try {
      final health = await _api.getHealth(_connectionConfig.baseUrl);
      if (!_connectionConfig.hasToken) {
        await _ws.disconnect();
        state = state.copyWith(
          backendHealth: health,
          backendStatus: BackendConnectionStatus.authRequired,
          isBusyBackend: false,
        );
        return;
      }
      final robotStatus = await _api.getRobotStatus(_connectionConfig);
      final overview = await _api.getCommands(_connectionConfig);
      state = state.copyWith(
        backendHealth: health,
        robotStatus: robotStatus,
        supportedCommands: overview.supportedCommands,
        commandHistory: overview.history,
        backendStatus: BackendConnectionStatus.connected,
        isBusyBackend: false,
      );
      await connectSimulationStream();
    } on ApiException catch (e) {
      final isAuth = e.statusCode == 401 ||
          e.errorCode == 'MISSING_AUTH_TOKEN' ||
          e.errorCode == 'INVALID_AUTH_TOKEN' ||
          e.errorCode == 'AUTH_NOT_CONFIGURED';
      if (isAuth) {
        await _ws.disconnect();
      }
      state = state.copyWith(
        backendStatus: isAuth
            ? BackendConnectionStatus.authRequired
            : BackendConnectionStatus.offline,
        isBusyBackend: false,
      );
    }
  }

  Future<void> connectSimulationStream() async {
    if (!_connectionConfig.hasToken) return;
    await _ws.connect(
      config: _connectionConfig,
      onStateUpdate: (RobotStatus status) {
        state = state.copyWith(
          robotStatus: status,
          backendStatus: BackendConnectionStatus.connected,
        );
      },
      onStatusChanged: (SimulationSocketStatus wsStatus, String? err) {
        state = state.copyWith(
          simulationSocketStatus: wsStatus,
          simulationSocketError: err,
          clearSimulationSocketError: err == null,
        );
      },
    );
  }

  void setLanguage(AppLanguage language) {
    final resolved = _speech.resolveBestLocaleId(language, state.availableLocales);
    final supported =
        state.availableLocales.isEmpty ? true : resolved != null;
    state = state.copyWith(
      selectedLanguage: language,
      resolvedLocaleId: resolved,
      clearResolvedLocale: resolved == null,
      selectedLanguageSupported: supported,
      clearSpeechFailure: true,
    );
  }

  void setPreferOfflineSpeech(bool preferOffline) {
    state = state.copyWith(preferOfflineSpeech: preferOffline);
  }

  Future<bool> openSystemAppSettings() {
    return _permissions.openSystemSettings();
  }

  Future<void> startListening() async {
    if (state.isListening || state.isExecuting) return;

    _sessionCancelled = false;
    state = state.copyWith(
      speechPhase: SpeechSessionPhase.requestingPermission,
      connectionLostDuringExecution: false,
      clearSpeechFailure: true,
      clearPipelineError: true,
    );

    final permission = await _permissions.requestMicrophonePermission();
    state = state.copyWith(micPermission: permission);

    if (permission == MicPermissionState.denied) {
      state = state.copyWith(
        speechPhase: SpeechSessionPhase.error,
        speechFailure: const SpeechFailure(
          type: SpeechErrorType.permissionDenied,
          rawCode: 'permission_denied',
          messageEn:
              'Microphone permission was denied. Allow access or use manual text input.',
          messageAr: 'تم رفض إذن الميكروفون. اسمح بالوصول أو استخدم الإدخال اليدوي.',
        ),
      );
      return;
    }
    if (permission == MicPermissionState.permanentlyDenied) {
      state = state.copyWith(
        speechPhase: SpeechSessionPhase.error,
        speechFailure: const SpeechFailure(
          type: SpeechErrorType.permissionPermanentlyDenied,
          rawCode: 'permission_permanently_denied',
          messageEn:
              'Microphone permission is permanently denied. Enable it in Android App Settings.',
          messageAr:
              'تم رفض إذن الميكروفون نهائياً. فعّله من إعدادات التطبيق في أندرويد.',
        ),
      );
      return;
    }

    if (!_speechInitialized) {
      state = state.copyWith(speechPhase: SpeechSessionPhase.initializing);
      final initResult = await _speech.initialize(
        onResult: _handleSpeechResult,
        onStatus: _handleSpeechStatus,
        onError: _handleSpeechError,
        onSoundLevel: _handleSoundLevel,
      );
      _speechInitialized = initResult.available;
      state = state.copyWith(
        speechServiceAvailable: initResult.available,
        availableLocales: initResult.locales,
      );
      if (!initResult.available) {
        state = state.copyWith(
          speechPhase: SpeechSessionPhase.error,
          speechFailure: const SpeechFailure(
            type: SpeechErrorType.serviceUnavailable,
            rawCode: 'service_unavailable',
            messageEn:
                'Speech recognition is unavailable on this device. Use manual text input below.',
            messageAr:
                'خدمة التعرف الصوتي غير متاحة على هذا الجهاز. استخدم الإدخال اليدوي بالأسفل.',
          ),
        );
        return;
      }
    }

    final resolvedLocale =
        _speech.resolveBestLocaleId(state.selectedLanguage, state.availableLocales);
    if (state.availableLocales.isNotEmpty && resolvedLocale == null) {
      state = state.copyWith(
        speechPhase: SpeechSessionPhase.error,
        selectedLanguageSupported: false,
        clearResolvedLocale: true,
        speechFailure: SpeechFailure(
          type: SpeechErrorType.unsupportedLanguage,
          rawCode: 'unsupported_language',
          messageEn:
              '${state.selectedLanguage.displayName} speech recognition is not supported on this device.',
          messageAr:
              'التعرف الصوتي للغة ${state.selectedLanguage.displayName} غير مدعوم على هذا الجهاز.',
        ),
      );
      return;
    }

    final localeToUse = resolvedLocale ?? state.selectedLanguage.preferredLocaleId;
    state = state.copyWith(
      speechPhase: SpeechSessionPhase.listening,
      resolvedLocaleId: localeToUse,
      selectedLanguageSupported: true,
      liveTranscript: '',
      soundLevel: 0.0,
      pipelineStage: CommandPipelineStage.idle,
      clearInterpretedCommand: true,
      clearInterpretationStatus: true,
      clearInterpretationExplanation: true,
      backendValidated: false,
      clearValidationMessage: true,
      awaitingConfirmation: false,
      clearLastExecutionRecord: true,
      clearPipelineError: true,
      connectionLostDuringExecution: false,
    );

    try {
      await _speech.startListening(
        localeId: localeToUse,
        preferOffline: state.preferOfflineSpeech,
      );
    } catch (e) {
      state = state.copyWith(
        speechPhase: SpeechSessionPhase.error,
        speechFailure: SpeechFailure(
          type: SpeechErrorType.serviceUnavailable,
          rawCode: e.toString(),
          messageEn: 'Could not start speech recognition ($e).',
          messageAr: 'تعذر بدء التعرف الصوتي ($e).',
        ),
      );
    }
  }

  Future<void> stopListening() async {
    if (!state.isListening) return;
    state = state.copyWith(speechPhase: SpeechSessionPhase.processing);
    await _speech.stopListening();
  }

  Future<void> cancelListening() async {
    _sessionCancelled = true;
    await _speech.cancelListening();
    state = state.copyWith(
      speechPhase: SpeechSessionPhase.cancelled,
      soundLevel: 0.0,
      pipelineStage: CommandPipelineStage.idle,
      clearInterpretedCommand: true,
      clearInterpretationStatus: true,
      clearInterpretationExplanation: true,
      backendValidated: false,
      clearValidationMessage: true,
      awaitingConfirmation: false,
      clearPipelineError: true,
      connectionLostDuringExecution: false,
    );
  }

  Future<void> submitManualTranscript(String transcript) async {
    final trimmed = transcript.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(
        pipelineStage: CommandPipelineStage.failed,
        pipelineErrorMessage: state.selectedLanguage == AppLanguage.ar
            ? 'يرجى كتابة أمر قبل التحقق.'
            : 'Please enter a command before validating.',
        awaitingConfirmation: false,
        backendValidated: false,
        connectionLostDuringExecution: false,
      );
      return;
    }
    _sessionCancelled = false;
    state = state.copyWith(
      liveTranscript: trimmed,
      speechPhase: SpeechSessionPhase.recognized,
      connectionLostDuringExecution: false,
      clearSpeechFailure: true,
      clearLastExecutionRecord: true,
      clearPipelineError: true,
    );
    await _interpretAndValidate(trimmed, source: 'manual');
  }

  void clearPendingConfirmation() {
    state = state.copyWith(
      pipelineStage: CommandPipelineStage.idle,
      clearInterpretedCommand: true,
      clearInterpretationStatus: true,
      clearInterpretationExplanation: true,
      backendValidated: false,
      clearValidationMessage: true,
      awaitingConfirmation: false,
      clearPipelineError: true,
      connectionLostDuringExecution: false,
    );
  }

  Future<void> confirmAndExecute() async {
    if (!state.canConfirmExecution || _inFlightExecution) return;
    _inFlightExecution = true;
    final command = state.interpretedCommand!;
    final source = state.activeSource ?? 'voice';

    state = state.copyWith(
      pipelineStage: CommandPipelineStage.executing,
      awaitingConfirmation: false,
      connectionLostDuringExecution: false,
      clearPipelineError: true,
    );

    try {
      final record = await _api.sendCommand(
        config: _connectionConfig,
        command: command,
        language: state.selectedLanguage.code,
        source: source,
        requestId: _uuid.v4(),
      );
      if (record.isCompleted) {
        state = state.copyWith(
          pipelineStage: CommandPipelineStage.executed,
          lastExecutionRecord: record,
          connectionLostDuringExecution: false,
          clearPipelineError: true,
        );
      } else {
        state = state.copyWith(
          pipelineStage: CommandPipelineStage.failed,
          lastExecutionRecord: record,
          pipelineErrorMessage: record.message,
        );
      }
      await refreshBackendStatus();
    } on ApiException catch (e) {
      final lostDuringExec = e.errorCode == 'BACKEND_UNREACHABLE' ||
          e.errorCode == 'BACKEND_TIMEOUT';
      state = state.copyWith(
        pipelineStage: CommandPipelineStage.failed,
        connectionLostDuringExecution: lostDuringExec,
        pipelineErrorMessage: lostDuringExec
            ? (state.selectedLanguage == AppLanguage.ar
                ? 'انقطع الاتصال أثناء التنفيذ؛ حالة الروبوت غير مؤكدة. حدّث الحالة قبل المحاولة.'
                : 'Connection dropped during execution; outcome unknown. Refresh status before retrying.')
            : _friendlyApiError(e),
      );
      await refreshBackendStatus();
    } finally {
      _inFlightExecution = false;
    }
  }

  Future<void> triggerEmergencyStop() async {
    if (state.isListening) {
      await cancelListening();
    }
    try {
      final stopResp = await _api.emergencyStop(
        config: _connectionConfig,
        reason: 'Operator emergency stop from Android app',
        requestId: _uuid.v4(),
      );
      state = state.copyWith(
        pipelineStage: CommandPipelineStage.failed,
        awaitingConfirmation: false,
        backendValidated: false,
        connectionLostDuringExecution: false,
        pipelineErrorMessage: stopResp.message,
      );
      await refreshBackendStatus();
    } on ApiException catch (e) {
      state = state.copyWith(
        pipelineStage: CommandPipelineStage.failed,
        pipelineErrorMessage: _friendlyApiError(e),
      );
    }
  }

  Future<void> clearEmergencyStop() async {
    try {
      final freshStatus = await _api.clearEmergencyStop(_connectionConfig);
      state = state.copyWith(
        robotStatus: freshStatus,
        clearPipelineError: true,
        connectionLostDuringExecution: false,
      );
      await refreshBackendStatus();
    } on ApiException catch (e) {
      state = state.copyWith(pipelineErrorMessage: _friendlyApiError(e));
    }
  }

  Future<void> resetSimulatorEstop() => clearEmergencyStop();

  Future<void> resetFullSimulator() async {
    try {
      final freshStatus = await _api.resetSimulator(_connectionConfig);
      state = state.copyWith(
        robotStatus: freshStatus,
        clearPipelineError: true,
        connectionLostDuringExecution: false,
      );
      await refreshBackendStatus();
    } on ApiException catch (e) {
      state = state.copyWith(pipelineErrorMessage: _friendlyApiError(e));
    }
  }

  void _handleSoundLevel(double level) {
    if (_sessionCancelled || !state.isListening) return;
    state = state.copyWith(soundLevel: level);
  }

  void _handleSpeechStatus(String status) {
    if (_sessionCancelled) return;
    final inActiveCapture = state.speechPhase == SpeechSessionPhase.listening ||
        state.speechPhase == SpeechSessionPhase.processing;
    if ((status == 'notListening' || status == 'done') && inActiveCapture) {
      final trimmed = state.liveTranscript.trim();
      if (trimmed.isEmpty) {
        if (status == 'done' ||
            state.speechPhase == SpeechSessionPhase.listening) {
          state = state.copyWith(
            speechPhase: SpeechSessionPhase.error,
            speechFailure: const SpeechFailure(
              type: SpeechErrorType.noSpeechDetected,
              rawCode: 'done_no_result',
              messageEn:
                  'No speech detected. Tap the microphone and speak clearly, or type manually.',
              messageAr:
                  'لم يتم التقاط أي كلام. اضغط على الميكروفون وتحدث بوضوح أو اكتب الأمر يدوياً.',
            ),
          );
        }
      } else if (status == 'done' &&
          state.speechPhase == SpeechSessionPhase.processing) {
        state = state.copyWith(speechPhase: SpeechSessionPhase.recognized);
        _interpretAndValidate(trimmed, source: 'voice');
      }
    }
  }

  void _handleSpeechError(SpeechFailure failure) {
    if (_sessionCancelled) return;
    state = state.copyWith(
      speechPhase: SpeechSessionPhase.error,
      speechFailure: failure,
      soundLevel: 0.0,
    );
  }

  void _handleSpeechResult(SpeechTranscriptEvent event) {
    if (_sessionCancelled) return;
    state = state.copyWith(
      liveTranscript: event.recognizedWords,
      speechPhase: event.finalResult
          ? SpeechSessionPhase.recognized
          : SpeechSessionPhase.listening,
    );

    if (event.finalResult) {
      final trimmed = event.recognizedWords.trim();
      if (trimmed.isEmpty) {
        state = state.copyWith(
          speechPhase: SpeechSessionPhase.error,
          speechFailure: const SpeechFailure(
            type: SpeechErrorType.noSpeechDetected,
            rawCode: 'empty_transcript',
            messageEn: 'No speech detected. Try again or enter text manually.',
            messageAr: 'لم يتم اكتشاف أي كلام. حاول مجدداً أو اكتب يدوياً.',
          ),
        );
        return;
      }
      _interpretAndValidate(trimmed, source: 'voice');
    }
  }

  Future<void> _interpretAndValidate(
    String transcript, {
    required String source,
  }) async {
    state = state.copyWith(
      pipelineStage: CommandPipelineStage.speechRecognized,
      activeSource: source,
      backendValidated: false,
      awaitingConfirmation: false,
      clearInterpretedCommand: true,
      clearInterpretationStatus: true,
      clearInterpretationExplanation: true,
      clearValidationMessage: true,
      clearPipelineError: true,
      connectionLostDuringExecution: false,
    );

    final allowlist = state.supportedCommands.map((e) => e.command).toSet();

    final localResult = _interpreter.interpret(
      transcript: transcript,
      language: state.selectedLanguage,
      allowlist: allowlist.isNotEmpty ? allowlist : null,
    );

    if (localResult.status != InterpretationStatus.valid ||
        localResult.command == null) {
      state = state.copyWith(
        pipelineStage: CommandPipelineStage.failed,
        interpretationStatus: localResult.status,
        interpretationExplanation: localResult.explanation,
        pipelineErrorMessage: localResult.explanation,
        backendValidated: false,
        awaitingConfirmation: false,
      );
      return;
    }

    state = state.copyWith(
      pipelineStage: CommandPipelineStage.commandInterpreted,
      interpretedCommand: localResult.command,
      interpretationStatus: localResult.status,
      interpretationExplanation: localResult.explanation,
    );

    if (!_connectionConfig.hasToken) {
      state = state.copyWith(
        pipelineStage: CommandPipelineStage.failed,
        backendValidated: false,
        awaitingConfirmation: false,
        backendStatus: BackendConnectionStatus.authRequired,
        pipelineErrorMessage: state.selectedLanguage == AppLanguage.ar
            ? 'أدخل رمز المصادقة (API Token) في الإعدادات للتحقق من الأمر على الخادم.'
            : 'Configure your Backend API Token in Settings to validate commands before execution.',
      );
      return;
    }

    try {
      final interpretResponse = await _api.interpretTranscript(
        config: _connectionConfig,
        transcript: transcript,
        language: state.selectedLanguage.code,
      );

      if (interpretResponse.status != InterpretationStatus.valid ||
          interpretResponse.command == null) {
        state = state.copyWith(
          pipelineStage: CommandPipelineStage.failed,
          interpretationStatus: interpretResponse.status,
          interpretationExplanation: interpretResponse.explanation,
          pipelineErrorMessage: interpretResponse.explanation,
          backendValidated: false,
          awaitingConfirmation: false,
          clearInterpretedCommand: true,
        );
        return;
      }

      final validationResponse = await _api.validateCommand(
        config: _connectionConfig,
        command: interpretResponse.command!,
        language: state.selectedLanguage.code,
        source: source,
      );

      if (!validationResponse.valid) {
        state = state.copyWith(
          pipelineStage: CommandPipelineStage.failed,
          backendValidated: false,
          awaitingConfirmation: false,
          pipelineErrorMessage: validationResponse.message,
        );
        return;
      }

      state = state.copyWith(
        pipelineStage: CommandPipelineStage.backendValidated,
        interpretedCommand: validationResponse.command,
        backendValidated: true,
        validationMessage: validationResponse.message,
        awaitingConfirmation: true,
        backendStatus: BackendConnectionStatus.connected,
      );
    } on ApiException catch (e) {
      state = state.copyWith(
        pipelineStage: CommandPipelineStage.failed,
        backendValidated: false,
        awaitingConfirmation: false,
        backendStatus: (e.errorCode == 'BACKEND_UNREACHABLE' ||
                e.errorCode == 'BACKEND_TIMEOUT')
            ? BackendConnectionStatus.offline
            : state.backendStatus,
        pipelineErrorMessage: _friendlyApiError(e),
      );
    }
  }

  String _friendlyApiError(ApiException e) {
    final isAr = state.selectedLanguage == AppLanguage.ar;
    switch (e.errorCode) {
      case 'BACKEND_UNREACHABLE':
      case 'BACKEND_TIMEOUT':
        return isAr
            ? 'تعذر الاتصال بالخادم الخلفي. تأكد من تشغيل FastAPI وصحة عنوان IP اللاب توب.'
            : 'Backend server is unreachable. Verify FastAPI is running and check the laptop IP in Settings.';
      case 'MISSING_AUTH_TOKEN':
      case 'INVALID_AUTH_TOKEN':
      case 'AUTH_NOT_CONFIGURED':
        return isAr
            ? 'فشلت مصادقة الخادم. راجع رمز API Token في الإعدادات.'
            : 'Backend authentication failed. Check your API Token in Settings.';
      case 'ROBOT_DISCONNECTED':
        return isAr
            ? 'المحاكي أو الروبوت غير متصل حالياً.'
            : 'Simulator/robot is currently disconnected.';
      case 'EMERGENCY_STOP_ACTIVE':
        return isAr
            ? (state.isSimulated
                ? 'الإيقاف الطارئ مُفعّل. أعد ضبط المحاكي قبل إرسال أوامر حركة جديدة.'
                : 'الإيقاف الطارئ مُفعّل على الروبوت. تأكد من فك مفتاح الطوارئ الفعلي ثم اضغط إلغاء الإيقاف الطارئ.')
            : (state.isSimulated
                ? 'Emergency stop is active. Reset E-Stop before sending motion commands.'
                : 'Emergency stop is active on the robot. Release any physical E-stop switch, then tap Reset Robot E-Stop.');
      case 'ESTOP_RESET_UNSUPPORTED':
        return isAr
            ? 'لا يمكن إلغاء الإيقاف الطارئ من التطبيق في هذا الوضع؛ يجب فكه من جهة الروبوت.'
            : 'E-Stop cannot be cleared remotely in this mode. Clear it on the robot side and refresh.';
      case 'HARDWARE_ADAPTER_NOT_CONFIGURED':
        return isAr
            ? 'وضع الأجهزة الحقيقية غير مُعد بالكامل بعد (${e.message}).'
            : 'Hardware mode is not fully configured (${e.message}).';
      case 'BRIDGE_AUTH_FAILED':
        return isAr
            ? 'فشلت مصادقة الخادم مع جسر ROS 2. راجع إعدادات رمز الجسر.'
            : 'Backend credentials were rejected by the ROS 2 bridge. Check bridge token settings.';
      case 'ROBOT_BUSY':
        return isAr
            ? 'الروبوت ينفذ أمراً آخر حالياً. انتظر انتهاء الحركة قبل إرسال أمر جديد.'
            : 'Robot is busy executing another command. Wait for motion to complete.';
      case 'UNKNOWN_COMMAND':
      case 'DISALLOWED_PARAMETERS':
        return isAr
            ? 'رفض الخادم الأمر لعدم مطابقته لقواعد السماح الأمنية (${e.message}).'
            : 'Backend validation rejected this command (${e.message}).';
      case 'COMMAND_TIMEOUT':
      case 'BRIDGE_TIMEOUT':
        if (e.stopConfirmed == true) {
          return isAr
              ? 'انتهت مهلة تنفيذ الأمر؛ وتم تأكيد إرسال أمر التوقف. تحقق من حالة الروبوت قبل المحاولة.'
              : 'Command timed out; a stop request was confirmed. Check robot status before retrying.';
        }
        if (e.stopConfirmed == false) {
          return isAr
              ? 'انتهت مهلة تنفيذ الأمر ولم يتأكد توقف الحركة! افحص الروبوت أو المحاكي فوراً.'
              : 'Command timed out and stop confirmation failed! Inspect the robot/simulator immediately.';
        }
        return isAr
            ? (state.isSimulated
                ? 'انتهت مهلة تنفيذ الأمر على المحاكي.'
                : 'انتهت مهلة تنفيذ الأمر على الروبوت.')
            : (state.isSimulated
                ? 'Command execution timed out on the simulator.'
                : 'Command execution timed out on the robot.');
      default:
        return e.message;
    }
  }
}
