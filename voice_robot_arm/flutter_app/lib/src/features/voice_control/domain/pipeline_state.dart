import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/command_models.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/speech_models.dart';

enum CommandPipelineStage {
  idle,
  speechRecognized,
  commandInterpreted,
  backendValidated,
  executing,
  executed,
  failed,
}

enum CommandLifecycleState {
  idle('IDLE'),
  listening('LISTENING'),
  transcribing('TRANSCRIBING'),
  interpreting('INTERPRETING'),
  validating('VALIDATING'),
  awaitingConfirmation('AWAITING_CONFIRMATION'),
  executing('EXECUTING'),
  completed('COMPLETED'),
  failed('FAILED'),
  cancelled('CANCELLED'),
  connectionLost('CONNECTION_LOST');

  final String label;
  const CommandLifecycleState(this.label);
}

enum BackendConnectionStatus {
  checking,
  connected,
  authRequired,
  offline,
}

enum SimulationSocketStatus {
  disconnected,
  connecting,
  connected,
  reconnecting,
  error,
}

class VoiceControlState {
  final AppLanguage selectedLanguage;
  final bool preferOfflineSpeech;
  final SpeechSessionPhase speechPhase;
  final MicPermissionState micPermission;
  final String? resolvedLocaleId;
  final bool speechServiceAvailable;
  final bool selectedLanguageSupported;
  final List<SpeechLocaleInfo> availableLocales;
  final String liveTranscript;
  final String? normalizedTranscript;
  final double soundLevel;
  final SpeechFailure? speechFailure;

  final CommandPipelineStage pipelineStage;
  final String? interpretedCommand;
  final InterpretationStatus? interpretationStatus;
  final String? interpretationExplanation;
  final bool backendValidated;
  final String? validationMessage;
  final bool awaitingConfirmation;
  final CommandRecord? lastExecutionRecord;
  final String? pipelineErrorMessage;
  final String? activeSource;
  final bool connectionLostDuringExecution;

  final BackendConnectionConfigView connectionConfig;
  final BackendConnectionStatus backendStatus;
  final BackendHealth? backendHealth;
  final RobotStatus? robotStatus;
  final SimulationSocketStatus simulationSocketStatus;
  final String? simulationSocketError;
  final List<CommandDescriptor> supportedCommands;
  final List<CommandRecord> commandHistory;
  final bool isBusyBackend;

  const VoiceControlState({
    this.selectedLanguage = AppLanguage.ar,
    this.preferOfflineSpeech = false,
    this.speechPhase = SpeechSessionPhase.idle,
    this.micPermission = MicPermissionState.unknown,
    this.resolvedLocaleId,
    this.speechServiceAvailable = false,
    this.selectedLanguageSupported = true,
    this.availableLocales = const [],
    this.liveTranscript = '',
    this.normalizedTranscript,
    this.soundLevel = 0.0,
    this.speechFailure,
    this.pipelineStage = CommandPipelineStage.idle,
    this.interpretedCommand,
    this.interpretationStatus,
    this.interpretationExplanation,
    this.backendValidated = false,
    this.validationMessage,
    this.awaitingConfirmation = false,
    this.lastExecutionRecord,
    this.pipelineErrorMessage,
    this.activeSource,
    this.connectionLostDuringExecution = false,
    this.connectionConfig = const BackendConnectionConfigView(
      baseUrl: 'http://10.0.2.2:8000',
      hasToken: false,
    ),
    this.backendStatus = BackendConnectionStatus.checking,
    this.backendHealth,
    this.robotStatus,
    this.simulationSocketStatus = SimulationSocketStatus.disconnected,
    this.simulationSocketError,
    this.supportedCommands = const [],
    this.commandHistory = const [],
    this.isBusyBackend = false,
  });

  bool get isSimulated => robotStatus?.isSimulated ?? backendHealth?.isSimulated ?? true;
  bool get isListening => speechPhase == SpeechSessionPhase.listening;
  bool get isExecuting => pipelineStage == CommandPipelineStage.executing;
  bool get canConfirmExecution =>
      pipelineStage == CommandPipelineStage.backendValidated &&
      awaitingConfirmation &&
      backendValidated &&
      interpretedCommand != null &&
      !isExecuting;

  CommandLifecycleState get lifecycleState {
    if (connectionLostDuringExecution) {
      return CommandLifecycleState.connectionLost;
    }
    if (pipelineStage == CommandPipelineStage.executing) {
      return CommandLifecycleState.executing;
    }
    if (pipelineStage == CommandPipelineStage.executed &&
        (lastExecutionRecord?.isCompleted ?? false)) {
      return CommandLifecycleState.completed;
    }
    if (pipelineStage == CommandPipelineStage.failed) {
      return CommandLifecycleState.failed;
    }
    if (pipelineStage == CommandPipelineStage.backendValidated &&
        awaitingConfirmation) {
      return CommandLifecycleState.awaitingConfirmation;
    }
    if (pipelineStage == CommandPipelineStage.commandInterpreted) {
      return CommandLifecycleState.validating;
    }
    if (pipelineStage == CommandPipelineStage.speechRecognized) {
      return CommandLifecycleState.interpreting;
    }
    if (speechPhase == SpeechSessionPhase.cancelled) {
      return CommandLifecycleState.cancelled;
    }
    if (speechPhase == SpeechSessionPhase.listening) {
      return liveTranscript.trim().isNotEmpty
          ? CommandLifecycleState.transcribing
          : CommandLifecycleState.listening;
    }
    if (speechPhase == SpeechSessionPhase.processing) {
      return CommandLifecycleState.transcribing;
    }
    return CommandLifecycleState.idle;
  }

  VoiceControlState copyWith({
    AppLanguage? selectedLanguage,
    bool? preferOfflineSpeech,
    SpeechSessionPhase? speechPhase,
    MicPermissionState? micPermission,
    String? resolvedLocaleId,
    bool clearResolvedLocale = false,
    bool? speechServiceAvailable,
    bool? selectedLanguageSupported,
    List<SpeechLocaleInfo>? availableLocales,
    String? liveTranscript,
    String? normalizedTranscript,
    bool clearNormalizedTranscript = false,
    double? soundLevel,
    SpeechFailure? speechFailure,
    bool clearSpeechFailure = false,
    CommandPipelineStage? pipelineStage,
    String? interpretedCommand,
    bool clearInterpretedCommand = false,
    InterpretationStatus? interpretationStatus,
    bool clearInterpretationStatus = false,
    String? interpretationExplanation,
    bool clearInterpretationExplanation = false,
    bool? backendValidated,
    String? validationMessage,
    bool clearValidationMessage = false,
    bool? awaitingConfirmation,
    CommandRecord? lastExecutionRecord,
    bool clearLastExecutionRecord = false,
    String? pipelineErrorMessage,
    bool clearPipelineError = false,
    String? activeSource,
    bool? connectionLostDuringExecution,
    BackendConnectionConfigView? connectionConfig,
    BackendConnectionStatus? backendStatus,
    BackendHealth? backendHealth,
    RobotStatus? robotStatus,
    SimulationSocketStatus? simulationSocketStatus,
    String? simulationSocketError,
    bool clearSimulationSocketError = false,
    List<CommandDescriptor>? supportedCommands,
    List<CommandRecord>? commandHistory,
    bool? isBusyBackend,
  }) {
    return VoiceControlState(
      selectedLanguage: selectedLanguage ?? this.selectedLanguage,
      preferOfflineSpeech: preferOfflineSpeech ?? this.preferOfflineSpeech,
      speechPhase: speechPhase ?? this.speechPhase,
      micPermission: micPermission ?? this.micPermission,
      resolvedLocaleId:
          clearResolvedLocale ? null : (resolvedLocaleId ?? this.resolvedLocaleId),
      speechServiceAvailable: speechServiceAvailable ?? this.speechServiceAvailable,
      selectedLanguageSupported:
          selectedLanguageSupported ?? this.selectedLanguageSupported,
      availableLocales: availableLocales ?? this.availableLocales,
      liveTranscript: liveTranscript ?? this.liveTranscript,
      normalizedTranscript: clearNormalizedTranscript
          ? null
          : (normalizedTranscript ?? this.normalizedTranscript),
      soundLevel: soundLevel ?? this.soundLevel,
      speechFailure: clearSpeechFailure ? null : (speechFailure ?? this.speechFailure),
      pipelineStage: pipelineStage ?? this.pipelineStage,
      interpretedCommand: clearInterpretedCommand
          ? null
          : (interpretedCommand ?? this.interpretedCommand),
      interpretationStatus: clearInterpretationStatus
          ? null
          : (interpretationStatus ?? this.interpretationStatus),
      interpretationExplanation: clearInterpretationExplanation
          ? null
          : (interpretationExplanation ?? this.interpretationExplanation),
      backendValidated: backendValidated ?? this.backendValidated,
      validationMessage: clearValidationMessage
          ? null
          : (validationMessage ?? this.validationMessage),
      awaitingConfirmation: awaitingConfirmation ?? this.awaitingConfirmation,
      lastExecutionRecord: clearLastExecutionRecord
          ? null
          : (lastExecutionRecord ?? this.lastExecutionRecord),
      pipelineErrorMessage: clearPipelineError
          ? null
          : (pipelineErrorMessage ?? this.pipelineErrorMessage),
      activeSource: activeSource ?? this.activeSource,
      connectionLostDuringExecution:
          connectionLostDuringExecution ?? this.connectionLostDuringExecution,
      connectionConfig: connectionConfig ?? this.connectionConfig,
      backendStatus: backendStatus ?? this.backendStatus,
      backendHealth: backendHealth ?? this.backendHealth,
      robotStatus: robotStatus ?? this.robotStatus,
      simulationSocketStatus:
          simulationSocketStatus ?? this.simulationSocketStatus,
      simulationSocketError: clearSimulationSocketError
          ? null
          : (simulationSocketError ?? this.simulationSocketError),
      supportedCommands: supportedCommands ?? this.supportedCommands,
      commandHistory: commandHistory ?? this.commandHistory,
      isBusyBackend: isBusyBackend ?? this.isBusyBackend,
    );
  }
}

class BackendConnectionConfigView {
  final String baseUrl;
  final bool hasToken;

  const BackendConnectionConfigView({
    required this.baseUrl,
    required this.hasToken,
  });
}
