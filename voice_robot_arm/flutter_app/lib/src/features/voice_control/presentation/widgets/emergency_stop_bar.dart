import 'package:flutter/material.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/core/theme/app_theme.dart';

class EmergencyStopBar extends StatelessWidget {
  final AppStrings strings;
  final bool isSimulated;
  final bool emergencyStopped;
  final VoidCallback onEmergencyStop;
  final VoidCallback onResetSimulatorEstop;

  const EmergencyStopBar({
    super.key,
    required this.strings,
    required this.isSimulated,
    required this.emergencyStopped,
    required this.onEmergencyStop,
    required this.onResetSimulatorEstop,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              key: const Key('emergency_stop_button'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 52),
              ),
              onPressed: onEmergencyStop,
              icon: const Icon(Icons.emergency_outlined),
              label: Text(
                strings.emergencyStop,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            if (emergencyStopped) ...[
              const SizedBox(height: AppSpacing.xs),
              OutlinedButton.icon(
                key: const Key('reset_sim_estop_button'),
                onPressed: onResetSimulatorEstop,
                icon: const Icon(Icons.restart_alt),
                label: Text(
                  isSimulated
                      ? strings.resetSimEstop
                      : strings.resetHardwareEstop,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
