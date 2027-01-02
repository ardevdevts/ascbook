import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_back_button.dart';
import '../../core/app_icon_button.dart';
import '../../core/app_icons.dart';
import '../../core/app_switch_tile.dart';
import '../../core/m3_surface.dart';
import '../../l10n/strings.dart';
import '../settings/app_settings.dart';
import 'soundtrack_audio.dart';
import 'soundtrack_download.dart';
import 'soundtrack_library.dart';
import 'soundtrack_models.dart';
import 'soundtrack_preview.dart';

/// Optional test seam for choosing files to import into My music.
typedef SoundtrackImportPicker = Future<List<String>> Function();

/// Optional test seam for opening source/license links.
typedef SoundtrackLinkOpener = Future<bool> Function(Uri uri);

/// Unified Music library: downloadable catalog and My music, plus bundled
/// tracks when a build or test supplies them.
class SoundtrackLibraryScreen extends StatefulWidget {
  const SoundtrackLibraryScreen({
    super.key,
    required this.library,
    required this.settings,
    this.previewAudioFactory,
    this.pickImportFiles,
    this.openLink,
  });

  final SoundtrackLibrary library;
  final AppSettingsController settings;
  final SoundtrackAudio Function()? previewAudioFactory;
  final SoundtrackImportPicker? pickImportFiles;
  final SoundtrackLinkOpener? openLink;

  @override
  State<SoundtrackLibraryScreen> createState() =>
      _SoundtrackLibraryScreenState();
}

class _SoundtrackLibraryScreenState extends State<SoundtrackLibraryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late final SoundtrackPreviewController _preview;
  bool _importing = false;
  int _importCurrent = 0;
  int _importTotal = 0;
  bool _batchRunning = false;
  int _batchDone = 0;
  int _batchTotal = 0;
  String? _batchMood;

  SoundtrackLibrary get _library => widget.library;
  AppSettingsController get _settings => widget.settings;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: _library.bundledTracks.isEmpty ? 2 : 3,
      vsync: this,
    );
    _preview = SoundtrackPreviewController(
      widget.previewAudioFactory ?? AudioPlayersSoundtrackAudio.new,
      onError: _onPreviewError,
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    _preview.dispose();
    super.dispose();
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _onPreviewError() {
    _showSnack(AppStrings.soundtrackPreviewFailed);
  }

  Future<void> _openLink(String url) async {
    if (url.trim().isEmpty) return;
    var opened = false;
    try {
      final uri = Uri.parse(url);
      final custom = widget.openLink;
      opened = custom != null
          ? await custom(uri)
          : await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object {
      opened = false;
    }
    if (!opened) _showSnack(AppStrings.soundtrackLinkOpenFailed);
  }

  Future<void> _togglePreview(SoundtrackTrack track) async {
    await _preview.toggle(track, _settings.soundtrack.volume);
  }

  Future<void> _downloadTrack(SoundtrackTrack track) async {
    try {
      await _library.downloadCatalogTrack(track.id);
      if (mounted) _showSnack(AppStrings.soundtrackDownloadDone(track.title));
    } on Object catch (error) {
      if (!mounted) return;
      final message = error is SoundtrackDownloadException
          ? error.message
          : AppStrings.soundtrackDownloadFailed;
      _showSnack(message);
    }
  }

  Future<void> _downloadBatch(List<String> ids, {String? moodGroup}) async {
    if (_batchRunning) return;
    final pending = ids.where((id) => !_library.isCatalogInstalled(id)).length;
    if (pending == 0) {
      _showSnack(
        moodGroup != null
            ? AppStrings.soundtrackMoodPackAllInstalled
            : AppStrings.soundtrackDownloadAllDone(0),
      );
      return;
    }
    setState(() {
      _batchRunning = true;
      _batchDone = 0;
      _batchTotal = pending;
      _batchMood = moodGroup;
    });
    final failures = await _library.downloadCatalogTracks(
      ids,
      onBatchProgress: (done, total) {
        if (!mounted) return;
        setState(() {
          _batchDone = done;
          _batchTotal = total;
        });
      },
    );
    if (!mounted) return;
    final downloaded = pending - failures.length;
    setState(() {
      _batchRunning = false;
      _batchMood = null;
    });
    if (failures.isEmpty) {
      _showSnack(
        moodGroup != null
            ? AppStrings.soundtrackPackDone(downloaded)
            : AppStrings.soundtrackDownloadAllDone(downloaded),
      );
    } else {
      _showSnack(AppStrings.soundtrackDownloadAllFailed(failures.length));
    }
  }

  Future<void> _confirmDeleteCatalog(SoundtrackTrack track) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.soundtrackDeleteDownloadedTitle),
        content: Text(AppStrings.soundtrackDeleteDownloadedBody(track.title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            key: const ValueKey('soundtrack-delete-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(AppStrings.delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (_preview.playingId == track.id) await _preview.stop();
    try {
      await _library.removeCatalogTrack(track.id);
    } on Object {
      _showSnack(AppStrings.soundtrackDeleteFailed);
    }
  }

  Future<void> _confirmRemoveCustom(SoundtrackTrack track) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.soundtrackDeleteCustomTitle),
        content: Text(AppStrings.soundtrackDeleteCustomBody(track.title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            key: const ValueKey('soundtrack-remove-custom-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(AppStrings.remove),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (_preview.playingId == track.id) await _preview.stop();
    try {
      await _library.removeCustomTrack(track.id);
    } on Object {
      _showSnack(AppStrings.soundtrackDeleteFailed);
    }
  }

  Future<List<String>> _pickFiles() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'mp3',
        'm4a',
        'aac',
        'wav',
        'ogg',
        'opus',
        'flac',
      ],
    );
    return [
      for (final file in files)
        if (file.path != null) file.path!,
    ];
  }

  Future<void> _importFiles() async {
    if (_importing) return;
    List<String> paths;
    try {
      final picker = widget.pickImportFiles;
      paths = picker != null ? await picker() : await _pickFiles();
    } on Object {
      paths = const [];
    }
    if (paths.isEmpty || !mounted) return;
    setState(() {
      _importing = true;
      _importCurrent = 0;
      _importTotal = paths.length;
    });
    try {
      final result = await _library.importCustomFiles(
        paths,
        onProgress: (current, total) {
          if (!mounted) return;
          setState(() {
            _importCurrent = current;
            _importTotal = total;
          });
        },
      );
      if (!mounted) return;
      _showSnack(
        AppStrings.soundtrackImportDone(
          result.imported.length,
          result.duplicates.length,
          result.failed.length,
        ),
      );
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _setCustomIncluded(SoundtrackTrack track, bool value) async {
    await _library.updateCustomTrack(id: track.id, includeInPlans: value);
  }

  Future<void> _editCustomTrack(SoundtrackTrack track) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _CustomTrackEditorDialog(track: track, library: _library),
    );
    if (saved == true) _showSnack(AppStrings.soundtrackMetadataSaved);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_library, _settings, _preview]),
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            leading: const AppBackButton(),
            title: const Text(AppStrings.soundtrackLibrarySection),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                children: [
                  TabBar(
                    controller: _tabs,
                    tabs: [
                      if (_library.bundledTracks.isNotEmpty)
                        const Tab(text: AppStrings.soundtrackTabBundled),
                      const Tab(text: AppStrings.soundtrackTabDownloads),
                      const Tab(text: AppStrings.soundtrackTabMyMusic),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      controller: _tabs,
                      children: [
                        if (_library.bundledTracks.isNotEmpty)
                          _buildBundledTab(context),
                        _buildDownloadsTab(context),
                        _buildMyMusicTab(context),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBundledTab(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Text(
          AppStrings.soundtrackBundledDescription,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        for (final track in _library.bundledTracks) ...[
          _TrackInfoCard(
            track: track,
            playing: _preview.playingId == track.id,
            onPreview: () => unawaited(_togglePreview(track)),
            onOpenLink: _openLink,
            footer: Text(
              AppStrings.soundtrackTrackSize(
                _formatBytes(_bundledTrackBytes(track)),
                track.loopSeconds,
              ),
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  int _bundledTrackBytes(SoundtrackTrack track) {
    try {
      final data = File('assets/${track.assetPath}');
      if (data.existsSync()) return data.lengthSync();
    } on Object {
      // Fall back to a neutral size label when assets are unavailable.
    }
    return 0;
  }

  Widget _buildDownloadsTab(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final catalogTracks = _library.catalogTracks;
    final allIds = [for (final track in catalogTracks) track.id];
    final allInstalled =
        catalogTracks.isNotEmpty &&
        catalogTracks.every((track) => _library.isCatalogInstalled(track.id));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        AppCard(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AppIcon(AppIcons.storage, size: 20, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.soundtrackStorageUsage(
                            _formatBytes(_library.storedBytes),
                          ),
                          style: theme.textTheme.titleMediumEmphasized,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_library.installedCatalogCount} of '
                          '${catalogTracks.length} tracks installed',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const ValueKey('soundtrack-download-all'),
                onPressed:
                    _batchRunning || catalogTracks.isEmpty || allInstalled
                    ? null
                    : () => unawaited(_downloadBatch(allIds)),
                icon: const AppIcon(AppIcons.download, size: 18),
                label: Text(
                  AppStrings.soundtrackDownloadAllCount(
                    catalogTracks
                        .where(
                          (track) => !_library.isCatalogInstalled(track.id),
                        )
                        .length,
                  ),
                ),
              ),
              if (_batchRunning && _batchMood == null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: _batchTotal <= 0
                        ? null
                        : (_batchDone / _batchTotal).clamp(0.0, 1.0),
                    minHeight: 6,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  AppStrings.soundtrackPackProgress(_batchDone, _batchTotal),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (!_library.catalogLoaded)
          AppCard(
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
                    AppStrings.soundtrackCatalogLoading,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          )
        else if (catalogTracks.isEmpty)
          AppCard(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(16),
            padding: const EdgeInsets.all(16),
            child: Text(
              AppStrings.soundtrackCatalogEmpty,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          )
        else
          for (final mood in soundtrackMoodGroups) ...[
            Builder(
              builder: (context) {
                final tracks = [
                  for (final track in catalogTracks)
                    if (track.moodGroup == mood.id) track,
                ];
                if (tracks.isEmpty) return const SizedBox.shrink();
                final ids = [for (final track in tracks) track.id];
                final packInstalled = tracks.every(
                  (track) => _library.isCatalogInstalled(track.id),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                mood.label,
                                style: theme.textTheme.titleMediumEmphasized,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${tracks.length} ${AppStrings.soundtrackCatalogTrackCount}',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          key: ValueKey(
                            'soundtrack-download-pack-${mood.id}',
                          ),
                          onPressed: _batchRunning || packInstalled
                              ? null
                              : () => unawaited(
                                  _downloadBatch(ids, moodGroup: mood.id),
                                ),
                          icon: const AppIcon(AppIcons.download, size: 16),
                          label: const Text(AppStrings.soundtrackDownloadPack),
                        ),
                      ],
                    ),
                    if (_batchRunning && _batchMood == mood.id) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: _batchTotal <= 0
                              ? null
                              : (_batchDone / _batchTotal).clamp(0.0, 1.0),
                          minHeight: 6,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        AppStrings.soundtrackPackProgress(
                          _batchDone,
                          _batchTotal,
                        ),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    for (final track in tracks) ...[
                      _buildCatalogCard(context, track),
                      const SizedBox(height: 12),
                    ],
                    const SizedBox(height: 12),
                  ],
                );
              },
            ),
          ],
      ],
    );
  }

  Widget _buildCatalogCard(BuildContext context, SoundtrackTrack catalogTrack) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final installed = _library.isCatalogInstalled(catalogTrack.id);
    final installedTrack = _library.trackById(catalogTrack.id);
    final displayTrack = installedTrack ?? catalogTrack;
    final downloading = _library.isDownloading(catalogTrack.id);
    final progress = _library.downloadProgressFor(catalogTrack.id) ?? 0;
    final error = _library.downloadErrorFor(catalogTrack.id);
    final playing = _preview.playingId == catalogTrack.id;
    return _TrackInfoCard(
      track: displayTrack,
      playing: playing,
      onPreview: installed && installedTrack != null
          ? () => unawaited(_togglePreview(installedTrack))
          : null,
      badge: installed ? AppStrings.soundtrackInstalled : null,
      onOpenLink: _openLink,
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            AppStrings.soundtrackTrackSize(
              _formatBytes(catalogTrack.sizeBytes),
              catalogTrack.loopSeconds,
            ),
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (downloading) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress <= 0 ? null : progress.clamp(0.0, 1.0),
                minHeight: 6,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              AppStrings.soundtrackDownloadingTrack(catalogTrack.title),
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (error != null && !downloading) ...[
            const SizedBox(height: 8),
            Text(
              error,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ],
          if (installed && installedTrack != null) ...[
            const SizedBox(height: 6),
            AppSwitchTile(
              key: ValueKey('soundtrack-download-include-${catalogTrack.id}'),
              contentPadding: EdgeInsets.zero,
              title: const Text(AppStrings.soundtrackIncludeInPlans),
              subtitle: const Text(
                AppStrings.soundtrackIncludeInPlansDescription,
              ),
              value: installedTrack.includeInPlans,
              onChanged: (value) =>
                  _library.setCatalogTrackEnabled(catalogTrack.id, value),
            ),
          ],
        ],
      ),
      actions: [
        if (installed)
          TextButton.icon(
            key: ValueKey('soundtrack-delete-${catalogTrack.id}'),
            onPressed: () => unawaited(_confirmDeleteCatalog(displayTrack)),
            icon: const AppIcon(AppIcons.delete, size: 18),
            label: const Text(AppStrings.delete),
          )
        else
          FilledButton.icon(
            key: ValueKey('soundtrack-download-${catalogTrack.id}'),
            onPressed: downloading
                ? null
                : () => unawaited(_downloadTrack(catalogTrack)),
            icon: AppIcon(
              error != null ? AppIcons.rotate : AppIcons.download,
              size: 18,
            ),
            label: Text(
              downloading
                  ? AppStrings.soundtrackDownloading
                  : error != null
                  ? AppStrings.soundtrackDownloadRetry
                  : AppStrings.soundtrackDownload,
            ),
          ),
      ],
    );
  }

  Widget _buildMyMusicTab(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final customTracks = _library.customTracks;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        AppCard(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppIcon(AppIcons.lock, size: 20, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  AppStrings.soundtrackMyMusicNote,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            FilledButton.icon(
              key: const ValueKey('soundtrack-import-files'),
              onPressed: _importing ? null : () => unawaited(_importFiles()),
              icon: const AppIcon(AppIcons.upload, size: 18),
              label: Text(
                _importing
                    ? AppStrings.soundtrackImporting
                    : AppStrings.soundtrackImportFiles,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                AppStrings.soundtrackImportHint,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        if (_importing) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: _importTotal <= 0
                  ? null
                  : (_importCurrent / _importTotal).clamp(0.0, 1.0),
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            AppStrings.soundtrackPackProgress(_importCurrent, _importTotal),
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (customTracks.isEmpty)
          AppCard(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(16),
            padding: const EdgeInsets.all(16),
            child: Text(
              AppStrings.soundtrackNoCustomTracks,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          )
        else
          for (final track in customTracks) ...[
            _buildCustomCard(context, track),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  Widget _buildCustomCard(BuildContext context, SoundtrackTrack track) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final available = _library.isTrackFileAvailable(track);
    final issues = _library.metadataIssuesFor(track);
    final canInclude = track.hasUsefulMetadata && available;
    final playing = _preview.playingId == track.id;
    return _TrackInfoCard(
      track: track,
      playing: playing,
      onPreview: available
          ? () => unawaited(_togglePreview(track))
          : null,
      badge: track.includeInPlans && track.hasUsefulMetadata
          ? AppStrings.soundtrackIncludedInPlans
          : AppStrings.soundtrackExcludedFromPlans,
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${_formatBytes(track.sizeBytes)} · ${AppStrings.soundtrackLicenseLabel}: ${track.license}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (!available) ...[
            const SizedBox(height: 6),
            Text(
              AppStrings.soundtrackCustomMissingFile,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ],
          if (issues.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              AppStrings.soundtrackMetadataIncomplete,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
            const SizedBox(height: 2),
            Text(
              issues.join(' '),
              style: theme.textTheme.labelSmall?.copyWith(color: scheme.error),
            ),
          ] else ...[
            const SizedBox(height: 6),
            AppSwitchTile(
              key: ValueKey('soundtrack-custom-include-${track.id}'),
              contentPadding: EdgeInsets.zero,
              title: const Text(AppStrings.soundtrackIncludeInPlans),
              subtitle: const Text(
                AppStrings.soundtrackIncludeInPlansDescription,
              ),
              value: track.includeInPlans && canInclude,
              onChanged: canInclude
                  ? (value) => unawaited(_setCustomIncluded(track, value))
                  : null,
            ),
          ],
        ],
      ),
      actions: [
        TextButton.icon(
          key: ValueKey('soundtrack-edit-${track.id}'),
          onPressed: () => unawaited(_editCustomTrack(track)),
          icon: const AppIcon(AppIcons.edit, size: 18),
          label: const Text(AppStrings.soundtrackEditMetadata),
        ),
        TextButton.icon(
          key: ValueKey('soundtrack-remove-${track.id}'),
          onPressed: () => unawaited(_confirmRemoveCustom(track)),
          icon: const AppIcon(AppIcons.delete, size: 18),
          label: const Text(AppStrings.remove),
        ),
      ],
    );
  }
}

class _TrackInfoCard extends StatelessWidget {
  const _TrackInfoCard({
    required this.track,
    required this.playing,
    required this.onPreview,
    this.badge,
    this.footer,
    this.actions = const [],
    this.onOpenLink,
  });

  final SoundtrackTrack track;
  final bool playing;
  final VoidCallback? onPreview;
  final String? badge;
  final Widget? footer;
  final List<Widget> actions;
  final Future<void> Function(String url)? onOpenLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final label = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final composerLine = [
      if (track.composer.trim().isNotEmpty) track.composer.trim(),
      if (track.year.trim().isNotEmpty) track.year.trim(),
    ].join(' · ');
    final metaLine = [
      if (track.mood.trim().isNotEmpty) track.mood.trim(),
      'energy ${track.energy}/5',
      'warmth ${track.warmth}/5',
    ].join(' · ');
    return AppCard(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppIconButton(
                key: ValueKey('soundtrack-preview-${track.id}'),
                tooltip: playing
                    ? AppStrings.soundtrackStopPreview
                    : AppStrings.soundtrackPreviewTrack,
                onPressed: onPreview,
                variant: AppIconButtonVariant.tonal,
                size: AppIconButtonSize.sm,
                icon: AppIcon(
                  playing ? AppIcons.stop : AppIcons.play,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            track.title,
                            style: theme.textTheme.titleMediumEmphasized,
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              badge!,
                              style: theme.textTheme.labelSmallEmphasized
                                  ?.copyWith(
                                    color: scheme.onSecondaryContainer,
                                  ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (composerLine.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        composerLine,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      metaLine,
                      style: theme.textTheme.labelMediumEmphasized?.copyWith(
                        color: playing
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    if (track.description.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(track.description, style: muted),
                    ],
                    if (track.traits.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(track.traits.join(' · '), style: label),
                    ],
                    if (track.performer.trim().isNotEmpty ||
                        track.license.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        [
                          if (track.performer.trim().isNotEmpty)
                            track.performer.trim(),
                          if (track.license.trim().isNotEmpty)
                            track.license.trim(),
                        ].join(' · '),
                        style: label,
                      ),
                    ],
                    if (track.attribution.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(track.attribution, style: label),
                    ],
                    if (track.sourceUrl.trim().isNotEmpty ||
                        track.licenseUrl.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 4,
                        children: [
                          if (track.sourceUrl.trim().isNotEmpty &&
                              onOpenLink != null)
                            TextButton.icon(
                              key: ValueKey('soundtrack-source-${track.id}'),
                              onPressed: () =>
                                  unawaited(onOpenLink!(track.sourceUrl)),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(0, 32),
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: const AppIcon(
                                AppIcons.externalLink,
                                size: 16,
                              ),
                              label: const Text(AppStrings.soundtrackSourceLink),
                            ),
                          if (track.licenseUrl.trim().isNotEmpty &&
                              onOpenLink != null)
                            TextButton.icon(
                              key: ValueKey('soundtrack-license-${track.id}'),
                              onPressed: () =>
                                  unawaited(onOpenLink!(track.licenseUrl)),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(0, 32),
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: const AppIcon(
                                AppIcons.externalLink,
                                size: 16,
                              ),
                              label: const Text(
                                AppStrings.soundtrackLicenseLink,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (footer != null) ...[const SizedBox(height: 8), footer!],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}

class _CustomTrackEditorDialog extends StatefulWidget {
  const _CustomTrackEditorDialog({
    required this.track,
    required this.library,
  });

  final SoundtrackTrack track;
  final SoundtrackLibrary library;

  @override
  State<_CustomTrackEditorDialog> createState() =>
      _CustomTrackEditorDialogState();
}

class _CustomTrackEditorDialogState extends State<_CustomTrackEditorDialog> {
  late final TextEditingController _title;
  late final TextEditingController _composer;
  late final TextEditingController _mood;
  late final TextEditingController _traits;
  late final TextEditingController _description;
  late final TextEditingController _useFor;
  late final TextEditingController _avoidFor;
  late String _moodGroup;
  late double _energy;
  late double _warmth;
  late double _volume;
  late bool _include;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final track = widget.track;
    _title = TextEditingController(text: track.title);
    _composer = TextEditingController(text: track.composer);
    _mood = TextEditingController(text: track.mood);
    _traits = TextEditingController(text: track.traits.join(', '));
    _description = TextEditingController(text: track.description);
    _useFor = TextEditingController(text: track.useFor);
    _avoidFor = TextEditingController(text: track.avoidFor);
    _moodGroup = track.moodGroup;
    _energy = track.energy.toDouble().clamp(1, 5);
    _warmth = track.warmth.toDouble().clamp(1, 5);
    _volume = track.defaultVolume.clamp(0.1, 0.8);
    _include = track.includeInPlans;
  }

  @override
  void dispose() {
    _title.dispose();
    _composer.dispose();
    _mood.dispose();
    _traits.dispose();
    _description.dispose();
    _useFor.dispose();
    _avoidFor.dispose();
    super.dispose();
  }

  List<String> _parsedTraits() => [
    for (final part in _traits.text.split(','))
      if (part.trim().isNotEmpty) part.trim(),
  ];

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.library.updateCustomTrack(
        id: widget.track.id,
        title: _title.text,
        composer: _composer.text,
        mood: _mood.text,
        moodGroup: _moodGroup,
        traits: _parsedTraits(),
        description: _description.text,
        energy: _energy.round(),
        warmth: _warmth.round(),
        useFor: _useFor.text,
        avoidFor: _avoidFor.text,
        defaultVolume: _volume,
        includeInPlans: _include,
      );
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final issues = customSoundtrackMetadataIssues(
      title: _title.text,
      moodGroup: _moodGroup,
      traits: _parsedTraits(),
      energy: _energy.round(),
      warmth: _warmth.round(),
      defaultVolume: _volume,
    );
    final valid = issues.isEmpty;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return AlertDialog(
      title: const Text(AppStrings.soundtrackMetadataEditorTitle),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('soundtrack-metadata-title'),
                controller: _title,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: AppStrings.soundtrackTitleLabel,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('soundtrack-metadata-composer'),
                controller: _composer,
                decoration: const InputDecoration(
                  labelText: AppStrings.soundtrackArtistLabel,
                ),
              ),
              const SizedBox(height: 10),
              InputDecorator(
                decoration: const InputDecoration(
                  labelText: AppStrings.soundtrackMoodGroupLabel,
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    key: const ValueKey('soundtrack-metadata-mood-group'),
                    value: _moodGroup.isEmpty ? null : _moodGroup,
                    isExpanded: true,
                    dropdownColor: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(16),
                    items: [
                      for (final group in soundtrackMoodGroups)
                        DropdownMenuItem(
                          value: group.id,
                          child: Text(group.label),
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _moodGroup = value;
                        if (_mood.text.trim().isEmpty) {
                          _mood.text = soundtrackMoodLabel(value);
                        }
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('soundtrack-metadata-mood'),
                controller: _mood,
                decoration: const InputDecoration(
                  labelText: AppStrings.soundtrackMoodLabel,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('soundtrack-metadata-traits'),
                controller: _traits,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: AppStrings.soundtrackTraitsLabel,
                  hintText: AppStrings.soundtrackTraitsHint,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('soundtrack-metadata-description'),
                controller: _description,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: AppStrings.soundtrackDescriptionLabel,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('soundtrack-metadata-use-for'),
                controller: _useFor,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: AppStrings.soundtrackUseForLabel,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('soundtrack-metadata-avoid-for'),
                controller: _avoidFor,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: AppStrings.soundtrackAvoidForLabel,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '${AppStrings.soundtrackEnergyLabel}: ${_energy.round()}/5',
                style: theme.textTheme.labelMedium,
              ),
              Slider(
                key: const ValueKey('soundtrack-metadata-energy'),
                value: _energy,
                min: 1,
                max: 5,
                divisions: 4,
                label: '${_energy.round()}/5',
                onChanged: (value) => setState(() => _energy = value),
              ),
              Text(
                '${AppStrings.soundtrackWarmthLabel}: ${_warmth.round()}/5',
                style: theme.textTheme.labelMedium,
              ),
              Slider(
                key: const ValueKey('soundtrack-metadata-warmth'),
                value: _warmth,
                min: 1,
                max: 5,
                divisions: 4,
                label: '${_warmth.round()}/5',
                onChanged: (value) => setState(() => _warmth = value),
              ),
              Text(
                '${AppStrings.soundtrackDefaultVolumeLabel}: '
                '${(_volume * 100).round()}%',
                style: theme.textTheme.labelMedium,
              ),
              Slider(
                key: const ValueKey('soundtrack-metadata-volume'),
                value: _volume,
                min: 0.1,
                max: 0.8,
                divisions: 14,
                label: '${(_volume * 100).round()}%',
                onChanged: (value) => setState(() => _volume = value),
              ),
              if (!valid) ...[
                const SizedBox(height: 4),
                Text(
                  AppStrings.soundtrackMetadataIncomplete,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  issues.join(' '),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              AppSwitchTile(
                key: const ValueKey('soundtrack-metadata-include'),
                contentPadding: EdgeInsets.zero,
                title: const Text(AppStrings.soundtrackIncludeInPlans),
                subtitle: Text(
                  valid
                      ? AppStrings.soundtrackIncludeInPlansDescription
                      : AppStrings.soundtrackMetadataIncomplete,
                  style: muted,
                ),
                value: valid && _include,
                onChanged: valid
                    ? (value) => setState(() => _include = value)
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text(AppStrings.cancel),
        ),
        FilledButton(
          key: const ValueKey('soundtrack-metadata-save'),
          onPressed: _saving ? null : () => unawaited(_save()),
          child: const Text(AppStrings.save),
        ),
      ],
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 KB';
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(1)} MB';
}
