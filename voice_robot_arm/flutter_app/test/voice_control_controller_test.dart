import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:voice_robot_arm/src/core/config/backend_config.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/core/network/robot_api_client.dart';
import 'package:voice_robot_arm/src/core/network/simulator_ws_client.dart';
import 'package:voice_robot_arm/src/features/voice_control/data/settings_repository.dart';
import 'package:voice_robot_arm/src/features/voice_control/data/speech_recognition_service.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/command_models.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/pipeline_state.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/speech_models.dart';
import 'package:voice_robot_arm/src/features/voice_control/presentation/controllers/voice_control_controller.dart';

class MockPermissionService extends Mock implements PermissionService {}

class MockSpeechService extends Mock implements SpeechRecognitionService {}

class MockRobotApiClient extends Mock implements RobotApiClient {}

class MockSimulatorWsClient extends Mock implements SimulatorWebSocketClient {}

class MockSettingsRepository extends Mock implements SettingsRepository {}

void main() {
  late MockPermissionService permissions;
  late MockSpeechService speech;
  late MockRobotApiClient api;
  late MockSimulatorWsClient wsClient;
  late MockSettingsRepository settingsRepo;

  void Function(SpeechTranscriptEvent)? capturedOnResult;
  void Function(String)? capturedOnStatus;
  void Function(SpeechFailure)? capturedOnError;
  void Function(RobotStatus)? capturedWsOnState;
  void Function(SimulationSocketStatus, String?)? capturedWsOnStatus;

  const testConfig = BackendConnectionConfig(
    baseUrl: 'http://10.0.2.2:8000',
    apiToken: 'test-token',
  );

  setUpAll(() {
    registerFallbackValue(testConfig);
    registerFallbackValue(AppLanguage.ar);
    registerFallbackValue(const <SpeechLocaleInfo>[]);
  });

  ProviderContainer createContainer() {
    final container = ProviderContainer(
      overrides: [
        permissionServiceProvider.overrideWithValue(permissions),
        speechRecognitionServiceProvider.overrideWithValue(speech),
        robotApiClientProvider.overrideWithValue(api),
        simulatorWsClientProvider.overrideWithValue(wsClient),
        settingsRepositoryProvider.overrideWithValue(settingsRepo),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() {
    permissions = MockPermissionService();
    speech = MockSpeechService();
    api = MockRobotApiClient();
    wsClient = MockSimulatorWsClient();
    settingsRepo = MockSettingsRepository();
    capturedOnResult = null;
    capturedOnStatus = null;
    capturedOnError = null;
    capturedWsOnState = null;
    capturedWsOnStatus = null;

    when(() => settingsRepo.loadConnectionConfig())
        .thenAnswer((_) async => testConfig);
    when(() => permissions.checkMicrophonePermission())
        .thenAnswer((_) async => MicPermissionState.granted);
    when(() => permissions.requestMicrophonePermission())
        .thenAnswer((_) async => MicPermissionState.granted);

    when(() => api.getHealth(any())).thenAnswer(
      (_) async => const BackendHealth(
        status: 'ok',
        executionMode: ExecutionMode.simulation,
        isSimulated: true,
        robotAdapter: 'lightweight_python_simulator',
        adapterConnected: true,
        authConfigured: true,
      ),
    );
    when(() => api.getRobotStatus(any())).thenAnswer(
      (_) async => const RobotStatus(
        executionMode: ExecutionMode.simulation,
        isSimulated: true,
        hardwareConnected: false,
        adapterName: 'lightweight_python_simulator',
        connected: true,
        motionState: 'IDLE',
        gripperState: 'OPEN',
        emergencyStopped: false,
        physicalEstopVerified: false,
        jointStates: [
          JointStateInfo(
            name: 'joint_1',
            positionRad: 0.0,
            minRad: -1.5708,
            maxRad: 1.5708,
            axis: 'Z',
          ),
        ],
      ),
    );
    when(() => api.getCommands(any())).thenAnswer(
      (_) async => const CommandsOverview(
        provisionalNotice: 'Provisional',
        supportedCommands: [
          CommandDescriptor(
            command: 'OPEN_GRIPPER',
            descriptionEn: 'Open',
            descriptionAr: 'فتح',
            provisional: true,
          ),
          CommandDescriptor(
            command: 'MOVE_LEFT',
            descriptionEn: 'Left',
            descriptionAr: 'يسار',
            provisional: true,
          ),
        ],
        history: [],
      ),
    );

    when(
      () => wsClient.connect(
        config: any(named: 'config'),
        onStateUpdate: any(named: 'onStateUpdate'),
        onStatusChanged: any(named: 'onStatusChanged'),
      ),
    ).thenAnswer((invocation) async {
      capturedWsOnState =
          invocation.namedArguments[#onStateUpdate] as void Function(RobotStatus);
      capturedWsOnStatus = invocation.namedArguments[#onStatusChanged]
          as void Function(SimulationSocketStatus, String?);
      capturedWsOnStatus?.call(SimulationSocketStatus.connected, null);
    });
    when(() => wsClient.disconnect()).thenAnswer((_) async {});
    when(() => wsClient.dispose()).thenReturn(null);

    when(
      () => speech.initialize(
        onResult: any(named: 'onResult'),
        onStatus: any(named: 'onStatus'),
        onError: any(named: 'onError'),
        onSoundLevel: any(named: 'onSoundLevel'),
      ),
    ).thenAnswer((invocation) async {
      capturedOnResult =
          invocation.namedArguments[#onResult] as void Function(SpeechTranscriptEvent);
      capturedOnStatus =
          invocation.namedArguments[#onStatus] as void Function(String);
      capturedOnError =
          invocation.namedArguments[#onError] as void Function(SpeechFailure);
      return const SpeechInitResult(
        available: true,
        locales: [
          SpeechLocaleInfo(localeId: 'ar_EG', name: 'Arabic (Egypt)'),
          SpeechLocaleInfo(localeId: 'en_US', name: 'English (US)'),
        ],
      );
    });

    when(() => speech.resolveBestLocaleId(AppLanguage.ar, any()))
        .thenReturn('ar_EG');
    when(() => speech.resolveBestLocaleId(AppLanguage.en, any()))
        .thenReturn('en_US');
    when(
      () => speech.startListening(
        localeId: any(named: 'localeId'),
        preferOffline: any(named: 'preferOffline'),
      ),
    ).thenAnswer((_) async {});
    when(() => speech.stopListening()).thenAnswer((_) async {});
    when(() => speech.cancelListening()).thenAnswer((_) async {});
  });

  group('VoiceControlController', () {
    test('handles denied and permanently denied microphone permissions', () async {
      when(() => permissions.requestMicrophonePermission())
          .thenAnswer((_) async => MicPermissionState.denied);
      final c1 = createContainer();
      await c1.read(voiceControlProvider.notifier).initializeApp();
      await c1.read(voiceControlProvider.notifier).startListening();

      var state = c1.read(voiceControlProvider);
      expect(state.speechPhase, SpeechSessionPhase.error);
      expect(state.speechFailure?.type, SpeechErrorType.permissionDenied);

      when(() => permissions.requestMicrophonePermission())
          .thenAnswer((_) async => MicPermissionState.permanentlyDenied);
      await c1.read(voiceControlProvider.notifier).startListening();
      state = c1.read(voiceControlProvider);
      expect(
        state.speechFailure?.type,
        SpeechErrorType.permissionPermanentlyDenied,
      );
    });

    test('handles unavailable speech service and unsupported language', () async {
      when(
        () => speech.initialize(
          onResult: any(named: 'onResult'),
          onStatus: any(named: 'onStatus'),
          onError: any(named: 'onError'),
          onSoundLevel: any(named: 'onSoundLevel'),
        ),
      ).thenAnswer(
        (_) async => const SpeechInitResult(available: false, locales: []),
      );

      final c1 = createContainer();
      await c1.read(voiceControlProvider.notifier).initializeApp();
      await c1.read(voiceControlProvider.notifier).startListening();
      expect(
        c1.read(voiceControlProvider).speechFailure?.type,
        SpeechErrorType.serviceUnavailable,
      );

      when(
        () => speech.initialize(
          onResult: any(named: 'onResult'),
          onStatus: any(named: 'onStatus'),
          onError: any(named: 'onError'),
          onSoundLevel: any(named: 'onSoundLevel'),
        ),
      ).thenAnswer(
        (_) async => const SpeechInitResult(
          available: true,
          locales: [SpeechLocaleInfo(localeId: 'en_US', name: 'English')],
        ),
      );
      when(() => speech.resolveBestLocaleId(AppLanguage.ar, any()))
          .thenReturn(null);

      final c2 = createContainer();
      await c2.read(voiceControlProvider.notifier).initializeApp();
      await c2.read(voiceControlProvider.notifier).startListening();
      final state = c2.read(voiceControlProvider);
      expect(state.speechFailure?.type, SpeechErrorType.unsupportedLanguage);
      expect(state.selectedLanguageSupported, isFalse);
    });

    test('streams partial transcript, follows lifecycle states, and prevents duplicate submission', () async {
      when(
        () => api.interpretTranscript(
          config: any(named: 'config'),
          transcript: 'افتح الماسك',
          language: 'ar',
        ),
      ).thenAnswer(
        (_) async => const InterpretResult(
          status: InterpretationStatus.valid,
          transcript: 'افتح الماسك',
          normalizedTranscript: 'افتح الماسك',
          language: 'ar',
          command: 'OPEN_GRIPPER',
          backendValidated: true,
          explanation: 'Matched OPEN_GRIPPER',
          executionMode: ExecutionMode.simulation,
          isSimulated: true,
        ),
      );
      when(
        () => api.validateCommand(
          config: any(named: 'config'),
          command: 'OPEN_GRIPPER',
          language: 'ar',
          source: 'voice',
        ),
      ).thenAnswer(
        (_) async => const ValidationResult(
          valid: true,
          command: 'OPEN_GRIPPER',
          language: 'ar',
          executionMode: ExecutionMode.simulation,
          isSimulated: true,
          message: 'Validated on backend',
        ),
      );

      final completer = Completer<CommandRecord>();
      when(
        () => api.sendCommand(
          config: any(named: 'config'),
          command: 'OPEN_GRIPPER',
          language: 'ar',
          source: 'voice',
          requestId: any(named: 'requestId'),
        ),
      ).thenAnswer((_) => completer.future);

      final container = createContainer();
      final controller = container.read(voiceControlProvider.notifier);
      await controller.initializeApp();
      await controller.startListening();

      expect(
        container.read(voiceControlProvider).lifecycleState,
        CommandLifecycleState.listening,
      );

      capturedOnResult!(
        const SpeechTranscriptEvent(recognizedWords: 'افتح', finalResult: false),
      );
      expect(
        container.read(voiceControlProvider).lifecycleState,
        CommandLifecycleState.transcribing,
      );

      capturedOnResult!(
        const SpeechTranscriptEvent(
          recognizedWords: 'افتح الماسك',
          finalResult: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      var state = container.read(voiceControlProvider);
      expect(state.lifecycleState, CommandLifecycleState.awaitingConfirmation);
      expect(state.interpretedCommand, 'OPEN_GRIPPER');
      expect(state.backendValidated, isTrue);

      // Trigger confirm twice concurrently -> only 1 sendCommand call allowed
      final f1 = controller.confirmAndExecute();
      final f2 = controller.confirmAndExecute();
      expect(
        container.read(voiceControlProvider).lifecycleState,
        CommandLifecycleState.executing,
      );

      completer.complete(
        const CommandRecord(
          commandId: 'cmd_123',
          requestId: 'req_1',
          command: 'OPEN_GRIPPER',
          language: 'ar',
          source: 'voice',
          status: 'COMPLETED',
          executionMode: ExecutionMode.simulation,
          isSimulated: true,
          hardwareConnected: false,
          message: 'Simulated gripper opened.',
        ),
      );
      await Future.wait([f1, f2]);

      state = container.read(voiceControlProvider);
      expect(state.lifecycleState, CommandLifecycleState.completed);
      verify(
        () => api.sendCommand(
          config: any(named: 'config'),
          command: 'OPEN_GRIPPER',
          language: 'ar',
          source: 'voice',
          requestId: any(named: 'requestId'),
        ),
      ).called(1);
    });

    test('handles simulation WebSocket state sync, reconnection errors, and mid-execution connection loss', () async {
      final container = createContainer();
      final controller = container.read(voiceControlProvider.notifier);
      await controller.initializeApp();

      expect(
        container.read(voiceControlProvider).simulationSocketStatus,
        SimulationSocketStatus.connected,
      );

      // Push live WebSocket update
      capturedWsOnState?.call(
        const RobotStatus(
          executionMode: ExecutionMode.simulation,
          isSimulated: true,
          hardwareConnected: false,
          adapterName: 'lightweight_python_simulator',
          connected: true,
          motionState: 'IDLE',
          gripperState: 'CLOSED',
          emergencyStopped: false,
          physicalEstopVerified: false,
          lastCommand: 'CLOSE_GRIPPER',
          jointStates: [
            JointStateInfo(
              name: 'joint_1',
              positionRad: 0.35,
              minRad: -1.5708,
              maxRad: 1.5708,
              axis: 'Z',
            ),
          ],
        ),
      );
      expect(
        container.read(voiceControlProvider).robotStatus?.jointStates.first.positionRad,
        0.35,
      );

      // Simulate stream drop / reconnection
      capturedWsOnStatus?.call(
        SimulationSocketStatus.reconnecting,
        'Stream dropped',
      );
      expect(
        container.read(voiceControlProvider).simulationSocketStatus,
        SimulationSocketStatus.reconnecting,
      );
      expect(
        container.read(voiceControlProvider).simulationSocketError,
        'Stream dropped',
      );

      // Mid-execution connection loss reports CONNECTION_LOST without claiming success
      when(
        () => api.interpretTranscript(
          config: any(named: 'config'),
          transcript: 'move left',
          language: 'en',
        ),
      ).thenAnswer(
        (_) async => const InterpretResult(
          status: InterpretationStatus.valid,
          transcript: 'move left',
          normalizedTranscript: 'move left',
          language: 'en',
          command: 'MOVE_LEFT',
          backendValidated: true,
          explanation: 'Matched',
          executionMode: ExecutionMode.simulation,
          isSimulated: true,
        ),
      );
      when(
        () => api.validateCommand(
          config: any(named: 'config'),
          command: 'MOVE_LEFT',
          language: 'en',
          source: 'manual',
        ),
      ).thenAnswer(
        (_) async => const ValidationResult(
          valid: true,
          command: 'MOVE_LEFT',
          language: 'en',
          executionMode: ExecutionMode.simulation,
          isSimulated: true,
          message: 'Valid',
        ),
      );
      when(
        () => api.sendCommand(
          config: any(named: 'config'),
          command: 'MOVE_LEFT',
          language: 'en',
          source: 'manual',
          requestId: any(named: 'requestId'),
        ),
      ).thenThrow(
        const ApiException(
          errorCode: 'BACKEND_UNREACHABLE',
          message: 'Socket closed',
        ),
      );

      controller.setLanguage(AppLanguage.en);
      await controller.submitManualTranscript('move left');
      await controller.confirmAndExecute();

      final state = container.read(voiceControlProvider);
      expect(state.lifecycleState, CommandLifecycleState.connectionLost);
      expect(state.connectionLostDuringExecution, isTrue);
    });

    test('cancellation aborts listening without executing commands', () async {
      final container = createContainer();
      final controller = container.read(voiceControlProvider.notifier);
      await controller.initializeApp();
      await controller.startListening();
      capturedOnResult!(
        const SpeechTranscriptEvent(
          recognizedWords: 'حرك لليسار',
          finalResult: false,
        ),
      );

      await controller.cancelListening();
      capturedOnStatus?.call('done');
      capturedOnError?.call(
        const SpeechFailure(
          type: SpeechErrorType.timeout,
          rawCode: 'error_speech_timeout',
          messageEn: 'timeout',
          messageAr: 'timeout',
        ),
      );

      final state = container.read(voiceControlProvider);
      expect(state.lifecycleState, CommandLifecycleState.cancelled);
      expect(state.awaitingConfirmation, isFalse);
      verify(() => speech.cancelListening()).called(1);
    });

    test('uses /robot/estop/reset for clearEmergencyStop and surfaces timeout stop status', () async {
      when(() => api.clearEmergencyStop(any())).thenAnswer(
        (_) async => const RobotStatus(
          executionMode: ExecutionMode.hardware,
          isSimulated: false,
          hardwareConnected: true,
          adapterName: 'external_ros2_bridge',
          connected: true,
          motionState: 'IDLE',
          gripperState: 'OPEN',
          emergencyStopped: false,
          physicalEstopVerified: true,
        ),
      );
      when(
        () => api.interpretTranscript(
          config: any(named: 'config'),
          transcript: 'move left',
          language: 'en',
        ),
      ).thenAnswer(
        (_) async => const InterpretResult(
          status: InterpretationStatus.valid,
          transcript: 'move left',
          normalizedTranscript: 'move left',
          language: 'en',
          command: 'MOVE_LEFT',
          backendValidated: true,
          explanation: 'Matched',
          executionMode: ExecutionMode.hardware,
          isSimulated: false,
        ),
      );
      when(
        () => api.validateCommand(
          config: any(named: 'config'),
          command: 'MOVE_LEFT',
          language: 'en',
          source: 'manual',
        ),
      ).thenAnswer(
        (_) async => const ValidationResult(
          valid: true,
          command: 'MOVE_LEFT',
          language: 'en',
          executionMode: ExecutionMode.hardware,
          isSimulated: false,
          message: 'Valid',
        ),
      );
      when(
        () => api.sendCommand(
          config: any(named: 'config'),
          command: 'MOVE_LEFT',
          language: 'en',
          source: 'manual',
          requestId: any(named: 'requestId'),
        ),
      ).thenThrow(
        const ApiException(
          statusCode: 504,
          errorCode: 'COMMAND_TIMEOUT',
          message: 'Timed out.',
          details: {'stop_confirmed': false},
        ),
      );

      final container = createContainer();
      final controller = container.read(voiceControlProvider.notifier);
      await controller.initializeApp();

      controller.setLanguage(AppLanguage.en);
      await controller.submitManualTranscript('move left');
      await controller.confirmAndExecute();

      expect(
        container.read(voiceControlProvider).pipelineErrorMessage,
        contains('stop confirmation failed'),
      );

      await controller.clearEmergencyStop();
      verify(() => api.clearEmergencyStop(any())).called(1);
    });
  });
}
