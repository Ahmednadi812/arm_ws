import 'package:flutter/material.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/core/theme/app_theme.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/pipeline_state.dart';

class PipelinePreviewCard extends StatelessWidget {
  final VoiceControlState state;
  final AppStrings strings;
  final VoidCallback onConfirmExecute;
  final VoidCallback onEditTranscript;
  final VoidCallback onRetryVoice;
  final VoidCallback? onOpenSimulation;

  const PipelinePreviewCard({
    super.key,
    required this.state,
    required this.strings,
    required this.onConfirmExecute,
    required this.onEditTranscript,
    required this.onRetryVoice,
    this.onOpenSimulation,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stage = state.pipelineStage;

    final speechDone = state.liveTranscript.trim().isNotEmpty &&
        stage != CommandPipelineStage.idle;
    final interpretedDone = state.interpretedCommand != null;
    final validatedDone = state.backendValidated;
    final executedDone = stage == CommandPipelineStage.executed &&
        (state.lastExecutionRecord?.isCompleted ?? false);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    strings.pipelineTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Chip(
                  key: const Key('lifecycle_state_chip'),
                  label: Text(
                    state.lifecycleState.label,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            _StageRow(label: strings.stageSpeech, done: speechDone),
            _StageRow(
              label: strings.stageInterpreted,
              done: interpretedDone,
              trailing: state.interpretedCommand,
            ),
            _StageRow(label: strings.stageValidated, done: validatedDone),
            _StageRow(label: strings.stageExecuted, done: executedDone),
            if (state.interpretationExplanation != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                state.interpretationExplanation!,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
              ),
            ],
            if (state.pipelineErrorMessage != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      state.pipelineErrorMessage!,
                      key: const Key('pipeline_error_text'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.error,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      children: [
                        OutlinedButton.icon(
                          onPressed: onEditTranscript,
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: Text(strings.editTranscript),
                        ),
                        TextButton.icon(
                          onPressed: onRetryVoice,
                          icon: const Icon(Icons.mic_none, size: 18),
                          label: Text(strings.retryVoice),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            if (state.canConfirmExecution) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.info.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.info.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      state.validationMessage ?? state.interpretedCommand!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            key: const Key('confirm_execute_button'),
                            onPressed: onConfirmExecute,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            icon: const Icon(Icons.check_circle_outline),
                            label: Text(strings.confirmAndExecute),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        OutlinedButton(
                          onPressed: onEditTranscript,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          child: Text(strings.editTranscript),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            if (stage == CommandPipelineStage.executing) ...[
              const SizedBox(height: AppSpacing.sm),
              const LinearProgressIndicator(),
            ],
            if (executedDone && state.lastExecutionRecord != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${state.lastExecutionRecord!.command} -> ${state.lastExecutionRecord!.status} '
                      '(${state.lastExecutionRecord!.executionMode.wireValue})\n'
                      '${state.lastExecutionRecord!.message}',
                      key: const Key('execution_success_text'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.success,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                    if (onOpenSimulation != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: onOpenSimulation,
                          icon: const Icon(Icons.view_in_ar_rounded, size: 18),
                          label: Text(strings.viewSimulation),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StageRow extends StatelessWidget {
  final String label;
  final bool done;
  final String? trailing;

  const _StageRow({
    required this.label,
    required this.done,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            done ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 18,
            color: done ? AppColors.success : theme.colorScheme.outline,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: done ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
          if (trailing != null)
            Chip(
              label: Text(trailing!),
              visualDensity: VisualDensity.compact,
            ),
        ],
      ),
    );
  }
}
