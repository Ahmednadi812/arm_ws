import 'package:flutter/material.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/core/theme/app_theme.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/command_models.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/pipeline_state.dart';

class StatusHeader extends StatelessWidget {
  final VoiceControlState state;
  final AppStrings strings;
  final VoidCallback onRefresh;
  final VoidCallback onOpenSettings;

  const StatusHeader({
    super.key,
    required this.state,
    required this.strings,
    required this.onRefresh,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSim = state.isSimulated;
    final bannerText =
        state.backendHealth?.executionMode == ExecutionMode.hardwareUnconfigured
            ? strings.hardwareUnconfiguredBanner
            : strings.simulationBanner;

    final (backendLabel, backendColor) = switch (state.backendStatus) {
      BackendConnectionStatus.connected => (strings.connected, AppColors.success),
      BackendConnectionStatus.checking => (strings.checking, AppColors.info),
      BackendConnectionStatus.authRequired => (strings.authMissing, AppColors.warning),
      BackendConnectionStatus.offline => (strings.disconnected, AppColors.error),
    };

    final robot = state.robotStatus;
    final robotText = robot == null
        ? strings.disconnected
        : '${robot.motionState} • ${robot.gripperState}';
    final robotColor = (robot != null && robot.connected && !robot.emergencyStopped)
        ? AppColors.success
        : AppColors.error;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: isSim
                ? AppColors.simulationBannerBg
                : theme.colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: (isSim ? AppColors.warning : AppColors.error)
                  .withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            children: [
              Icon(
                isSim ? Icons.science_outlined : Icons.warning_amber_rounded,
                size: 20,
                color: AppColors.simulationBannerFg,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  bannerText,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.simulationBannerFg,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _StatusItem(
                        label: strings.backendLabel,
                        value: backendLabel,
                        color: backendColor,
                        icon: Icons.dns_outlined,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: _StatusItem(
                        label: strings.robotLabel,
                        value: robotText,
                        color: robotColor,
                        icon: Icons.precision_manufacturing_outlined,
                      ),
                    ),
                  ],
                ),
                if (robot?.simulatedPose != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'Sim Pose: x=${robot!.simulatedPose!.x.toStringAsFixed(2)}, '
                      'y=${robot.simulatedPose!.y.toStringAsFixed(2)}, '
                      'z=${robot.simulatedPose!.z.toStringAsFixed(2)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xs),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: state.isBusyBackend ? null : onRefresh,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: Text(strings.refreshStatus),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    OutlinedButton.icon(
                      onPressed: onOpenSettings,
                      icon: const Icon(Icons.settings_outlined, size: 18),
                      label: Text(strings.settingsTitle.split(' ').first),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusItem extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  const _StatusItem({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
