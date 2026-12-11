import 'package:flutter/material.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/core/theme/app_theme.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/command_models.dart';

class ExecutionModeBanner extends StatelessWidget {
  final Key? bannerKey;
  final AppStrings strings;
  final ExecutionMode executionMode;
  final bool isSimulated;
  final RobotStatus? robotStatus;
  final bool includeModelNotice;

  const ExecutionModeBanner({
    super.key,
    this.bannerKey,
    required this.strings,
    required this.executionMode,
    required this.isSimulated,
    required this.robotStatus,
    this.includeModelNotice = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resolvedMode = robotStatus?.executionMode ?? executionMode;

    late final Color bgColor;
    late final Color borderColor;
    late final Color fgColor;
    late final IconData icon;
    late final String text;

    if (resolvedMode == ExecutionMode.hardwareUnconfigured) {
      bgColor = theme.colorScheme.errorContainer;
      borderColor = AppColors.error.withValues(alpha: 0.45);
      fgColor = theme.colorScheme.onErrorContainer;
      icon = Icons.warning_amber_rounded;
      text = strings.hardwareUnconfiguredBanner;
    } else if (resolvedMode == ExecutionMode.hardware || !isSimulated) {
      final hardwareDown = robotStatus != null &&
          (!robotStatus!.connected || !robotStatus!.hardwareConnected);
      if (hardwareDown) {
        bgColor = theme.colorScheme.errorContainer;
        borderColor = AppColors.error.withValues(alpha: 0.45);
        fgColor = theme.colorScheme.onErrorContainer;
        icon = Icons.link_off_rounded;
        text = strings.hardwareDisconnectedBanner;
      } else {
        bgColor = AppColors.success.withValues(alpha: 0.12);
        borderColor = AppColors.success.withValues(alpha: 0.45);
        fgColor = AppColors.success;
        icon = Icons.precision_manufacturing_outlined;
        final lines = <String>[
          strings.hardwareModeBanner,
          if (includeModelNotice) strings.hardwareModelCaption,
          if (robotStatus != null && !robotStatus!.physicalEstopVerified)
            strings.physicalEstopUnverifiedWarning,
        ];
        text = lines.join('\n');
      }
    } else {
      bgColor = AppColors.simulationBannerBg;
      borderColor = AppColors.warning.withValues(alpha: 0.4);
      fgColor = AppColors.simulationBannerFg;
      icon = Icons.science_outlined;
      text = includeModelNotice
          ? '${strings.simulationBanner}\n${strings.urdfPlaceholderCaption}'
          : strings.simulationBanner;
    }

    return Container(
      key: bannerKey,
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: fgColor),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.labelMedium?.copyWith(
                color: fgColor,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
