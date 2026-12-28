import 'dart:async';

import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_icons.dart';
import '../../core/m3_surface.dart';
import '../../l10n/strings.dart';
import '../settings/app_settings.dart';
import '../tts/speech_engine.dart';
import '../tts/tts_controller.dart';
import 'reader_ribbon.dart';
import '../../core/m3_switch_tile.dart';

/// Height of the read-aloud mini player, not counting the safe area.
const double readerTtsBarHeight = 48;

/// Total height reserved for the read-aloud bar.
const double readerTtsBarTotalHeight = readerTtsBarHeight;

/// Turns a speech failure into a message for the reader.
String speechErrorMessage(SpeechException error) => switch (error.kind) {
  SpeechExceptionKind.unavailable => AppStrings.listenUnavailableNoEngine,
  SpeechExceptionKind.noVoices => AppStrings.listenUnavailableNoVoices,
  SpeechExceptionKind.noText => AppStrings.listenNoText,
  SpeechExceptionKind.failed => AppStrings.speechFailed,
};

/// Mini player shown while a read-aloud session is active.
///
/// Replaces the Listen action in the reader bottom bar and stays visible while
/// the rest of the reader chrome is hidden. Uses the reader theme colors.
class ReaderTtsBar extends StatelessWidget {
  const ReaderTtsBar({
    super.key,
    required this.colors,
    required this.controller,
    this.onSettings,
  });

  final ReaderColors colors;
  final TtsController controller;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final fg = colors.foregroundColor;
        final muted = fg.withValues(alpha: 0.65);
        final playing = controller.isPlaying;
        final text = controller.currentText;
        final error = controller.error;
        final label = text.isNotEmpty
            ? text
            : error != null
            ? AppStrings.speechFailed
            : playing
            ? AppStrings.speechPlaying
            : AppStrings.speechPaused;
        return ReaderChromeBar(
          colors: colors,
          dividerTop: true,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: SizedBox(
                height: readerTtsBarHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final compact = constraints.maxWidth < 480;
                      final tiny = constraints.maxWidth < 360;
                      Widget iconButton(
                        IconData icon,
                        String tooltip,
                        VoidCallback? onTap,
                      ) => M3EIconButton(
                        tooltip: tooltip,
                        onPressed: onTap,
                        variant: M3EIconButtonVariant.standard,
                        size: M3EIconButtonSize.xs,
                        decoration: M3EIconButtonDecoration(
                          foregroundColor: WidgetStatePropertyAll(
                            onTap == null ? fg.withValues(alpha: 0.3) : fg,
                          ),
                        ),
                        icon: Icon(icon, size: 18),
                      );
                      Widget playButton(
                        IconData icon,
                        String tooltip,
                        VoidCallback? onTap,
                      ) => M3EIconButton(
                        tooltip: tooltip,
                        onPressed: onTap,
                        variant: M3EIconButtonVariant.tonal,
                        size: M3EIconButtonSize.xs,
                        decoration: M3EIconButtonDecoration(
                          backgroundColor: WidgetStatePropertyAll(
                            fg.withValues(alpha: 0.1),
                          ),
                          foregroundColor: WidgetStatePropertyAll(fg),
                        ),
                        icon: Icon(icon, size: 18),
                      );
                      return Row(
                        children: [
                          Icon(
                            error != null
                                ? AppIcons.warning
                                : playing
                                ? AppIcons.speech
                                : AppIcons.headphones,
                            size: 17,
                            color: error != null ? fg : muted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: error != null ? fg : muted,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                          if (!tiny)
                            iconButton(
                              AppIcons.skipPrevious,
                              AppStrings.speechPrevious,
                              () => unawaited(controller.previousSentence()),
                            ),
                          playButton(
                            playing ? AppIcons.pause : AppIcons.play,
                            playing
                                ? AppStrings.speechPause
                                : AppStrings.speechPlay,
                            error != null
                                ? () => unawaited(controller.retry())
                                : playing
                                ? () => unawaited(controller.pause())
                                : () => unawaited(controller.resume()),
                          ),
                          if (!tiny)
                            iconButton(
                              AppIcons.skipNext,
                              AppStrings.speechNext,
                              () => unawaited(controller.nextSentence()),
                            ),
                          if (!compact)
                            M3EButton.text(
                              onPressed: onSettings,
                              size: M3EButtonSize.xs,
                              decoration: M3EButtonDecoration(
                                foregroundColor: WidgetStatePropertyAll(muted),
                                minimumSize: const Size(44, 32),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                AppStrings.speechSpeed(
                                  controller.settings.rate,
                                ),
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: muted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          iconButton(
                            AppIcons.stop,
                            AppStrings.speechStop,
                            () => unawaited(controller.stop()),
                          ),
                          iconButton(
                            AppIcons.tune,
                            AppStrings.speechSettings,
                            onSettings,
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Opens the speech configuration sheet.
///
/// Pass [controller] from a reader to apply changes to the running session and
/// to show the sleep timer; omit it in app Settings.
Future<void> showTtsSheet(
  BuildContext context, {
  required AppSettingsController settings,
  TtsController? controller,
  String? bookLanguage,
  bool supportChapterSleep = false,
}) {
  return showM3Sheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _TtsSheet(
      settings: settings,
      controller: controller,
      bookLanguage: bookLanguage,
      supportChapterSleep: supportChapterSleep,
    ),
  );
}

class _TtsSheet extends StatefulWidget {
  const _TtsSheet({
    required this.settings,
    this.controller,
    this.bookLanguage,
    this.supportChapterSleep = false,
  });

  final AppSettingsController settings;
  final TtsController? controller;
  final String? bookLanguage;
  final bool supportChapterSleep;

  @override
  State<_TtsSheet> createState() => _TtsSheetState();
}

class _TtsSheetState extends State<_TtsSheet> {
  List<SpeechVoice> _voices = const [];
  bool _loadingVoices = true;
  bool _voiceError = false;
  bool _showAllVoices = false;
  String _sleepChoice = 'off';

  TtsSettings get _tts => widget.settings.tts;

  @override
  void initState() {
    super.initState();
    unawaited(_loadVoices());
  }

  Future<void> _loadVoices() async {
    try {
      final voices = await loadSpeechVoices();
      if (!mounted) return;
      setState(() {
        _voices = voices;
        _loadingVoices = false;
      });
    } on SpeechException {
      if (!mounted) return;
      setState(() {
        _loadingVoices = false;
        _voiceError = true;
      });
    }
  }

  void _update(TtsSettings next) {
    widget.settings.setTtsSettings(next);
    final controller = widget.controller;
    if (controller != null) unawaited(controller.applySettings(next));
  }

  SpeechVoice? get _selectedVoice => resolveSpeechVoice(
    _voices,
    id: _tts.voiceId,
    locale: _tts.voiceLocale,
    language: widget.bookLanguage,
  );

  Future<void> _preview() async {
    final controller = widget.controller;
    if (controller != null) {
      await controller.preview(AppStrings.speechPreviewSample);
      return;
    }
    try {
      final engine = sharedSpeechEngine();
      await engine.init();
      await engine.configure(
        rate: _tts.rate,
        pitch: _tts.pitch,
        volume: _tts.volume,
      );
      await engine.setVoice(_selectedVoice, language: widget.bookLanguage);
      await engine.speak(AppStrings.speechPreviewSample);
    } on SpeechException {
      if (!mounted) return;
      _showMessage(AppStrings.speechFailed);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickVoice() async {
    if (_voices.isEmpty) return;
    var showAll = _showAllVoices;
    final key = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final filtered = showAll || (widget.bookLanguage ?? '').isEmpty
              ? _voices
              : [
                  for (final voice in _voices)
                    if (voice.matchesLanguage(widget.bookLanguage)) voice,
                ];
          return AlertDialog(
            title: const Text(AppStrings.speechVoiceLabel),
            contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
            content: SizedBox(
              width: 440,
              height: 420,
              child: Column(
                children: [
                  M3SwitchTile(
                    title: const Text(AppStrings.speechShowAllVoices),
                    value: showAll,
                    onChanged: (value) {
                      setDialogState(() => showAll = value);
                      setState(() => _showAllVoices = value);
                    },
                  ),
                  const Divider(height: 0.6, thickness: 0.6),
                  Expanded(
                    child: ListView(
                      children: [
                        ListTile(
                          title: const Text(AppStrings.speechDeviceDefault),
                          selected: !_tts.hasVoice,
                          trailing: _tts.hasVoice
                              ? null
                              : const Icon(AppIcons.check, size: 18),
                          onTap: () => Navigator.of(dialogContext).pop(''),
                        ),
                        for (final voice in filtered)
                          ListTile(
                            title: Text(voice.displayName),
                            subtitle: Text(
                              voice.quality == null
                                  ? voice.locale
                                  : '${voice.locale} · '
                                        '${AppStrings.speechVoiceQuality} '
                                        '${voice.quality}',
                            ),
                            selected:
                                _tts.voiceId == voice.id &&
                                (_tts.voiceLocale ?? '').toLowerCase() ==
                                    voice.locale.toLowerCase(),
                            trailing:
                                _tts.voiceId == voice.id &&
                                    (_tts.voiceLocale ?? '').toLowerCase() ==
                                        voice.locale.toLowerCase()
                                ? const Icon(AppIcons.check, size: 18)
                                : null,
                            onTap: () =>
                                Navigator.of(dialogContext)
                                    .pop(voice.stableKey),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              M3EButton.text(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text(AppStrings.cancel),
              ),
            ],
          );
        },
      ),
    );
    if (key == null || !mounted) return;
    if (key.isEmpty) {
      _update(_tts.copyWith(voiceId: null, voiceName: null, voiceLocale: null));
      return;
    }
    SpeechVoice? voice;
    for (final candidate in _voices) {
      if (candidate.stableKey == key) {
        voice = candidate;
        break;
      }
    }
    if (voice == null) return;
    _update(
      _tts.copyWith(
        voiceId: voice.id,
        voiceName: voice.name,
        voiceLocale: voice.locale,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final controller = widget.controller;
    final listenable = controller == null
        ? settings
        : Listenable.merge([settings, controller]);
    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final maxHeight = MediaQuery.of(context).size.height * 0.88;
        final voice = _selectedVoice;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          AppStrings.speechTitle,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                      M3EButton.text(
                        onPressed: () {
                          const defaults = TtsSettings();
                          _update(defaults);
                          controller?.setSleepTimer(null);
                          setState(() => _sleepChoice = 'off');
                        },
                        child: const Text(AppStrings.resetDefaults),
                      ),
                      M3EIconButton(
                        tooltip: AppStrings.close,
                        onPressed: () => Navigator.of(context).pop(),
                        variant: M3EIconButtonVariant.standard,
                        size: M3EIconButtonSize.sm,
                        icon: const Icon(AppIcons.close, size: 20),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (controller != null && controller.isActive)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              controller.isPlaying
                                  ? AppStrings.speechPlaying
                                  : AppStrings.speechPaused,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        _SettingLabel(AppStrings.speechVoiceLabel),
                        _Panel(
                          children: [
                            ListTile(
                              leading: const Icon(AppIcons.voice, size: 20),
                              title: Text(
                                voice?.displayName ??
                                    _tts.voiceName ??
                                    AppStrings.speechDeviceDefault,
                              ),
                              subtitle: voice == null
                                  ? null
                                  : Text(voice.locale),
                              trailing: const Icon(
                                AppIcons.chevronRight,
                                size: 18,
                              ),
                              onTap: _loadingVoices || _voices.isEmpty
                                  ? null
                                  : _pickVoice,
                            ),
                            Divider(
                              height: 0.6,
                              thickness: 0.6,
                              color: scheme.outlineVariant,
                            ),
                            ListTile(
                              leading: const Icon(AppIcons.play, size: 20),
                              title: const Text(AppStrings.speechPreview),
                              trailing: const Icon(
                                AppIcons.chevronRight,
                                size: 18,
                              ),
                              onTap: _preview,
                            ),
                          ],
                        ),
                        if (_loadingVoices)
                          Padding(
                            padding: const EdgeInsets.only(top: 8, left: 4),
                            child: Text(
                              AppStrings.speechTitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        else if (_voiceError || _voices.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8, left: 4),
                            child: Text(
                              _voiceError
                                  ? AppStrings.speechVoiceLoadFailed
                                  : AppStrings.speechNoVoices,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.error,
                              ),
                            ),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.only(top: 8, left: 4),
                            child: Text(
                              AppStrings.speechVoicesNote,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        const SizedBox(height: 16),
                        _SettingLabel(AppStrings.speechSpeedLabel),
                        _Panel(
                          padded: true,
                          children: [
                            _SliderRow(
                              icon: AppIcons.speech,
                              value: _tts.rate,
                              min: 0.5,
                              max: 2.5,
                              divisions: 40,
                              label: AppStrings.speechSpeed(_tts.rate),
                              onChanged: (value) =>
                                  _update(_tts.copyWith(rate: value)),
                            ),
                          ],
                        ),
                        _SettingLabel(AppStrings.speechPitchLabel),
                        _Panel(
                          padded: true,
                          children: [
                            _SliderRow(
                              icon: AppIcons.voice,
                              value: _tts.pitch,
                              min: 0.5,
                              max: 2,
                              divisions: 30,
                              label: _tts.pitch.toStringAsFixed(2),
                              onChanged: (value) =>
                                  _update(_tts.copyWith(pitch: value)),
                            ),
                          ],
                        ),
                        _SettingLabel(AppStrings.speechVolumeLabel),
                        _Panel(
                          padded: true,
                          children: [
                            _SliderRow(
                              icon: AppIcons.volume,
                              value: _tts.volume,
                              min: 0,
                              max: 1,
                              divisions: 20,
                              label: '${(_tts.volume * 100).round()}%',
                              onChanged: (value) =>
                                  _update(_tts.copyWith(volume: value)),
                            ),
                          ],
                        ),
                        _SettingLabel(AppStrings.speechContentLabel),
                        M3SwitchTile(
                          title: const Text(AppStrings.speechSkipNotesLabel),
                          value: _tts.skipNotes,
                          onChanged: (value) =>
                              _update(_tts.copyWith(skipNotes: value)),
                        ),
                        const SizedBox(height: 8),
                        M3SwitchTile(
                          title: const Text(AppStrings.speechSkipRubyLabel),
                          value: _tts.skipRuby,
                          onChanged: (value) =>
                              _update(_tts.copyWith(skipRuby: value)),
                        ),
                        const SizedBox(height: 8),
                        M3SwitchTile(
                          title: const Text(AppStrings.speechReadImageAltLabel),
                          value: _tts.readImageAlt,
                          onChanged: (value) =>
                              _update(_tts.copyWith(readImageAlt: value)),
                        ),
                        _SettingLabel(AppStrings.speechHighlightLabel),
                        M3SwitchTile(
                          title: const Text(AppStrings.speechHighlightLabel),
                          value: _tts.highlightSentence,
                          onChanged: (value) =>
                              _update(_tts.copyWith(highlightSentence: value)),
                        ),
                        const SizedBox(height: 8),
                        M3SwitchTile(
                          title: const Text(AppStrings.speechFollowLabel),
                          value: _tts.followSpeech,
                          onChanged: (value) =>
                              _update(_tts.copyWith(followSpeech: value)),
                        ),
                        if (controller != null) ...[
                          _SettingLabel(AppStrings.speechSleepTimerLabel),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final option in <(String, String)>[
                                ('off', AppStrings.speechSleepOff),
                                ('5', '5 min'),
                                ('15', '15 min'),
                                ('30', '30 min'),
                                ('45', '45 min'),
                                ('60', '60 min'),
                                if (widget.supportChapterSleep)
                                  ('chapter', AppStrings.speechSleepChapterEnd),
                              ])
                                M3EChip(
                                  label: option.$2,
                                  type: M3EChipType.filter,
                                  selected: _sleepChoice == option.$1,
                                  onPressed: () {
                                    setState(() => _sleepChoice = option.$1);
                                    if (option.$1 == 'chapter') {
                                      controller.setSleepTimer(
                                        null,
                                        endOfChapter: true,
                                      );
                                    } else if (option.$1 == 'off') {
                                      controller.setSleepTimer(null);
                                    } else {
                                      controller.setSleepTimer(
                                        Duration(
                                          minutes: int.tryParse(option.$1) ?? 0,
                                        ),
                                      );
                                    }
                                  },
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.icon,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.label,
    required this.onChanged,
  });

  final IconData icon;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String label;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            value: label,
            child: M3ESlider(
              value: value.clamp(min, max).toDouble(),
              min: min,
              max: max,
              divisions: divisions,
              label: label,
              size: M3ESliderSize.s,
              onChanged: onChanged,
            ),
          ),
        ),
        SizedBox(
          width: 48,
          child: Text(
            label,
            textAlign: TextAlign.end,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingLabel extends StatelessWidget {
  const _SettingLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
      child: Text(
        text,
        style: theme.textTheme.titleMedium?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Grouped panel: filled card, 16px radius, no shadow.
class _Panel extends StatelessWidget {
  const _Panel({required this.children, this.padded = false});

  final List<Widget> children;
  final bool padded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return M3ECard(
      variant: M3ECardVariant.filled,
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      padding: padded
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 4)
          : EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}
