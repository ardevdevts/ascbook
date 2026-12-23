import 'dart:async';

import 'package:html_unescape/html_unescape.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../core/glass_surface.dart';
import '../../l10n/strings.dart';
import 'dictionary_library.dart';

Future<void> showDictionaryLookupSheet({
  required BuildContext context,
  required DictionaryLibrary library,
  required String query,
}) {
  return showGlassSheet<void>(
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
  List<InstalledDictionary> _dictionaries = const [];
  List<DictionaryEntry> _entries = const [];
  String? _dictionaryId;
  String? _error;
  bool _loading = true;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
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
        widget.query,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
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
        if (_loading) const LinearProgressIndicator(),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              error,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        Expanded(child: _results(context)),
      ],
    );
  }

  Widget _results(BuildContext context) {
    if (_dictionaries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(AppStrings.dictionaryNoInstalled),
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
