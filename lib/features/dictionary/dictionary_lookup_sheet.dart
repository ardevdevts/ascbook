import 'dart:async';

import 'package:html_unescape/html_unescape.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import 'dictionary_library.dart';

Future<void> showDictionaryLookupSheet({
  required BuildContext context,
  required DictionaryLibrary library,
  required String query,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 720),
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.88,
      child: DictionaryLookupSheet(library: library, query: query),
    ),
  );
}

class DictionaryLookupSheet extends StatefulWidget {
  const DictionaryLookupSheet({
    super.key,
    required this.library,
    required this.query,
  });

  final DictionaryLibrary library;
  final String query;

  @override
  State<DictionaryLookupSheet> createState() => _DictionaryLookupSheetState();
}

class _DictionaryLookupSheetState extends State<DictionaryLookupSheet> {
  late final TextEditingController _queryController;
  List<InstalledDictionary> _dictionaries = const [];
  List<DictionaryEntry> _entries = const [];
  String? _dictionaryId;
  String? _error;
  bool _loading = true;
  bool _importing = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _queryController = TextEditingController(text: widget.query);
    unawaited(_load());
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await widget.library.load();
      if (!mounted) return;
      setState(() {
        _dictionaries = widget.library.dictionaries;
        _dictionaryId = widget.library.activeDictionary?.id;
      });
      await _lookup();
    } on Object {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = AppStrings.dictionaryCatalogInvalid;
        });
      }
    }
  }

  Future<void> _lookup() async {
    if (_dictionaries.isEmpty || _dictionaryId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final entries = await widget.library.lookup(
        _queryController.text,
        dictionaryId: _dictionaryId,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _entries = entries;
        _loading = false;
      });
    } on Object {
      if (!mounted || request != _request) return;
      setState(() {
        _entries = const [];
        _loading = false;
        _error = AppStrings.dictionaryLookupFailed;
      });
    }
  }

  Future<void> _selectDictionary(String? id) async {
    if (id == null) return;
    setState(() => _dictionaryId = id);
    await widget.library.selectDictionary(id);
    await _lookup();
  }

  Future<void> _import() async {
    if (_importing) return;
    setState(() {
      _importing = true;
      _error = null;
    });
    try {
      final dictionary = await widget.library.pickAndImport();
      if (!mounted) return;
      if (dictionary != null) {
        setState(() {
          _dictionaries = widget.library.dictionaries;
          _dictionaryId = widget.library.activeDictionary?.id;
        });
        await _lookup();
      }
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    AppStrings.dictionaryLookupTitle,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: AppStrings.close,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(AppIcons.close),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _queryController,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => unawaited(_lookup()),
                    decoration: const InputDecoration(
                      labelText: AppStrings.dictionaryQueryHint,
                      prefixIcon: Icon(AppIcons.search),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: AppStrings.dictionarySearchAction,
                  onPressed: _loading ? null : () => unawaited(_lookup()),
                  icon: const Icon(AppIcons.search),
                ),
              ],
            ),
          ),
          if (_dictionaries.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: DropdownButtonFormField<String>(
                key: ValueKey(_dictionaryId),
                initialValue: _dictionaryId,
                decoration: const InputDecoration(
                  labelText: AppStrings.dictionaryChoose,
                ),
                items: [
                  for (final dictionary in _dictionaries)
                    DropdownMenuItem(
                      value: dictionary.id,
                      child: Text(
                        dictionary.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _selectDictionary,
              ),
            ),
          if (_loading) const LinearProgressIndicator(),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                error,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          Expanded(child: _results(context)),
        ],
      ),
    );
  }

  Widget _results(BuildContext context) {
    if (_dictionaries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(AppStrings.dictionaryNoInstalled),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _importing ? null : _import,
                icon: const Icon(AppIcons.add),
                label: const Text(AppStrings.dictionaryAdd),
              ),
            ],
          ),
        ),
      );
    }
    if (_loading) return const SizedBox.shrink();
    if (_entries.isEmpty) {
      return const Center(child: Text(AppStrings.dictionaryNoMatches));
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      itemCount: _entries.length,
      separatorBuilder: (_, _) => const Divider(height: 24),
      itemBuilder: (context, index) {
        final entry = _entries[index];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              entry.headword,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            for (final definition in entry.definitions)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SelectableText(_plainDefinition(definition)),
              ),
          ],
        );
      },
    );
  }
}

String _plainDefinition(DictionaryDefinition definition) {
  if (definition.type != 'h' && definition.type != 'x') return definition.text;
  final text = definition.text
      .replaceAll(RegExp(r'<(br|hr)\b[^>]*>', caseSensitive: false), '\n')
      .replaceAll(
        RegExp(r'</(p|div|li|h[1-6]|tr)\s*>', caseSensitive: false),
        '\n',
      )
      .replaceAll(
        RegExp(
          r'<script\b[^>]*>.*?</script\s*>',
          caseSensitive: false,
          dotAll: true,
        ),
        '',
      )
      .replaceAll(
        RegExp(
          r'<style\b[^>]*>.*?</style\s*>',
          caseSensitive: false,
          dotAll: true,
        ),
        '',
      )
      .replaceAll(RegExp(r'<[^>]*>'), '');
  return HtmlUnescape().convert(text).trim();
}
