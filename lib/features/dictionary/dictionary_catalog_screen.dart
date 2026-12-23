import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../core/app_surfaces.dart';
import '../../l10n/strings.dart';
import 'dictionary_catalog.dart';
import 'dictionary_library.dart';

class DictionaryCatalogScreen extends StatefulWidget {
  const DictionaryCatalogScreen({super.key, required this.library});

  final DictionaryLibrary library;

  @override
  State<DictionaryCatalogScreen> createState() =>
      _DictionaryCatalogScreenState();
}

class _DictionaryCatalogScreenState extends State<DictionaryCatalogScreen> {
  final DictionaryCatalogClient _catalog = DictionaryCatalogClient();
  final TextEditingController _searchController = TextEditingController();
  List<DictionaryCatalogEntry> _entries = const [];
  bool _loading = true;
  bool _installing = false;
  String? _error;
  String? _downloadingId;
  double? _downloadProgress;
  String? _catalogWarning;

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  @override
  void dispose() {
    _catalog.cancelDownload();
    unawaited(_catalog.close());
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final entries = await _catalog.load();
      if (mounted) {
        setState(() {
          _entries = entries;
          _catalogWarning = _catalog.warning;
          _loading = false;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _catalogWarning = null;
          _error = AppStrings.dictionaryCatalogLoadFailed('$error');
        });
      }
    }
  }

  List<DictionaryCatalogEntry> get _results {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return const [];
    return _entries
        .where(
          (entry) =>
              '${entry.title} ${entry.id} ${entry.providerName} '
                      '${entry.sourceUrl ?? ''}'
                  .toLowerCase()
                  .contains(query),
        )
        .toList(growable: false);
  }

  Future<void> _download(DictionaryCatalogEntry entry) async {
    if (_downloadingId != null) return;
    final approved = await _confirmLicense(entry);
    if (approved != true || !mounted) return;

    setState(() {
      _downloadingId = entry.id;
      _downloadProgress = 0;
      _installing = false;
      _error = null;
    });
    Directory? temporaryDirectory;
    try {
      temporaryDirectory = await Directory.systemTemp.createTemp(
        'ascbook-dictionary-',
      );
      final package = await _catalog.download(
        entry,
        destination: temporaryDirectory,
        onProgress: (received, total) {
          if (mounted && _downloadingId == entry.id) {
            setState(() => _downloadProgress = received / total);
          }
        },
      );
      if (!mounted) return;
      setState(() => _installing = true);
      final existing = widget.library.dictionaries
          .where(
            (dictionary) =>
                dictionary.sourceCatalogId == entry.catalogId ||
                dictionary.sourceCatalogId == entry.id,
          )
          .firstOrNull;
      final oldWasActive = existing?.id == widget.library.activeDictionary?.id;
      final installed = await widget.library.importPackage(
        package,
        sourceCatalogId: entry.catalogId,
        sourceProvider: entry.providerName,
        sourceVersion: entry.version,
        sourceUrl: entry.sourceUrl?.toString(),
      );
      if (existing != null) {
        if (oldWasActive) await widget.library.selectDictionary(installed.id);
        await widget.library.removeDictionary(existing.id);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.dictionaryDownloaded(entry.title))),
        );
      }
    } on DictionaryDownloadCancelled {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(AppStrings.dictionaryDownloadCancelled)),
        );
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = AppStrings.dictionaryDownloadFailed('$error'));
      }
    } finally {
      if (temporaryDirectory != null && await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
      if (mounted) {
        setState(() {
          _downloadingId = null;
          _downloadProgress = null;
          _installing = false;
        });
      }
    }
  }

  Future<bool?> _confirmLicense(DictionaryCatalogEntry entry) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.dictionaryReviewLicense),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppStrings.dictionaryLicenseNotice(
                  entry.providerName,
                  entry.title,
                ),
              ),
              const SizedBox(height: 8),
              Text(AppStrings.dictionaryLicenseName(entry.licenseName)),
              if (entry.attributionNote case final note?) ...[
                const SizedBox(height: 8),
                Text(note),
              ],
              const SizedBox(height: 12),
              const Text(AppStrings.dictionaryLicenseSource),
              if (entry.sourceUrl != null) ...[
                const SizedBox(height: 4),
                SelectableText(entry.sourceUrl.toString()),
              ],
              const SizedBox(height: 12),
              Text(
                entry.providerId == 'freedict'
                    ? AppStrings.dictionaryFreeDictLicenseGuidance
                    : AppStrings.dictionaryReaderDictLicenseGuidance,
              ),
              const SizedBox(height: 4),
              SelectableText(entry.licenseUrl.toString()),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(AppStrings.dictionaryDownload),
          ),
        ],
      ),
    );
  }

  void _cancelDownload() => _catalog.cancelDownload();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final results = _results;
    final installedIds = widget.library.dictionaries
        .map((dictionary) => dictionary.sourceCatalogId)
        .whereType<String>()
        .toSet();
    return PopScope(
      canPop: !_installing,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: () => Navigator.of(context).maybePop(),
            style: IconButton.styleFrom(
              backgroundColor: scheme.surfaceContainerHighest,
              foregroundColor: scheme.onSurface,
              fixedSize: const Size(36, 36),
              minimumSize: const Size(36, 36),
              padding: EdgeInsets.zero,
              shape: const CircleBorder(),
            ),
            iconSize: 20,
            icon: const Icon(AppIcons.back),
          ),
          title: const Text(AppStrings.dictionaryCatalogTitle),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: _loading
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 12),
                          Text(
                            AppStrings.dictionaryCatalogLoading,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                    children: [
                      Text(
                        AppStrings.dictionaryCatalogDescription,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        textInputAction: TextInputAction.search,
                        style: theme.textTheme.bodyMedium,
                        decoration: InputDecoration(
                          hintText: AppStrings.dictionaryCatalogSearchHint,
                          prefixIcon: const Icon(AppIcons.search, size: 18),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 40,
                          ),
                          suffixIconConstraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 40,
                          ),
                          suffixIcon: _searchController.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: AppStrings.clearSearch,
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {});
                                  },
                                  style: IconButton.styleFrom(
                                    fixedSize: const Size(32, 32),
                                    minimumSize: const Size(32, 32),
                                    padding: EdgeInsets.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    shape: const CircleBorder(),
                                  ),
                                  iconSize: 18,
                                  icon: const Icon(AppIcons.clear),
                                ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                      ),
                      if (_downloadingId != null) ...[
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: _downloadProgress,
                            minHeight: 4,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _installing
                                    ? AppStrings.dictionaryInstallInProgress
                                    : AppStrings.dictionaryDownloadProgress(
                                        ((_downloadProgress ?? 0) * 100)
                                            .round(),
                                      ),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: _installing ? null : _cancelDownload,
                              child: const Text(AppStrings.cancel),
                            ),
                          ],
                        ),
                      ],
                      if (_catalogWarning case final warning?) ...[
                        const SizedBox(height: 12),
                        Text(
                          warning,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ],
                      if (_error case final error?) ...[
                        const SizedBox(height: 12),
                        Text(
                          error,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.error,
                            height: 1.35,
                          ),
                        ),
                        if (_entries.isEmpty)
                          TextButton(
                            onPressed: _loadCatalog,
                            child: const Text(AppStrings.retry),
                          ),
                      ],
                      const SizedBox(height: 16),
                      if (_searchController.text.trim().isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: Center(
                            child: Text(
                              AppStrings.dictionaryCatalogSearchPrompt,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        )
                      else if (results.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: Center(
                            child: Text(
                              AppStrings.dictionaryCatalogNoResults,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        )
                      else
                        for (var i = 0; i < results.length; i++) ...[
                          if (i > 0) const SizedBox(height: 12),
                          _catalogTile(
                            results[i],
                            installed:
                                installedIds.contains(results[i].catalogId) ||
                                installedIds.contains(results[i].id),
                          ),
                        ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _catalogTile(DictionaryCatalogEntry entry, {required bool installed}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = AppSurfaces.of(context);
    final isDownloading = _downloadingId == entry.id;
    final muted = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12.5,
      color: scheme.onSurfaceVariant,
      height: 1.35,
    );
    final metadata = [
      if (entry.headwords case final headwords?)
        AppStrings.dictionaryWordCount(headwords),
      AppStrings.dictionaryCatalogVersion(entry.version),
      AppStrings.dictionaryLicenseName(entry.licenseName),
      AppStrings.dictionaryDownloadSize(_formatSize(entry.downloadSize)),
      if (entry.releaseDate != null)
        AppStrings.dictionaryCatalogReleaseDate(
          entry.releaseDate!.toIso8601String().substring(0, 10),
        ),
      if (entry.sourceUrl != null)
        AppStrings.dictionaryCatalogSource(entry.sourceUrl!.host),
    ].join(' · ');
    final Widget trailing;
    if (installed) {
      trailing = Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          shape: BoxShape.circle,
        ),
        child: Icon(AppIcons.checkCircle, size: 20, color: scheme.primary),
      );
    } else if (isDownloading) {
      trailing = Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          shape: BoxShape.circle,
        ),
        child: const Padding(
          padding: EdgeInsets.all(10),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    } else {
      trailing = IconButton(
        tooltip: AppStrings.dictionaryDownload,
        onPressed: _downloadingId != null ? null : () => _download(entry),
        style: IconButton.styleFrom(
          backgroundColor: scheme.surfaceContainerHighest,
          foregroundColor: scheme.onSurface,
          disabledForegroundColor: scheme.onSurface.withValues(alpha: 0.38),
          fixedSize: const Size(40, 40),
          minimumSize: const Size(40, 40),
          padding: EdgeInsets.zero,
          shape: const CircleBorder(),
        ),
        iconSize: 20,
        icon: const Icon(AppIcons.fontDownload),
      );
    }
    return Material(
      color: surfaces.surface2,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: surfaces.hairline, width: 0.6),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.title,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(entry.providerName, style: muted),
                      if (entry.description case final description?) ...[
                        const SizedBox(height: 8),
                        Text(description, style: muted),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                trailing,
              ],
            ),
            const SizedBox(height: 10),
            Text(metadata, style: muted),
          ],
        ),
      ),
    );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024 * 1024) {
      return AppStrings.dictionarySizeKilobytes((bytes / 1024).round());
    }
    return AppStrings.dictionarySizeMegabytes(
      (bytes / (1024 * 1024)).toStringAsFixed(1),
    );
  }
}

extension on DictionaryCatalogEntry {
  String get title {
    final languages = id
        .split('-')
        .map(AppStrings.dictionaryLanguageName)
        .toList();
    if (languages.every((language) => language != null)) {
      return '${languages[0]} → ${languages[1]}';
    }
    return id;
  }
}
