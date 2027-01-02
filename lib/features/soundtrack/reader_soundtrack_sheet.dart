import 'dart:async';

import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_drawer_theme.dart';
import '../../core/app_icon_button.dart';
import '../../core/app_icons.dart';
import '../../core/m3_motion.dart';
import '../../core/m3_surface.dart';
import '../../l10n/strings.dart';
import '../settings/app_settings.dart';
import 'soundtrack_controller.dart';
import 'soundtrack_models.dart';

/// Opens the reader's soundtrack sheet with plan status and the playing cue.
Future<void> showReaderSoundtrackSheet(
  BuildContext context, {
  required SoundtrackController controller,
  required VoidCallback onOpenSettings,
}) {
  return showM3Sheet<void>(
    context: context,
    isScrollControlled: true,
    theme: appDrawerBottomSheetTheme(context),
    builder: (sheetContext) => AppDrawerTheme(
      child: _ReaderSoundtrackSheet(
        controller: controller,
        onOpenSettings: () {
          Navigator.of(sheetContext).pop();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            onOpenSettings();
          });
        },
      ),
    ),
  );
}

class _ReaderSoundtrackSheet extends StatelessWidget {
  const _ReaderSoundtrackSheet({
    required this.controller,
    required this.onOpenSettings,
  });

  final SoundtrackController controller;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.88;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final settings = controller.settings;
        final currentSpine = controller.currentSpine;
        final currentState = controller.stateFor(currentSpine);
        final nextSpine = controller.nextSpine;
        final nextState = controller.stateFor(nextSpine);
        final active = settings.isActive;
        final playing = controller.playingCue;
        final playingTrack = playing == null
            ? null
            : controller.trackForCue(playing.cue);
        final currentTitle = controller.titleFor(currentSpine);
        final nextTitle = controller.titleFor(nextSpine);
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          AppStrings.soundtrackSection,
                          style: theme.textTheme.headlineSmallEmphasized,
                        ),
                      ),
                      AppIconButton(
                        tooltip: AppStrings.close,
                        onPressed: () => Navigator.of(context).pop(),
                        variant: AppIconButtonVariant.standard,
                        size: AppIconButtonSize.sm,
                        icon: const AppIcon(AppIcons.close, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    settings.backgroundMusic
                        ? AppStrings.soundtrackSheetBackgroundDescription
                        : AppStrings.soundtrackSheetDescription,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (!active)
                    _SetupCard(
                      enabled: settings.enabled,
                      onOpenSettings: onOpenSettings,
                    )
                  else ...[
                    if (controller.library.plannableTracks.isEmpty) ...[
                      _NoticeCard(
                        icon: AppIcons.library,
                        text: AppStrings.soundtrackNoTracksAvailable,
                        color: scheme.primary,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (playing != null && playingTrack != null) ...[
                      _NowPlayingCard(
                        playing: playing,
                        track: playingTrack,
                        onStop: controller.stopCurrentCue,
                      ),
                      const SizedBox(height: 12),
                    ] else if (settings.backgroundMusic &&
                        controller.playingBackgroundTrack != null) ...[
                      _BackgroundNowPlayingCard(
                        track: controller.playingBackgroundTrack!,
                        onStop: controller.stopCurrentCue,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (controller.playbackError != null) ...[
                      _NoticeCard(
                        icon: AppIcons.warning,
                        text: AppStrings.soundtrackPlaybackFailed(
                          controller.playbackError!,
                        ),
                        color: scheme.error,
                      ),
                      const SizedBox(height: 12),
                    ],
                    _SectionHeader(
                      label: AppStrings.soundtrackCurrentChapter,
                      title: currentTitle,
                    ),
                    _PlanStateCard(
                      state: currentState,
                      emptyText: AppStrings.soundtrackNoCues,
                      loadingText: AppStrings.soundtrackPlanning,
                      failedText: AppStrings.soundtrackPlanFailed,
                      cueBuilder: (state) => _CueList(
                        state: state,
                        playingKey: playing?.key,
                        trackFor: controller.trackForCue,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _SectionHeader(
                      label: AppStrings.soundtrackNextChapter,
                      title: nextTitle,
                    ),
                    _NextStateCard(
                      hasNext: nextSpine != null,
                      state: nextState,
                    ),
                    const SizedBox(height: 14),
                    _FullBookIndexSection(controller: controller),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            AppStrings.soundtrackPlannedWith(settings.model),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          key: const ValueKey('soundtrack-refresh-plans'),
                          onPressed: controller.isIndexing
                              ? null
                              : controller.refreshPlans,
                          icon: const AppIcon(AppIcons.rotate, size: 18),
                          label: const Text(AppStrings.soundtrackRefreshPlans),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        key: const ValueKey('soundtrack-open-settings'),
                        onPressed: onOpenSettings,
                        icon: const AppIcon(AppIcons.settings, size: 18),
                        label: const Text(AppStrings.soundtrackOpenSettings),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FullBookIndexSection extends StatelessWidget {
  const _FullBookIndexSection({required this.controller});

  final SoundtrackController controller;

  Future<void> _openDialog(BuildContext context) async {
    final result = await showDialog<({bool force})>(
      context: context,
      builder: (_) => _IndexBookDialog(controller: controller),
    );
    if (result == null || !controller.isActive) return;
    unawaited(controller.indexFullBook(force: result.force));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final progress = controller.indexProgress;
    final error = progress.error;
    final current = progress.total <= 0
        ? 0
        : (progress.processed + 1).clamp(1, progress.total);
    return AppCard(
      key: const ValueKey('soundtrack-index-section'),
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(AppIcons.library, size: 20, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  AppStrings.soundtrackIndexSection,
                  style: theme.textTheme.titleMediumEmphasized,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (progress.running) ...[
            Text(
              AppStrings.soundtrackIndexProgressLabel(current, progress.total),
              style: theme.textTheme.labelMediumEmphasized,
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress.total <= 0
                    ? null
                    : (progress.processed / progress.total).clamp(0.0, 1.0),
                minHeight: 6,
              ),
            ),
            if (progress.currentTitle != null &&
                progress.currentTitle!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                progress.currentTitle!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              AppStrings.soundtrackIndexContinues,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ] else ...[
            if (progress.hasResult && error != null) ...[
              Text(
                AppStrings.soundtrackIndexFailedTitle,
                style: theme.textTheme.titleSmallEmphasized?.copyWith(
                  color: scheme.error,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                AppStrings.soundtrackIndexFailedBody(error),
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ] else if (progress.hasResult) ...[
              Row(
                children: [
                  AppIcon(
                    AppIcons.checkCircle,
                    size: 18,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      AppStrings.soundtrackIndexDoneTitle,
                      style: theme.textTheme.titleSmallEmphasized,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                AppStrings.soundtrackIndexDoneBody(
                  progress.planned,
                  progress.reused,
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ] else
              Text(
                AppStrings.soundtrackIndexDescription,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const ValueKey('soundtrack-index-button'),
              onPressed: () => unawaited(_openDialog(context)),
              icon: const AppIcon(AppIcons.library, size: 18),
              label: Text(
                progress.hasResult && error == null
                    ? AppStrings.soundtrackIndexRerun
                    : AppStrings.soundtrackIndexAction,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _IndexBookDialog extends StatefulWidget {
  const _IndexBookDialog({required this.controller});

  final SoundtrackController controller;

  @override
  State<_IndexBookDialog> createState() => _IndexBookDialogState();
}

class _IndexBookDialogState extends State<_IndexBookDialog> {
  bool _force = false;
  bool _loading = true;
  int _request = 0;
  SoundtrackIndexEstimate? _estimate;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load(initial: true));
  }

  Future<void> _load({bool initial = false}) async {
    final request = ++_request;
    if (!initial) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final estimate = await widget.controller.estimateFullIndex(force: _force);
      if (!mounted || request != _request) return;
      setState(() {
        _estimate = estimate;
        _loading = false;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _estimate = null;
        _loading = false;
        _error = '$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final estimate = _estimate;
    return AlertDialog(
      title: const Text(AppStrings.soundtrackIndexDialogTitle),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                AppStrings.soundtrackIndexDialogDescription,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              if (_loading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    children: [
                      const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          AppStrings.soundtrackIndexEstimating,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                )
              else if (_error != null)
                Text(
                  '${AppStrings.soundtrackIndexEstimateFailed} $_error',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                )
              else if (estimate != null && estimate.requests == 0)
                Text(
                  AppStrings.soundtrackIndexNothingToDo,
                  style: theme.textTheme.bodyMedium,
                )
              else if (estimate != null) ...[
                if (estimate.alreadyIndexed > 0) ...[
                  Text(
                    AppStrings.soundtrackIndexAlreadyIndexed(
                      estimate.alreadyIndexed,
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                Text(
                  AppStrings.soundtrackIndexRequests(estimate.requests),
                  style: theme.textTheme.titleSmallEmphasized,
                ),
                const SizedBox(height: 2),
                Text(
                  AppStrings.soundtrackIndexTokens(
                    _formatTokenCount(estimate.estimatedInputTokens),
                  ),
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  switch (estimate.provider) {
                    SoundtrackDecisionProvider.jev =>
                      estimate.isFree
                          ? AppStrings.soundtrackIndexCostFree
                          : AppStrings.soundtrackIndexCostPaid(
                              _formatUsd(estimate.estimatedUsd ?? 0),
                            ),
                    SoundtrackDecisionProvider.openAiCompatible =>
                      AppStrings.soundtrackIndexCostUnknown,
                  },
                  style: theme.textTheme.bodyMediumEmphasized?.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  AppStrings.soundtrackIndexCostNote,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              CheckboxListTile(
                key: const ValueKey('soundtrack-index-reanalyze'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _force,
                onChanged: _loading
                    ? null
                    : (value) {
                        setState(() => _force = value ?? false);
                        unawaited(_load());
                      },
                title: Text(
                  AppStrings.soundtrackIndexReanalyze,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(AppStrings.cancel),
        ),
        FilledButton(
          key: const ValueKey('soundtrack-index-start'),
          onPressed:
              _loading ||
                  _error != null ||
                  estimate == null ||
                  estimate.requests == 0
              ? null
              : () => Navigator.of(context).pop((force: _force)),
          child: const Text(AppStrings.soundtrackIndexStart),
        ),
      ],
    );
  }
}

String _formatTokenCount(int tokens) {
  if (tokens >= 1000000) return '${(tokens / 1000000).toStringAsFixed(2)}M';
  if (tokens >= 1000) return '${(tokens / 1000).round()}k';
  return '$tokens';
}

String _formatUsd(double usd) {
  if (usd == 0) return r'$0.00';
  if (usd < 0.01) return '\$${usd.toStringAsFixed(4)}';
  return '\$${usd.toStringAsFixed(3)}';
}

class _SetupCard extends StatelessWidget {
  const _SetupCard({required this.enabled, required this.onOpenSettings});

  final bool enabled;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AppCard(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(
                enabled ? AppIcons.key : AppIcons.music,
                size: 22,
                color: scheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  enabled
                      ? AppStrings.soundtrackSetupTitle
                      : AppStrings.soundtrackOffTitle,
                  style: theme.textTheme.titleMediumEmphasized,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            enabled
                ? AppStrings.soundtrackSetupBody
                : AppStrings.soundtrackOffBody,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onOpenSettings,
            icon: const AppIcon(AppIcons.settings, size: 18),
            label: const Text(AppStrings.soundtrackOpenSettings),
          ),
        ],
      ),
    );
  }
}

class _NowPlayingCard extends StatelessWidget {
  const _NowPlayingCard({
    required this.playing,
    required this.track,
    required this.onStop,
  });

  final SoundtrackPlayingCue playing;
  final SoundtrackTrack track;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cue = playing.cue;
    return AppCard(
      color: scheme.secondaryContainer,
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      child: Row(
        children: [
          AppIcon(AppIcons.music, size: 22, color: scheme.onSecondaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppStrings.soundtrackActiveCueLabel,
                  style: theme.textTheme.labelMediumEmphasized?.copyWith(
                    color: scheme.onSecondaryContainer,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  track.title,
                  style: theme.textTheme.titleMediumEmphasized?.copyWith(
                    color: scheme.onSecondaryContainer,
                  ),
                ),
                if (cue.reason.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    cue.reason,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onStop,
            child: const Text(AppStrings.speechStop),
          ),
        ],
      ),
    );
  }
}

class _BackgroundNowPlayingCard extends StatelessWidget {
  const _BackgroundNowPlayingCard({
    required this.track,
    required this.onStop,
  });

  final SoundtrackTrack track;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AppCard(
      color: scheme.secondaryContainer,
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      child: Row(
        children: [
          AppIcon(AppIcons.music, size: 22, color: scheme.onSecondaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppStrings.soundtrackBackgroundNowPlayingLabel,
                  style: theme.textTheme.labelMediumEmphasized?.copyWith(
                    color: scheme.onSecondaryContainer,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  track.title,
                  style: theme.textTheme.titleMediumEmphasized?.copyWith(
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onStop,
            child: const Text(AppStrings.speechStop),
          ),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    required this.icon,
    required this.text,
    required this.color,
  });

  final AppIconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AppCard(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label, required this.title});

  final String label;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMediumEmphasized?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (title != null && title!.trim().isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(title!, style: theme.textTheme.titleMediumEmphasized),
          ],
        ],
      ),
    );
  }
}

class _PlanStateCard extends StatelessWidget {
  const _PlanStateCard({
    required this.state,
    required this.emptyText,
    required this.loadingText,
    required this.failedText,
    required this.cueBuilder,
  });

  final SoundtrackPlanState state;
  final String emptyText;
  final String loadingText;
  final String Function(String error) failedText;
  final Widget Function(SoundtrackPlanState state) cueBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    switch (state.phase) {
      case SoundtrackPlanPhase.loading:
        return AppCard(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(loadingText, style: theme.textTheme.bodyMedium),
              ),
            ],
          ),
        );
      case SoundtrackPlanPhase.failed:
        return _NoticeCard(
          icon: AppIcons.warning,
          text: failedText(state.error ?? ''),
          color: scheme.error,
        );
      case SoundtrackPlanPhase.ready:
        return cueBuilder(state);
      case SoundtrackPlanPhase.idle:
      case SoundtrackPlanPhase.empty:
        return AppCard(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          padding: const EdgeInsets.all(16),
          child: Text(
            emptyText,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        );
    }
  }
}

class _NextStateCard extends StatelessWidget {
  const _NextStateCard({required this.hasNext, required this.state});

  final bool hasNext;
  final SoundtrackPlanState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (!hasNext) {
      return AppCard(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        padding: const EdgeInsets.all(16),
        child: Text(
          AppStrings.soundtrackEndOfBook,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }
    switch (state.phase) {
      case SoundtrackPlanPhase.idle:
      case SoundtrackPlanPhase.loading:
        return AppCard(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  AppStrings.soundtrackPlanning,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        );
      case SoundtrackPlanPhase.failed:
        return _NoticeCard(
          icon: AppIcons.warning,
          text: AppStrings.soundtrackPlanFailed(state.error ?? ''),
          color: scheme.error,
        );
      case SoundtrackPlanPhase.empty:
        return AppCard(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          padding: const EdgeInsets.all(16),
          child: Text(
            AppStrings.soundtrackNextNoCues,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        );
      case SoundtrackPlanPhase.ready:
        final count = state.plan?.cues.length ?? 0;
        return AppCard(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              AppIcon(
                AppIcons.sparkles,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  AppStrings.soundtrackNextReady(count),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        );
    }
  }
}

class _CueList extends StatelessWidget {
  const _CueList({
    required this.state,
    required this.playingKey,
    required this.trackFor,
  });

  final SoundtrackPlanState state;
  final String? playingKey;
  final SoundtrackTrack? Function(SoundtrackCue cue) trackFor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final plan = state.plan;
    final cues = [
      for (final cue in plan?.cues ?? const <SoundtrackCue>[])
        if (trackFor(cue) != null) cue,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(
            AppStrings.soundtrackCuesPlanned(cues.length),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        for (var i = 0; i < cues.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _CueCard(
            cue: cues[i],
            track: trackFor(cues[i])!,
            spineIndex: plan!.spineIndex,
            playingKey: playingKey,
          ),
        ],
      ],
    );
  }
}

class _CueCard extends StatelessWidget {
  const _CueCard({
    required this.cue,
    required this.track,
    required this.spineIndex,
    required this.playingKey,
  });

  final SoundtrackCue cue;
  final SoundtrackTrack track;
  final int spineIndex;
  final String? playingKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final key =
        '$spineIndex:${cue.startOffset}:${cue.endOffset}:${cue.trackId}';
    final active = key == playingKey;
    return AppCard(
      color: active ? scheme.secondaryContainer : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(
            active ? AppIcons.music : AppIcons.sparkles,
            size: 20,
            color: active ? scheme.onSecondaryContainer : scheme.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  track.title,
                  style: theme.textTheme.titleMediumEmphasized?.copyWith(
                    color: active ? scheme.onSecondaryContainer : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${track.mood} · ${AppStrings.soundtrackPassageRange(cue.startPassage, cue.endPassage)}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: active
                        ? scheme.onSecondaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                ),
                if (cue.reason.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    cue.reason,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: active
                          ? scheme.onSecondaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (active) ...[
            const SizedBox(width: 8),
            Text(
              AppStrings.soundtrackActiveCueLabel,
              style: theme.textTheme.labelSmallEmphasized?.copyWith(
                color: scheme.onSecondaryContainer,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Small transient pill shown in the reader when a music cue begins.
class ReaderSoundtrackHud extends StatelessWidget {
  const ReaderSoundtrackHud({
    super.key,
    required this.colors,
    required this.track,
    required this.onStop,
    this.animate = true,
  });

  final ReaderColors colors;
  final SoundtrackTrack track;
  final VoidCallback onStop;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = colors.backgroundColor;
    final background = colors.foregroundColor;
    final labelStyle = theme.textTheme.labelMediumEmphasized?.copyWith(
      color: foreground,
    );
    return Semantics(
      liveRegion: true,
      child: Center(
        child: SpringSlide(
          offset: Offset.zero,
          initialOffset: const Offset(0, -1),
          spring: M3Motion.spatialFast,
          animate: animate,
          child: SpringFade(
            opacity: 1,
            initialOpacity: 0,
            spring: M3Motion.effectsFast,
            animate: animate,
            child: Material(
              color: background,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.only(left: 14, right: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIcon(AppIcons.music, size: 18, color: foreground),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        AppStrings.soundtrackNowPlaying(track.title),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: labelStyle,
                      ),
                    ),
                    const SizedBox(width: 2),
                    AppIconButton(
                      tooltip: AppStrings.soundtrackStop,
                      onPressed: onStop,
                      variant: AppIconButtonVariant.standard,
                      size: AppIconButtonSize.xs,
                      decoration: AppIconButtonDecoration(
                        foregroundColor: WidgetStatePropertyAll(foreground),
                      ),
                      icon: AppIcon(
                        AppIcons.close,
                        size: 18,
                        color: foreground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
