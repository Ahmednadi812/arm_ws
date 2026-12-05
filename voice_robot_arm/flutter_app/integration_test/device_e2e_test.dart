import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:voice_robot_arm/src/app.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/pipeline_state.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/speech_models.dart';
import 'package:voice_robot_arm/src/features/voice_control/presentation/controllers/voice_control_controller.dart';
import 'package:webview_flutter/webview_flutter.dart';

const String _e2eHost = String.fromEnvironment('E2E_HOST', defaultValue: '127.0.0.1');
const String _e2ePort = String.fromEnvironment('E2E_PORT', defaultValue: '8000');
const String _e2eToken = String.fromEnvironment('E2E_AUTH_TOKEN', defaultValue: '');

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 20),
  String reason = 'Timed out waiting for condition',
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 200));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (condition()) {
      await tester.pump(const Duration(milliseconds: 250));
      return;
    }
  }
  fail(reason);
}

Future<void> _pumpSteps(WidgetTester tester, [int steps = 4]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 200));
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Physical Android E2E: Speech service, Settings, Arabic/English commands, WebSocket, 3D WebView & E-Stop',
    (tester) async {
      assert(
        _e2eToken.isNotEmpty,
        'E2E_AUTH_TOKEN must be supplied via --dart-define=E2E_AUTH_TOKEN=...',
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const VoiceRobotArmApp(),
        ),
      );
      await _pumpSteps(tester, 5);

      // 0. Check real device microphone permission & speech recognition service availability
      final initialState = container.read(voiceControlProvider);
      debugPrint('DEVICE_E2E micPermission=${initialState.micPermission}');
      if (initialState.micPermission == MicPermissionState.granted) {
        final speechService = container.read(speechRecognitionServiceProvider);
        final initResult = await speechService.initialize(
          onResult: (_) {},
          onStatus: (_) {},
          onError: (_) {},
          onSoundLevel: (_) {},
        );
        final arLocale = speechService.resolveBestLocaleId(
          AppLanguage.ar,
          initResult.locales,
        );
        final enLocale = speechService.resolveBestLocaleId(
          AppLanguage.en,
          initResult.locales,
        );
        debugPrint(
          'DEVICE_E2E speechAvailable=${initResult.available} '
          'localeCount=${initResult.locales.length} '
          'arLocale=$arLocale enLocale=$enLocale',
        );
        expect(initResult.available, isTrue);
      }

      // 1. Configure Settings with live laptop backend over adb reverse
      await tester.tap(find.byKey(const Key('open_settings_button')));
      await _pumpSteps(tester, 4);

      await tester.enterText(find.byKey(const Key('laptop_host_input')), _e2eHost);
      await tester.enterText(find.byKey(const Key('laptop_port_input')), _e2ePort);
      await tester.enterText(find.byKey(const Key('api_token_input')), _e2eToken);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _pumpSteps(tester, 3);

      final strings = AppStrings(initialState.selectedLanguage);
      final testConnBtn = find.text(strings.testConnection);
      await tester.ensureVisible(testConnBtn);
      await tester.tap(testConnBtn);

      await _pumpUntil(
        tester,
        () => find.textContaining('Connected (SIMULATION').evaluate().isNotEmpty,
        reason: 'Expected Test Connection to report Connected (SIMULATION, ...)',
      );
      debugPrint('DEVICE_E2E Test Connection succeeded against live backend!');

      final saveBtn = find.text(strings.saveSettings);
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);

      await _pumpUntil(
        tester,
        () {
          final s = container.read(voiceControlProvider);
          return s.backendStatus == BackendConnectionStatus.connected &&
              s.simulationSocketStatus == SimulationSocketStatus.connected;
        },
        reason: 'Expected backend REST and /ws/simulator WebSocket to connect',
      );
      debugPrint('DEVICE_E2E REST & /ws/simulator WebSocket connected!');

      // 2. Execute Arabic manual command ("افتح الماسك") with confirmation gate
      final manualInput = find.byKey(const Key('manual_command_input'));
      await tester.ensureVisible(manualInput);
      await tester.enterText(manualInput, 'افتح الماسك');
      await _pumpSteps(tester, 3);

      final submitBtn = find.byKey(const Key('manual_submit_button'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);

      await _pumpUntil(
        tester,
        () => find.byKey(const Key('confirm_execute_button')).evaluate().isNotEmpty,
        reason: 'Expected confirmation gate after Arabic OPEN_GRIPPER interpretation',
      );
      expect(container.read(voiceControlProvider).interpretedCommand, 'OPEN_GRIPPER');

      final confirmBtn = find.byKey(const Key('confirm_execute_button'));
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);

      await _pumpUntil(
        tester,
        () => find.byKey(const Key('execution_success_text')).evaluate().isNotEmpty,
        reason: 'Expected COMPLETED execution feedback for Arabic command',
      );
      expect(find.textContaining('OPEN_GRIPPER'), findsWidgets);
      debugPrint('DEVICE_E2E Arabic command OPEN_GRIPPER executed & confirmed!');

      // 3. Execute English command ("move left") -> verify joint_1 updates to 0.35 via WebSocket
      await tester.ensureVisible(manualInput);
      await tester.enterText(manualInput, 'move left');
      await _pumpSteps(tester, 3);
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);

      await _pumpUntil(
        tester,
        () => find.byKey(const Key('confirm_execute_button')).evaluate().isNotEmpty,
        reason: 'Expected confirmation gate for English move left command',
      );
      expect(container.read(voiceControlProvider).interpretedCommand, 'MOVE_LEFT');

      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);

      await _pumpUntil(
        tester,
        () {
          final s = container.read(voiceControlProvider);
          final j1 = s.robotStatus?.jointStates.where((j) => j.name == 'joint_1').firstOrNull;
          return s.lifecycleState == CommandLifecycleState.completed &&
              j1 != null &&
              (j1.positionRad - 0.35).abs() < 0.01;
        },
        reason: 'Expected live WebSocket state to reflect joint_1 == 0.35 rad',
      );
      debugPrint('DEVICE_E2E MOVE_LEFT confirmed & joint_1=0.35 synced via WebSocket!');

      // 4. Open 3D Simulation tab and verify embedded WebViewWidget + 5 URDF joints + Reset Camera
      await tester.tap(find.byKey(const Key('nav_simulation_tab')));
      await _pumpUntil(
        tester,
        () =>
            find.byType(WebViewWidget).evaluate().isNotEmpty &&
            find.byType(CircularProgressIndicator).evaluate().isEmpty,
        timeout: const Duration(seconds: 20),
        reason: 'Expected Android System WebView to finish loading 3D visualizer',
      );
      await _pumpSteps(tester, 8);
      debugPrint('DEVICE_E2E_SIM_WEBVIEW_VISIBLE');

      expect(find.byKey(const Key('sim_screen_mode_banner')), findsOneWidget);
      expect(find.byType(WebViewWidget), findsOneWidget);
      expect(find.text(strings.viewerErrorTitle), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('reset_camera_button')));
      await tester.tap(find.byKey(const Key('reset_camera_button')));
      await _pumpSteps(tester, 12);

      final simScrollable = find.descendant(
        of: find.byType(IndexedStack),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('joint_chip_joint_5')),
        200,
        scrollable: simScrollable.last,
      );
      expect(find.byKey(const Key('joint_chip_joint_1')), findsOneWidget);
      expect(find.byKey(const Key('joint_chip_joint_4')), findsOneWidget);
      expect(find.byKey(const Key('joint_chip_joint_5')), findsOneWidget);
      expect(find.textContaining('0.35 rad'), findsOneWidget);
      debugPrint('DEVICE_E2E 3D Simulation WebView rendered cleanly with live joint telemetry!');

      // 5. Trigger persistent Emergency Stop & Reset Simulator
      await tester.tap(find.byKey(const Key('emergency_stop_button')));
      await _pumpUntil(
        tester,
        () => find.byKey(const Key('reset_sim_estop_button')).evaluate().isNotEmpty,
        reason: 'Expected E-Stop latch and Reset Simulator button to appear',
      );
      expect(container.read(voiceControlProvider).robotStatus?.emergencyStopped, isTrue);

      await tester.tap(find.byKey(const Key('reset_sim_estop_button')));
      await _pumpUntil(
        tester,
        () {
          final r = container.read(voiceControlProvider).robotStatus;
          return r != null && !r.emergencyStopped;
        },
        reason: 'Expected simulator E-Stop reset to clear emergencyStopped flag',
      );
      debugPrint('DEVICE_E2E E-Stop and simulator reset verified cleanly!');

      // Reset secure storage back to factory state so no temporary test token persists
      await container.read(voiceControlProvider.notifier).updateConnectionSettings(
            baseUrl: 'http://10.0.2.2:8000',
            apiToken: '',
          );
      await _pumpSteps(tester, 3);
    },
  );
}
