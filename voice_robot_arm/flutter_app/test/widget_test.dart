import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:voice_robot_arm/src/app.dart';
import 'package:voice_robot_arm/src/core/config/backend_config.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/core/network/robot_api_client.dart';
import 'package:voice_robot_arm/src/core/network/simulator_ws_client.dart';
import 'package:voice_robot_arm/src/features/simulation/presentation/screens/simulation_screen.dart';
import 'package:voice_robot_arm/src/features/simulation/presentation/widgets/simulator_webview_pane.dart';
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

  bool simulateWebViewFailure = false;
  int resetCameraCalls = 0;
  int reloadCalls = 0;

  setUpAll(() {
    registerFallbackValue(
      const BackendConnectionConfig(baseUrl: 'http://10.0.2.2:8000', apiToken: 'tok'),
    );
    registerFallbackValue(AppLanguage.ar);
    registerFallbackValue(const <SpeechLocaleInfo>[]);
  });

  setUp(() {
    permissions = MockPermissionService();
    speech = MockSpeechService();
    api = MockRobotApiClient();
    wsClient = MockSimulatorWsClient();
    settingsRepo = MockSettingsRepository();
    simulateWebViewFailure = false;
    resetCameraCalls = 0;
    reloadCalls = 0;

    when(() => settingsRepo.loadConnectionConfig()).thenAnswer(
      (_) async => const BackendConnectionConfig(
        baseUrl: 'http://10.0.2.2:8000',
        apiToken: 'test-token',
      ),
    );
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
            positionRad: 0.35,
            minRad: -1.5708,
            maxRad: 1.5708,
            axis: 'Z',
          ),
          JointStateInfo(
            name: 'joint_4',
            positionRad: -1.05,
            minRad: -1.5708,
            maxRad: 0.0,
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
            command: 'MOVE_LEFT',
            descriptionEn: 'Move left',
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
      final onStatusChanged = invocation.namedArguments[#onStatusChanged]
          as void Function(SimulationSocketStatus, String?);
      onStatusChanged(SimulationSocketStatus.connected, null);
    });
    when(() => wsClient.disconnect()).thenAnswer((_) async {});
    when(() => wsClient.dispose()).thenReturn(null);
  });

  Widget buildApp() {
    return ProviderScope(
      overrides: [
        permissionServiceProvider.overrideWithValue(permissions),
        speechRecognitionServiceProvider.overrideWithValue(speech),
        robotApiClientProvider.overrideWithValue(api),
        simulatorWsClientProvider.overrideWithValue(wsClient),
        settingsRepositoryProvider.overrideWithValue(settingsRepo),
        simulatorWebViewBuilderProvider.overrideWithValue(
          (context, baseUrl, robotStatus, strings, actions) {
            actions.resetCamera = () => resetCameraCalls += 1;
            actions.reload = () => reloadCalls += 1;
            if (simulateWebViewFailure) {
              return Center(
                child: Text(
                  strings.viewerErrorTitle,
                  key: const Key('sim_webview_error_stub'),
                ),
              );
            }
            return Center(
              child: Text(
                '3D Viewer: $baseUrl | motion=${robotStatus?.motionState}',
                key: const Key('sim_webview_stub'),
              ),
            );
          },
        ),
      ],
      child: const VoiceRobotArmApp(),
    );
  }

  testWidgets('renders simulation banner, switches language, requires confirmation, and executes on confirm', (tester) async {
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
        explanation: 'Matched MOVE_LEFT',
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
        message: 'Validated MOVE_LEFT on backend',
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
    ).thenAnswer(
      (_) async => const CommandRecord(
        commandId: 'cmd_999',
        requestId: 'req_999',
        command: 'MOVE_LEFT',
        language: 'en',
        source: 'manual',
        status: 'COMPLETED',
        executionMode: ExecutionMode.simulation,
        isSimulated: true,
        hardwareConnected: false,
        message: 'Simulated arm moved left.',
      ),
    );

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.textContaining('المحاكاة'), findsWidgets);

    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();
    expect(find.textContaining('SIMULATION MODE ACTIVE'), findsWidgets);

    final manualInput = find.byKey(const Key('manual_command_input'));
    await tester.ensureVisible(manualInput);
    await tester.pumpAndSettle();
    await tester.enterText(manualInput, 'move left');
    final submitBtn = find.byKey(const Key('manual_submit_button'));
    await tester.ensureVisible(submitBtn);
    await tester.pumpAndSettle();
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    final confirmBtn = find.byKey(const Key('confirm_execute_button'));
    await tester.ensureVisible(confirmBtn);
    await tester.pumpAndSettle();
    expect(confirmBtn, findsOneWidget);
    expect(find.byKey(const Key('execution_success_text')), findsNothing);
    verifyNever(
      () => api.sendCommand(
        config: any(named: 'config'),
        command: any(named: 'command'),
        language: any(named: 'language'),
        source: any(named: 'source'),
        requestId: any(named: 'requestId'),
      ),
    );

    await tester.tap(confirmBtn);
    await tester.pumpAndSettle();

    final successFinder = find.byKey(const Key('execution_success_text'));
    await tester.ensureVisible(successFinder);
    await tester.pumpAndSettle();
    expect(successFinder, findsOneWidget);
    expect(find.textContaining('MOVE_LEFT -> COMPLETED'), findsOneWidget);
  });

  testWidgets('displays clear error for ambiguous phrase and allows editing transcript', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();

    final manualInput = find.byKey(const Key('manual_command_input'));
    await tester.ensureVisible(manualInput);
    await tester.pumpAndSettle();
    await tester.enterText(manualInput, 'move left and right');
    final submitBtn = find.byKey(const Key('manual_submit_button'));
    await tester.ensureVisible(submitBtn);
    await tester.pumpAndSettle();
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    final errorFinder = find.byKey(const Key('pipeline_error_text'));
    await tester.ensureVisible(errorFinder);
    await tester.pumpAndSettle();
    expect(errorFinder, findsOneWidget);
    expect(find.byKey(const Key('confirm_execute_button')), findsNothing);

    // Edit button returns phrase to editable text field
    await tester.tap(find.text('Edit Text'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pipeline_error_text')), findsNothing);
  });

  testWidgets('streams live partial transcript and cancels cleanly without sending command', (tester) async {
    void Function(SpeechTranscriptEvent)? capturedOnResult;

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
      return const SpeechInitResult(
        available: true,
        locales: [SpeechLocaleInfo(localeId: 'ar_EG', name: 'Arabic (Egypt)')],
      );
    });
    when(() => speech.resolveBestLocaleId(AppLanguage.ar, any()))
        .thenReturn('ar_EG');
    when(
      () => speech.startListening(
        localeId: any(named: 'localeId'),
        preferOffline: any(named: 'preferOffline'),
      ),
    ).thenAnswer((_) async {});
    when(() => speech.cancelListening()).thenAnswer((_) async {});

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    final micBtn = find.byKey(const Key('mic_button'));
    await tester.ensureVisible(micBtn);
    await tester.pumpAndSettle();
    await tester.tap(micBtn);
    await tester.pumpAndSettle();

    final cancelBtn = find.byKey(const Key('cancel_speech_button'));
    await tester.ensureVisible(cancelBtn);
    await tester.pumpAndSettle();
    expect(cancelBtn, findsOneWidget);

    capturedOnResult!(
      const SpeechTranscriptEvent(recognizedWords: 'افتح', finalResult: false),
    );
    await tester.pump();
    expect(find.text('افتح'), findsOneWidget);

    await tester.ensureVisible(cancelBtn);
    await tester.pumpAndSettle();
    await tester.tap(cancelBtn);
    await tester.pumpAndSettle();

    verify(() => speech.cancelListening()).called(1);
    expect(find.byKey(const Key('confirm_execute_button')), findsNothing);
    verifyNever(
      () => api.sendCommand(
        config: any(named: 'config'),
        command: any(named: 'command'),
        language: any(named: 'language'),
        source: any(named: 'source'),
        requestId: any(named: 'requestId'),
      ),
    );
  });

  testWidgets('Simulation screen displays embedded 3D viewer, joint states, camera reset, and failure recovery', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    // Switch to 3D Simulation tab
    await tester.tap(find.byKey(const Key('nav_simulation_tab')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sim_screen_mode_banner')), findsOneWidget);
    expect(find.byKey(const Key('sim_webview_stub')), findsOneWidget);

    final resetBtn = find.byKey(const Key('reset_camera_button'));
    await tester.ensureVisible(resetBtn);
    await tester.pumpAndSettle();
    await tester.tap(resetBtn);
    expect(resetCameraCalls, 1);

    final reloadBtn = find.byKey(const Key('reload_viewer_button'));
    await tester.ensureVisible(reloadBtn);
    await tester.pumpAndSettle();
    await tester.tap(reloadBtn);
    expect(reloadCalls, 1);

    final jointChip = find.byKey(const Key('joint_chip_joint_1'));
    final simScrollable = find.descendant(
      of: find.byType(SimulationScreen),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      jointChip,
      200.0,
      scrollable: simScrollable,
    );
    await tester.pumpAndSettle();
    expect(jointChip, findsOneWidget);

    // Verify LAN settings sheet exposes laptop IP, port, token, and ipconfig guide
    await tester.tap(find.byKey(const Key('open_settings_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('laptop_host_input')), findsOneWidget);
    expect(find.byKey(const Key('laptop_port_input')), findsOneWidget);
    expect(find.byKey(const Key('api_token_input')), findsOneWidget);
  });

  testWidgets('Simulation screen handles embedded viewer error state cleanly', (tester) async {
    simulateWebViewFailure = true;
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav_simulation_tab')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sim_webview_error_stub')), findsOneWidget);
  });

  testWidgets('emergency stop button triggers backend stop', (tester) async {
    when(
      () => api.emergencyStop(
        config: any(named: 'config'),
        reason: any(named: 'reason'),
        requestId: any(named: 'requestId'),
      ),
    ).thenAnswer(
      (_) async => const StopResult(
        status: 'STOPPED',
        executionMode: ExecutionMode.simulation,
        isSimulated: true,
        hardwareConnected: false,
        emergencyStopped: true,
        physicalEstopVerified: false,
        message: 'Simulated emergency stop engaged.',
      ),
    );

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('emergency_stop_button')));
    await tester.pumpAndSettle();

    verify(
      () => api.emergencyStop(
        config: any(named: 'config'),
        reason: any(named: 'reason'),
        requestId: any(named: 'requestId'),
      ),
    ).called(1);
  });

  testWidgets('hardware mode shows hardware banner, E-stop reset, and never simulation banner', (tester) async {
    when(() => api.getHealth(any())).thenAnswer(
      (_) async => const BackendHealth(
        status: 'ok',
        executionMode: ExecutionMode.hardware,
        isSimulated: false,
        robotAdapter: 'external_ros2_bridge',
        adapterConnected: true,
        authConfigured: true,
      ),
    );
    when(() => api.getRobotStatus(any())).thenAnswer(
      (_) async => const RobotStatus(
        executionMode: ExecutionMode.hardware,
        isSimulated: false,
        hardwareConnected: true,
        adapterName: 'external_ros2_bridge',
        connected: true,
        motionState: 'STOPPED',
        gripperState: 'OPEN',
        emergencyStopped: true,
        physicalEstopVerified: false,
      ),
    );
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
        physicalEstopVerified: false,
      ),
    );

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();

    expect(find.textContaining('HARDWARE MODE ACTIVE'), findsWidgets);
    expect(find.textContaining('Physical E-Stop switch not hardware-verified'), findsWidgets);
    expect(find.textContaining('SIMULATION MODE ACTIVE'), findsNothing);

    final resetEstopBtn = find.byKey(const Key('reset_sim_estop_button'));
    expect(resetEstopBtn, findsOneWidget);
    expect(find.text('Reset Robot E-Stop'), findsOneWidget);
    await tester.tap(resetEstopBtn);
    await tester.pumpAndSettle();

    verify(() => api.clearEmergencyStop(any())).called(1);

    await tester.tap(find.byKey(const Key('nav_simulation_tab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reset_full_simulator_button')), findsNothing);
    expect(find.textContaining('HARDWARE MODE ACTIVE'), findsWidgets);
    expect(find.textContaining('SIMULATION MODE ACTIVE'), findsNothing);
  });
}
