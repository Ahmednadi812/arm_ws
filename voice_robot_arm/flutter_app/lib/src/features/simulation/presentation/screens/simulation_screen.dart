import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/core/theme/app_theme.dart';
import 'package:voice_robot_arm/src/features/simulation/presentation/widgets/simulator_webview_pane.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/command_models.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/pipeline_state.dart';
import 'package:voice_robot_arm/src/features/voice_control/presentation/controllers/voice_control_controller.dart';

class SimulationScreen extends ConsumerStatefulWidget {
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenVoiceTab;

  const SimulationScreen({
    super.key,
    required this.onOpenSettings,
    required this.onOpenVoiceTab,
  });

  @override
  ConsumerState<SimulationScreen> createState() => _SimulationScreenState();
}

class _SimulationScreenState extends ConsumerState<SimulationScreen> {
  final SimulatorViewerActions _viewerActions = SimulatorViewerActions();

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(voiceControlProvider);
    final controller = ref.read(voiceControlProvider.notifier);
    final strings = AppStrings(state.selectedLanguage);
    final viewerBuilder = ref.watch(simulatorWebViewBuilderProvider);
    final theme = Theme.of(context);
    final robot = state.robotStatus;

    final (backendLabel, backendColor) = switch (state.backendStatus) {
      BackendConnectionStatus.connected => (strings.connected, AppColors.success),
      BackendConnectionStatus.checking => (strings.checking, AppColors.info),
      BackendConnectionStatus.authRequired => (strings.authMissing, AppColors.warning),
      BackendConnectionStatus.offline => (strings.disconnected, AppColors.error),
    };

    final (streamLabel, streamColor) = switch (state.simulationSocketStatus) {
      SimulationSocketStatus.connected => (strings.connected, AppColors.success),
      SimulationSocketStatus.connecting => (strings.checking, AppColors.info),
      SimulationSocketStatus.reconnecting => (strings.reconnecting, AppColors.warning),
      SimulationSocketStatus.error => (strings.disconnected, AppColors.error),
      SimulationSocketStatus.disconnected => (strings.disconnected, AppColors.error),
    };

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Container(
          key: const Key('sim_screen_mode_banner'),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: AppColors.simulationBannerBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
          ),
          child: Row(
            children: [
              const Icon(Icons.science_outlined, size: 20, color: AppColors.simulationBannerFg),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  '${strings.simulationBanner}\n${strings.urdfPlaceholderCaption}',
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    _StatusChip(
                      label: '${strings.backendLabel}: $backendLabel',
                      color: backendColor,
                      icon: Icons.dns_outlined,
                    ),
                    _StatusChip(
                      label: '${strings.simStreamLabel}: $streamLabel',
                      color: streamColor,
                      icon: Icons.sensors_outlined,
                    ),
                    _StatusChip(
                      label:
                          '${strings.executionStateLabel}: ${state.lifecycleState.label}',
                      color: AppColors.info,
                      icon: Icons.timeline_rounded,
                    ),
                  ],
                ),
                if (state.simulationSocketError != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    state.simulationSocketError!,
                    key: const Key('sim_stream_error_text'),
                    style: theme.textTheme.bodySmall?.copyWith(color: AppColors.error),
                  ),
                ],
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${strings.lastCommandLabel}: ${robot?.lastCommand ?? '-'} '
                        '(${robot?.motionState ?? 'UNKNOWN'} • ${robot?.gripperState ?? 'UNKNOWN'})',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('reconnect_stream_button'),
                      onPressed: () {
                        controller.refreshBackendStatus();
                        _viewerActions.reload?.call();
                      },
                      icon: const Icon(Icons.sync, size: 18),
                      label: Text(strings.reconnectStream),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 290,
                child: viewerBuilder(
                  context,
                  state.connectionConfig.baseUrl,
                  robot,
                  strings,
                  _viewerActions,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                child: Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('reset_camera_button'),
                      onPressed: () => _viewerActions.resetCamera?.call(),
                      icon: const Icon(Icons.center_focus_strong_outlined, size: 18),
                      label: Text(strings.resetCamera),
                    ),
                    OutlinedButton.icon(
                      key: const Key('reload_viewer_button'),
                      onPressed: () => _viewerActions.reload?.call(),
                      icon: const Icon(Icons.refresh, size: 18),
                      label: Text(strings.reloadViewer),
                    ),
                    TextButton.icon(
                      onPressed: widget.onOpenSettings,
                      icon: const Icon(Icons.settings_outlined, size: 18),
                      label: Text(strings.settingsTitle.split(' ').first),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        // Inline voice control & confirmation strip right inside Simulation screen
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    FilledButton.icon(
                      key: const Key('sim_quick_mic_button'),
                      style: FilledButton.styleFrom(
                        backgroundColor: state.isListening
                            ? AppColors.error
                            : theme.colorScheme.primary,
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: state.isExecuting
                          ? null
                          : (state.isListening
                              ? controller.stopListening
                              : controller.startListening),
                      icon: Icon(state.isListening ? Icons.stop : Icons.mic),
                      label: Text(
                        state.isListening ? strings.stopListening : strings.tapToSpeak,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        state.liveTranscript.isEmpty
                            ? strings.noTranscriptYet
                            : state.liveTranscript,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: widget.onOpenVoiceTab,
                      child: Text(strings.voiceTabLabel),
                    ),
                  ],
                ),
                if (state.canConfirmExecution) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          key: const Key('sim_confirm_execute_button'),
                          onPressed: controller.confirmAndExecute,
                          icon: const Icon(Icons.check_circle_outline),
                          label: Text(
                            '${strings.confirmAndExecute}: ${state.interpretedCommand}',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      OutlinedButton(
                        onPressed: controller.clearPendingConfirmation,
                        child: Text(strings.cancelAction),
                      ),
                    ],
                  ),
                ],
                if (state.pipelineErrorMessage != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    state.pipelineErrorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(color: AppColors.error),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  strings.jointStatesTitle,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppSpacing.xs),
                if (robot == null || robot.jointStates.isEmpty)
                  Text(
                    strings.disconnected,
                    style: theme.textTheme.bodySmall,
                  )
                else
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: robot.jointStates.map((JointStateInfo j) {
                      final mimicLabel =
                          j.mimicOf != null ? ' (mimic ${j.mimicOf})' : '';
                      return Chip(
                        key: Key('joint_chip_${j.name}'),
                        label: Text(
                          '${j.name} [${j.axis}]: '
                          '${j.positionDegrees.toStringAsFixed(1)}° '
                          '(${j.positionRad.toStringAsFixed(2)} rad)$mimicLabel',
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  final IconData icon;

  const _StatusChip({
    required this.label,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
