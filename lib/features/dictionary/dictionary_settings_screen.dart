import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../core/app_surfaces.dart';
import '../../l10n/strings.dart';
import 'dictionary_catalog_screen.dart';
import 'dictionary_library.dart';

class DictionarySettingsScreen extends StatefulWidget {
  const DictionarySettingsScreen({super.key, required this.rootDirectory});

  final Directory rootDirectory;

  @override
  State<DictionarySettingsScreen> createState() =>
      _DictionarySettingsScreenState();
}

class _DictionarySettingsScreenState extends State<DictionarySettingsScreen> {
  late final DictionaryLibrary _library;
  bool _loading = true;
  bool _importing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _library = DictionaryLibrary(rootDirectory: widget.rootDirectory);
    _load();
  }

  @override
  void dispose() {
    unawaited(_library.close());
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await _library.load();
      if (mounted) setState(() => _loading = false);
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '$error';
        });
      }
    }
  }

  Future<void> _import() async {
    if (_importing) return;
    setState(() {
      _importing = true;
      _error = null;
    });
    try {
      await _library.pickAndImport();
      if (mounted) setState(() => _importing = false);
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _importing = false;
          _error = AppStrings.dictionaryImportFailed('$error');
        });
      }
    }
  }

  Future<void> _browseCatalog() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => DictionaryCatalogScreen(library: _library),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _select(String id) async {
    try {
      await _library.selectDictionary(id);
      if (mounted) setState(() => _error = null);
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _remove(InstalledDictionary dictionary) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.dictionaryRemove),
        content: Text(AppStrings.dictionaryRemoveConfirm(dictionary.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(AppStrings.dictionaryRemove),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _library.removeDictionary(dictionary.id);
      if (mounted) setState(() => _error = null);
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = AppSurfaces.of(context);
    final activeId = _library.activeDictionary?.id;
    return Scaffold(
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
        title: const Text(AppStrings.dictionaryManageTitle),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                  children: [
                    if (_importing) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: const LinearProgressIndicator(minHeight: 4),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        AppStrings.dictionaryImportInProgress,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        FilledButton.icon(
                          onPressed: _importing ? null : _import,
                          icon: const Icon(AppIcons.add, size: 18),
                          label: const Text(AppStrings.dictionaryAdd),
                        ),
                        OutlinedButton.icon(
                          onPressed: _importing ? null : _browseCatalog,
                          icon: const Icon(AppIcons.fontDownload, size: 18),
                          label: const Text(AppStrings.dictionaryBrowseCatalog),
                        ),
                      ],
                    ),
                    if (_error case final error?) ...[
                      const SizedBox(height: 12),
                      Text(
                        error,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.error,
                          height: 1.35,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (_library.dictionaries.isEmpty)
                      Material(
                        color: surfaces.surface2,
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: surfaces.hairline,
                            width: 0.6,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: Text(
                              AppStrings.dictionaryNoInstalled,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      Material(
                        color: surfaces.surface2,
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: surfaces.hairline,
                            width: 0.6,
                          ),
                        ),
                        child: Column(
                          children: [
                            for (
                              var i = 0;
                              i < _library.dictionaries.length;
                              i++
                            ) ...[
                              if (i > 0)
                                const Divider(
                                  height: 0.6,
                                  thickness: 0.6,
                                  indent: 12,
                                  endIndent: 12,
                                ),
                              _dictionaryTile(
                                _library.dictionaries[i],
                                activeId: activeId,
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _dictionaryTile(
    InstalledDictionary dictionary, {
    required String? activeId,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final selected = dictionary.id == activeId;
    return ListTile(
      selected: selected,
      leading: Icon(
        selected ? AppIcons.checkCircle : AppIcons.book,
        size: 20,
        color: selected ? scheme.primary : scheme.onSurfaceVariant,
      ),
      title: Text(dictionary.name),
      subtitle: Text(
        [
          if (selected) AppStrings.dictionarySelected,
          AppStrings.dictionaryWordCount(dictionary.wordCount),
          if (dictionary.language != null)
            AppStrings.dictionaryLanguage(dictionary.language!),
          if (dictionary.sourceCatalogId != null)
            AppStrings.dictionaryCatalogAttribution(
              dictionary.sourceProvider ?? '',
              dictionary.sourceCatalogId!,
              dictionary.sourceVersion ?? '',
            ),
        ].join(' · '),
      ),
      onTap: () => _select(dictionary.id),
      trailing: IconButton(
        tooltip: AppStrings.dictionaryRemove,
        icon: const Icon(AppIcons.delete, size: 18),
        onPressed: _importing ? null : () => _remove(dictionary),
        style: IconButton.styleFrom(
          foregroundColor: scheme.onSurfaceVariant,
          fixedSize: const Size(32, 32),
          minimumSize: const Size(32, 32),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const CircleBorder(),
        ),
      ),
    );
  }
}
