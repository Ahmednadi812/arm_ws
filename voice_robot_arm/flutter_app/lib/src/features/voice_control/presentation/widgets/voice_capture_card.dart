import 'package:flutter/material.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/core/theme/app_theme.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/pipeline_state.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/speech_models.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/voice_command_interpreter.dart';

class VoiceCaptureCard extends StatelessWidget {
  final VoiceControlState state;
  final AppStrings strings;
  final TextEditingController manualController;
  final ValueChanged<AppLanguage> onLanguageChanged;
  final ValueChanged<bool> onPreferOfflineChanged;
  final VoidCallback onMicPressed;
  final VoidCallback onStopListening;
  final VoidCallback onCancelListening;
  final VoidCallback onOpenAppSettings;
  final VoidCallback onSubmitManual;

  const VoiceCaptureCard({
    super.key,
    required this.state,
    required this.strings,
    required this.manualController,
    required this.onLanguageChanged,
    required this.onPreferOfflineChanged,
    required this.onMicPressed,
    required this.onStopListening,
    required this.onCancelListening,
    required this.onOpenAppSettings,
    required this.onSubmitManual,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isListening = state.isListening;
    final isProcessing = state.speechPhase == SpeechSessionPhase.processing ||
        state.speechPhase == SpeechSessionPhase.initializing ||
        state.speechPhase == SpeechSessionPhase.requestingPermission;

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
                    strings.voiceControlTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                SegmentedButton<AppLanguage>(
                  segments: AppLanguage.values
                      .map(
                        (lang) => ButtonSegment<AppLanguage>(
                          value: lang,
                          label: Text(lang == AppLanguage.ar ? 'العربية' : 'EN'),
                        ),
                      )
                      .toList(),
                  selected: {state.selectedLanguage},
                  onSelectionChanged: isListening
                      ? null
                      : (selection) => onLanguageChanged(selection.first),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: Text(
                    state.resolvedLocaleId != null
                        ? '${strings.recognitionLanguage}: ${state.resolvedLocaleId}'
                        : '${strings.recognitionLanguage}: ${state.selectedLanguage.displayName}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: state.selectedLanguageSupported
                          ? theme.colorScheme.onSurfaceVariant
                          : AppColors.error,
                    ),
                  ),
                ),
              ],
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: state.preferOfflineSpeech,
              onChanged: isListening ? null : onPreferOfflineChanged,
              title: Text(
                strings.preferOfflineLabel,
                style: theme.textTheme.bodySmall,
              ),
              subtitle: Text(
                strings.offlineCaveat,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Center(
              child: Column(
                children: [
                  Semantics(
                    button: true,
                    label: isListening ? strings.stopListening : strings.tapToSpeak,
                    child: SizedBox(
                      width: 80,
                      height: 80,
                      child: FilledButton(
                        key: const Key('mic_button'),
                        style: FilledButton.styleFrom(
                          shape: const CircleBorder(),
                          backgroundColor: isListening
                              ? AppColors.error
                              : theme.colorScheme.primary,
                        ),
                        onPressed: state.isExecuting
                            ? null
                            : (isListening ? onStopListening : onMicPressed),
                        child: Icon(
                          isListening ? Icons.stop_rounded : Icons.mic_rounded,
                          size: 36,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    isListening
                        ? strings.listeningNow
                        : (isProcessing
                            ? strings.processingSpeech
                            : strings.tapToSpeak),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: isListening ? AppColors.error : theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            if (isListening || isProcessing) ...[
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton.icon(
                    key: const Key('cancel_speech_button'),
                    onPressed: onCancelListening,
                    icon: const Icon(Icons.close),
                    label: Text(strings.cancelAction),
                  ),
                ],
              ),
            ],
            if (state.speechFailure != null) ...[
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
                      state.speechFailure!.localizedMessage(strings.isArabic),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.error,
                        height: 1.4,
                      ),
                    ),
                    if (state.speechFailure!.type ==
                        SpeechErrorType.permissionPermanentlyDenied) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton.icon(
                          onPressed: onOpenAppSettings,
                          icon: const Icon(Icons.settings_applications),
                          label: Text(strings.openSettings),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    strings.liveTranscriptTitle,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    state.liveTranscript.isEmpty
                        ? strings.noTranscriptYet
                        : state.liveTranscript,
                    key: const Key('live_transcript_text'),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      height: 1.45,
                      fontWeight: state.liveTranscript.isEmpty
                          ? FontWeight.normal
                          : FontWeight.w600,
                      color: state.liveTranscript.isEmpty
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                  if (state.normalizedTranscript != null &&
                      state.normalizedTranscript!.isNotEmpty &&
                      state.liveTranscript.trim().isNotEmpty &&
                      state.normalizedTranscript !=
                          VoiceCommandInterpreter.normalize(state.liveTranscript)) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    Row(
                      children: [
                        Icon(
                          Icons.auto_fix_high,
                          size: 14,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            state.normalizedTranscript!,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('manual_command_input'),
                    controller: manualController,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => onSubmitManual(),
                    decoration: InputDecoration(
                      hintText: strings.manualInputHint,
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                FilledButton.tonal(
                  key: const Key('manual_submit_button'),
                  onPressed: state.isExecuting ? null : onSubmitManual,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  child: Text(strings.interpretManual),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
