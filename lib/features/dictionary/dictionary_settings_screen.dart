import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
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
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.dictionaryManageTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_importing) ...[
                      const LinearProgressIndicator(),
                      const SizedBox(height: 8),
                      const Text(AppStrings.dictionaryImportInProgress),
                      const SizedBox(height: 8),
                    ],
                    OutlinedButton.icon(
                      onPressed: _importing ? null : _import,
                      icon: const Icon(AppIcons.add),
                      label: const Text(AppStrings.dictionaryAdd),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _importing ? null : _browseCatalog,
                      icon: const Icon(AppIcons.fontDownload),
                      label: const Text(AppStrings.dictionaryBrowseCatalog),
                    ),
                    if (_error case final error?) ...[
                      const SizedBox(height: 12),
                      Text(
                        error,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (_library.dictionaries.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(AppStrings.dictionaryNoInstalled),
                        ),
                      )
                    else
                      for (final dictionary in _library.dictionaries)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          selected:
                              dictionary.id == _library.activeDictionary?.id,
                          leading: Icon(
                            dictionary.id == _library.activeDictionary?.id
                                ? AppIcons.checkCircle
                                : AppIcons.book,
                          ),
                          title: Text(dictionary.name),
                          subtitle: Text(
                            [
                              if (dictionary.id ==
                                  _library.activeDictionary?.id)
                                AppStrings.dictionarySelected,
                              AppStrings.dictionaryWordCount(
                                dictionary.wordCount,
                              ),
                              if (dictionary.language != null)
                                AppStrings.dictionaryLanguage(
                                  dictionary.language!,
                                ),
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
                            icon: const Icon(AppIcons.delete),
                            onPressed: _importing
                                ? null
                                : () => _remove(dictionary),
                          ),
                        ),
                  ],
                ),
        ),
      ),
    );
  }
}
