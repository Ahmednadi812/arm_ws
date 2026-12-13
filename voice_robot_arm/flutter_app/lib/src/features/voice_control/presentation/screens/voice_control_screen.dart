import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/core/theme/app_theme.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/pipeline_state.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/speech_models.dart';
import 'package:voice_robot_arm/src/features/voice_control/presentation/controllers/voice_control_controller.dart';
import 'package:voice_robot_arm/src/features/voice_control/presentation/widgets/pipeline_preview_card.dart';
import 'package:voice_robot_arm/src/features/voice_control/presentation/widgets/status_header.dart';
import 'package:voice_robot_arm/src/features/voice_control/presentation/widgets/voice_capture_card.dart';

class VoiceControlTab extends ConsumerStatefulWidget {
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenSimulation;

  const VoiceControlTab({
    super.key,
    required this.onOpenSettings,
    required this.onOpenSimulation,
  });

  @override
  ConsumerState<VoiceControlTab> createState() => _VoiceControlTabState();
}

class _VoiceControlTabState extends ConsumerState<VoiceControlTab> {
  final TextEditingController _manualController = TextEditingController();

  @override
  void dispose() {
    _manualController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<VoiceControlState>(voiceControlProvider, (prev, next) {
      final becameVoiceRecognized =
          next.speechPhase == SpeechSessionPhase.recognized &&
              next.activeSource == 'voice' &&
              next.liveTranscript.trim().isNotEmpty &&
              (prev?.speechPhase != SpeechSessionPhase.recognized ||
                  prev?.liveTranscript != next.liveTranscript ||
                  prev?.activeSource != 'voice');
      if (becameVoiceRecognized && _manualController.text != next.liveTranscript) {
        _manualController.value = TextEditingValue(
          text: next.liveTranscript,
          selection: TextSelection.collapsed(offset: next.liveTranscript.length),
        );
      }
    });

    final state = ref.watch(voiceControlProvider);
    final controller = ref.read(voiceControlProvider.notifier);
    final strings = AppStrings(state.selectedLanguage);

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        StatusHeader(
          state: state,
          strings: strings,
          onRefresh: controller.refreshBackendStatus,
          onOpenSettings: widget.onOpenSettings,
        ),
        const SizedBox(height: AppSpacing.sm),
        VoiceCaptureCard(
          state: state,
          strings: strings,
          manualController: _manualController,
          onLanguageChanged: controller.setLanguage,
          onPreferOfflineChanged: controller.setPreferOfflineSpeech,
          onMicPressed: controller.startListening,
          onStopListening: controller.stopListening,
          onCancelListening: controller.cancelListening,
          onOpenAppSettings: controller.openSystemAppSettings,
          onSubmitManual: () =>
              controller.submitManualTranscript(_manualController.text),
        ),
        const SizedBox(height: AppSpacing.sm),
        PipelinePreviewCard(
          state: state,
          strings: strings,
          onConfirmExecute: controller.confirmAndExecute,
          onEditTranscript: () {
            _manualController.text = state.liveTranscript;
            controller.clearPendingConfirmation();
          },
          onRetryVoice: controller.startListening,
          onOpenSimulation: widget.onOpenSimulation,
        ),
        const SizedBox(height: AppSpacing.sm),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  strings.commandHistory,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: AppSpacing.xs),
                if (state.commandHistory.isEmpty)
                  Text(
                    strings.noHistoryYet,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  )
                else
                  ...state.commandHistory.take(8).map(
                        (item) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            item.isCompleted
                                ? Icons.check_circle_outline
                                : Icons.info_outline,
                            color: item.isCompleted
                                ? AppColors.success
                                : AppColors.warning,
                          ),
                          title: Text('${item.command} (${item.status})'),
                          subtitle: Text(item.message),
                        ),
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
