import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_back_button.dart';
import '../../core/app_icon_button.dart';
import '../../core/app_icons.dart';
import '../../core/app_switch_tile.dart';
import '../../l10n/strings.dart';
import '../settings/app_settings.dart';
import '../settings/settings_widgets.dart';
import 'soundtrack_audio.dart';
import 'soundtrack_library.dart';
import 'soundtrack_library_screen.dart';
import 'soundtrack_models.dart';
import 'soundtrack_preview.dart';

/// Settings for the optional AI-cued reading soundtrack.
class SoundtrackSettingsScreen extends StatefulWidget {
  const SoundtrackSettingsScreen({
    super.key,
    required this.settings,
    this.rootDirectory,
    this.trackStore,
    this.library,
    this.previewAudioFactory,
  });

  final AppSettingsController settings;

  /// Library root for downloads and custom audio. When omitted, the screen
  /// falls back to an in-memory library with no downloadable catalog loaded.
  final Directory? rootDirectory;

  /// Registry store for downloads/custom tracks; usually [LibraryRepository].
  final SoundtrackTrackStore? trackStore;

  /// Preloaded unified library, shared with the reader when opened there.
  final SoundtrackLibrary? library;

  /// Test seam for track previews. Defaults to `audioplayers`.
  final SoundtrackAudio Function()? previewAudioFactory;

  @override
  State<SoundtrackSettingsScreen> createState() =>
      _SoundtrackSettingsScreenState();
}

class _SoundtrackSettingsScreenState extends State<SoundtrackSettingsScreen> {
  late final TextEditingController _endpoint;
  late final TextEditingController _model;
  late final TextEditingController _apiKey;
  late final SoundtrackPreviewController _preview;
  SoundtrackLibrary? _library;
  bool _ownsLibrary = false;
  bool _obscureKey = true;

  AppSettingsController get _settings => widget.settings;

  @override
  void initState() {
    super.initState();
    final soundtrack = _settings.soundtrack;
    _endpoint = TextEditingController(text: soundtrack.endpoint);
    _model = TextEditingController(text: soundtrack.model);
    _apiKey = TextEditingController(text: soundtrack.apiKey);
    _preview = SoundtrackPreviewController(
      widget.previewAudioFactory ?? AudioPlayersSoundtrackAudio.new,
      onError: _onPreviewError,
    );
    final provided = widget.library;
    if (provided != null) {
      _library = provided;
    } else if (widget.rootDirectory != null && widget.trackStore != null) {
      final library = SoundtrackLibrary(
        store: widget.trackStore!,
        rootDirectory: widget.rootDirectory!,
      );
      _library = library;
      _ownsLibrary = true;
      unawaited(library.loadCatalog());
    } else {
      _library = SoundtrackLibrary.bundledOnly();
      _ownsLibrary = true;
    }
  }

  @override
  void dispose() {
    if (_ownsLibrary) _library?.dispose();
    _preview.dispose();
    _endpoint.dispose();
    _model.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  void _onPreviewError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text(AppStrings.soundtrackPreviewFailed)),
    );
  }

  void _selectProvider(SoundtrackDecisionProvider provider) {
    _settings.setSoundtrackProvider(provider);
    _endpoint.text = _settings.soundtrack.endpoint;
    _model.text = _settings.soundtrack.model;
  }

  Future<void> _openSource(SoundtrackTrack track) async {
    var opened = false;
    try {
      await launchUrl(
        Uri.parse(track.sourceUrl),
        mode: LaunchMode.externalApplication,
      );
      opened = true;
    } on Object {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.soundtrackSourceOpenFailed)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_settings, _preview]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final soundtrack = _settings.soundtrack;
        final bundledTracks = _library?.bundledTracks ?? soundtrackTracks;
        final isJev = soundtrack.provider == SoundtrackDecisionProvider.jev;
        final blockedReason = !soundtrack.enabled
            ? null
            : !soundtrack.hasConnection
            ? AppStrings.soundtrackNeedsConnection
            : null;
        return Scaffold(
          appBar: AppBar(
            leading: const AppBackButton(),
            title: const Text(AppStrings.soundtrackSection),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  const SettingsSectionHeader(
                    title: AppStrings.soundtrackSection,
                    description: AppStrings.soundtrackSettingsDescription,
                  ),
                  SettingsPanel(
                    children: [
                      AppSwitchTile(
                        key: const ValueKey('soundtrack-enable'),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        controlAffinity: ListTileControlAffinity.trailing,
                        secondary: const AppIcon(AppIcons.music, size: 20),
                        title: const Text(AppStrings.soundtrackEnableLabel),
                        subtitle: const Text(
                          AppStrings.soundtrackEnableDescription,
                        ),
                        value: soundtrack.enabled,
                        onChanged: _settings.setSoundtrackEnabled,
                      ),
                      Divider(
                        height: 0.6,
                        thickness: 0.6,
                        indent: 16,
                        endIndent: 16,
                        color: scheme.outlineVariant,
                      ),
                      AppSwitchTile(
                        key: const ValueKey('soundtrack-background'),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        controlAffinity: ListTileControlAffinity.trailing,
                        secondary: const AppIcon(AppIcons.play, size: 20),
                        title: const Text(AppStrings.soundtrackBackgroundLabel),
                        subtitle: const Text(
                          AppStrings.soundtrackBackgroundDescription,
                        ),
                        value: soundtrack.backgroundMusic,
                        onChanged: _settings.setSoundtrackBackgroundMusic,
                      ),
                      if (blockedReason != null) ...[
                        Divider(
                          height: 0.6,
                          thickness: 0.6,
                          indent: 16,
                          endIndent: 16,
                          color: scheme.outlineVariant,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppIcon(
                                AppIcons.warning,
                                size: 18,
                                color: scheme.error,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  blockedReason,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.error,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 24),
                  const SettingsSectionHeader(
                    title: AppStrings.soundtrackProviderSection,
                    description: AppStrings.soundtrackProviderDescription,
                  ),
                  SettingsPanel(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: SegmentedButton<SoundtrackDecisionProvider>(
                          key: const ValueKey('soundtrack-provider'),
                          segments: const [
                            ButtonSegment(
                              value: SoundtrackDecisionProvider.jev,
                              label: Text(AppStrings.soundtrackProviderJev),
                            ),
                            ButtonSegment(
                              value:
                                  SoundtrackDecisionProvider.openAiCompatible,
                              label: Text(AppStrings.soundtrackProviderOpenAi),
                            ),
                          ],
                          selected: {soundtrack.provider},
                          showSelectedIcon: false,
                          style: const ButtonStyle(
                            padding: WidgetStatePropertyAll(
                              EdgeInsets.symmetric(horizontal: 12),
                            ),
                          ),
                          onSelectionChanged: (selection) =>
                              _selectProvider(selection.first),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  SettingsSectionHeader(
                    title: AppStrings.soundtrackConnectionSection,
                    description: isJev
                        ? AppStrings.soundtrackJevConnectionDescription
                        : AppStrings.soundtrackOpenAiConnectionDescription,
                  ),
                  SettingsPanel(
                    children: [
                      _SettingsField(
                        child: TextField(
                          key: const ValueKey('soundtrack-endpoint'),
                          controller: _endpoint,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.next,
                          onChanged: _settings.setSoundtrackEndpoint,
                          onTapOutside: (_) => FocusScope.of(context).unfocus(),
                          decoration: InputDecoration(
                            labelText: AppStrings.soundtrackEndpointLabel,
                            hintText: isJev
                                ? AppStrings.soundtrackJevEndpointHint
                                : AppStrings.soundtrackOpenAiEndpointHint,
                            prefixIcon: const Padding(
                              padding: EdgeInsets.only(left: 12, right: 8),
                              child: AppIcon(AppIcons.sparkles, size: 20),
                            ),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 0,
                              minHeight: 0,
                            ),
                            errorText: soundtrack.hasEndpoint
                                ? null
                                : AppStrings.soundtrackEndpointInvalid,
                          ),
                        ),
                      ),
                      _SettingsField(
                        child: TextField(
                          key: const ValueKey('soundtrack-model'),
                          controller: _model,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.next,
                          onChanged: _settings.setSoundtrackModel,
                          onTapOutside: (_) => FocusScope.of(context).unfocus(),
                          decoration: InputDecoration(
                            labelText: AppStrings.soundtrackModelLabel,
                            hintText: isJev
                                ? AppStrings.soundtrackJevModelHint
                                : AppStrings.soundtrackOpenAiModelHint,
                            prefixIcon: const Padding(
                              padding: EdgeInsets.only(left: 12, right: 8),
                              child: AppIcon(AppIcons.sparkles, size: 20),
                            ),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 0,
                              minHeight: 0,
                            ),
                            errorText: soundtrack.model.trim().isEmpty
                                ? AppStrings.soundtrackModelRequired
                                : null,
                          ),
                        ),
                      ),
                      _SettingsField(
                        child: TextField(
                          key: const ValueKey('soundtrack-api-key'),
                          controller: _apiKey,
                          obscureText: _obscureKey,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.done,
                          onChanged: _settings.setSoundtrackApiKey,
                          onTapOutside: (_) => FocusScope.of(context).unfocus(),
                          onSubmitted: (_) => FocusScope.of(context).unfocus(),
                          decoration: InputDecoration(
                            labelText: isJev
                                ? AppStrings.soundtrackApiKeyOptionalLabel
                                : AppStrings.soundtrackApiKeyLabel,
                            prefixIcon: const Padding(
                              padding: EdgeInsets.only(left: 12, right: 8),
                              child: AppIcon(AppIcons.key, size: 20),
                            ),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 0,
                              minHeight: 0,
                            ),
                            suffixIcon: AppIconButton(
                              key: const ValueKey('soundtrack-reveal-key'),
                              tooltip: _obscureKey
                                  ? AppStrings.soundtrackShowApiKey
                                  : AppStrings.soundtrackHideApiKey,
                              onPressed: () =>
                                  setState(() => _obscureKey = !_obscureKey),
                              variant: AppIconButtonVariant.standard,
                              size: AppIconButtonSize.xs,
                              inflateHitTarget: false,
                              icon: AppIcon(AppIcons.preview, size: 18),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child: Text(
                          isJev
                              ? AppStrings.soundtrackJevApiKeyNote
                              : AppStrings.soundtrackApiKeyNote,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const SettingsSectionHeader(
                    title: AppStrings.soundtrackVolumeSection,
                    description: AppStrings.soundtrackVolumeDescription,
                  ),
                  SettingsPanel(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
                        child: Row(
                          children: [
                            const AppIcon(AppIcons.volume, size: 20),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                AppStrings.soundtrackVolumeSection,
                                style: theme.textTheme.bodyLargeEmphasized,
                              ),
                            ),
                            Text(
                              AppStrings.readingDimPercent(
                                (soundtrack.volume * 100).round(),
                              ),
                              style: theme.textTheme.labelLargeEmphasized
                                  ?.copyWith(
                                    color: scheme.primary,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                        child: Slider(
                          key: const ValueKey('soundtrack-volume'),
                          value: soundtrack.volume,
                          min: 0.1,
                          max: 1.0,
                          divisions: 18,
                          label: AppStrings.readingDimPercent(
                            (soundtrack.volume * 100).round(),
                          ),
                          onChanged: _settings.setSoundtrackVolume,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const SettingsSectionHeader(
                    title: AppStrings.soundtrackLibrarySection,
                    description: AppStrings.soundtrackLibraryDescription,
                  ),
                  SettingsPanel(
                    padding: EdgeInsets.zero,
                    children: [
                      ListTile(
                        key: const ValueKey('soundtrack-open-library'),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        leading: const AppIcon(AppIcons.library, size: 22),
                        title: const Text(AppStrings.soundtrackLibraryTitle),
                        subtitle: const Text(
                          AppStrings.soundtrackLibrarySubtitle,
                        ),
                        trailing: const AppIcon(
                          AppIcons.chevronRight,
                          size: 20,
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => SoundtrackLibraryScreen(
                              library: _library!,
                              settings: _settings,
                              previewAudioFactory: widget.previewAudioFactory,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (bundledTracks.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const SettingsSectionHeader(
                      title: AppStrings.soundtrackBundledSection,
                      description: AppStrings.soundtrackBundledDescription,
                    ),
                    SettingsPanel(
                      padding: EdgeInsets.zero,
                      children: [
                        for (var i = 0; i < bundledTracks.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 0.6,
                              thickness: 0.6,
                              indent: 16,
                              endIndent: 16,
                              color: scheme.outlineVariant,
                            ),
                          _TrackRow(
                            track: bundledTracks[i],
                            playing: _preview.playingId == bundledTracks[i].id,
                            onToggle: () => unawaited(
                              _preview.toggle(
                                bundledTracks[i],
                                soundtrack.volume,
                              ),
                            ),
                            onOpenSource: () =>
                                unawaited(_openSource(bundledTracks[i])),
                          ),
                        ],
                      ],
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

class _SettingsField extends StatelessWidget {
  const _SettingsField({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: child,
    );
  }
}

class _TrackRow extends StatelessWidget {
  const _TrackRow({
    required this.track,
    required this.playing,
    required this.onToggle,
    required this.onOpenSource,
  });

  final SoundtrackTrack track;
  final bool playing;
  final VoidCallback onToggle;
  final VoidCallback onOpenSource;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIconButton(
            key: ValueKey('soundtrack-preview-${track.id}'),
            tooltip: playing
                ? AppStrings.soundtrackStopPreview
                : AppStrings.soundtrackPreviewTrack,
            onPressed: onToggle,
            variant: AppIconButtonVariant.tonal,
            size: AppIconButtonSize.sm,
            icon: AppIcon(playing ? AppIcons.stop : AppIcons.play, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(track.title, style: theme.textTheme.titleMediumEmphasized),
                const SizedBox(height: 2),
                Text(
                  '${track.composer} · ${track.year}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${track.mood} · energy ${track.energy}/5 · warmth ${track.warmth}/5',
                  style: theme.textTheme.labelMediumEmphasized?.copyWith(
                    color: playing ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(track.description, style: muted),
                const SizedBox(height: 4),
                Text(
                  track.traits.join(' · '),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${track.performer} · ${track.license}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                TextButton.icon(
                  onPressed: onOpenSource,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const AppIcon(AppIcons.externalLink, size: 16),
                  label: const Text(AppStrings.soundtrackSourceLabel),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
