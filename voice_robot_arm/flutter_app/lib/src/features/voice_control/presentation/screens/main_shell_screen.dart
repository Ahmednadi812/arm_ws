import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/features/simulation/presentation/screens/simulation_screen.dart';
import 'package:voice_robot_arm/src/features/voice_control/presentation/controllers/voice_control_controller.dart';
import 'package:voice_robot_arm/src/features/voice_control/presentation/screens/voice_control_screen.dart';
import 'package:voice_robot_arm/src/features/voice_control/presentation/widgets/emergency_stop_bar.dart';
import 'package:voice_robot_arm/src/features/voice_control/presentation/widgets/settings_sheet.dart';

class MainShellScreen extends ConsumerStatefulWidget {
  final bool autoInitialize;

  const MainShellScreen({
    super.key,
    this.autoInitialize = true,
  });

  @override
  ConsumerState<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends ConsumerState<MainShellScreen> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    if (widget.autoInitialize) {
      Future.microtask(
        () => ref.read(voiceControlProvider.notifier).initializeApp(),
      );
    }
  }

  void _openSettingsSheet(AppStrings strings, String currentUrl) {
    final controller = ref.read(voiceControlProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ConnectionSettingsSheet(
        strings: strings,
        initialUrl: currentUrl,
        onTestConnection: (url, token) =>
            controller.testConnection(baseUrl: url, apiToken: token),
        onSave: (url, token) =>
            controller.updateConnectionSettings(baseUrl: url, apiToken: token),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(voiceControlProvider);
    final controller = ref.read(voiceControlProvider.notifier);
    final strings = AppStrings(state.selectedLanguage);

    return Directionality(
      textDirection: strings.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _selectedIndex == 0
                ? strings.appTitle
                : strings.simulationScreenTitle,
          ),
          actions: [
            IconButton(
              key: const Key('open_settings_button'),
              tooltip: strings.settingsTitle,
              onPressed: () =>
                  _openSettingsSheet(strings, state.connectionConfig.baseUrl),
              icon: const Icon(Icons.tune_rounded),
            ),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Expanded(
                child: IndexedStack(
                  index: _selectedIndex,
                  children: [
                    VoiceControlTab(
                      onOpenSettings: () => _openSettingsSheet(
                        strings,
                        state.connectionConfig.baseUrl,
                      ),
                      onOpenSimulation: () => setState(() => _selectedIndex = 1),
                    ),
                    SimulationScreen(
                      onOpenSettings: () => _openSettingsSheet(
                        strings,
                        state.connectionConfig.baseUrl,
                      ),
                      onOpenVoiceTab: () => setState(() => _selectedIndex = 0),
                    ),
                  ],
                ),
              ),
              EmergencyStopBar(
                strings: strings,
                isSimulated: state.isSimulated,
                emergencyStopped: state.robotStatus?.emergencyStopped ?? false,
                onEmergencyStop: controller.triggerEmergencyStop,
                onResetSimulatorEstop: controller.resetSimulatorEstop,
              ),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (index) => setState(() => _selectedIndex = index),
          destinations: [
            NavigationDestination(
              key: const Key('nav_voice_tab'),
              icon: const Icon(Icons.mic_none_rounded),
              selectedIcon: const Icon(Icons.mic_rounded),
              label: strings.voiceTabLabel,
            ),
            NavigationDestination(
              key: const Key('nav_simulation_tab'),
              icon: const Icon(Icons.view_in_ar_outlined),
              selectedIcon: const Icon(Icons.view_in_ar_rounded),
              label: strings.simulationTabLabel,
            ),
          ],
        ),
      ),
    );
  }
}
