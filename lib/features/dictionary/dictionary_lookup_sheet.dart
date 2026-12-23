import 'dart:async';

import 'package:html_unescape/html_unescape.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../core/app_surfaces.dart';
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
    final scheme = theme.colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  AppStrings.dictionaryLookupTitle,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              IconButton(
                tooltip: AppStrings.close,
                onPressed: () => Navigator.of(context).pop(),
                style: IconButton.styleFrom(
                  backgroundColor: scheme.surfaceContainerHighest,
                  foregroundColor: scheme.onSurface,
                  fixedSize: const Size(36, 36),
                  minimumSize: const Size(36, 36),
                  padding: EdgeInsets.zero,
                  shape: const CircleBorder(),
                ),
                iconSize: 20,
                icon: const Icon(AppIcons.close),
              ),
            ],
          ),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: ClipRRect(
              borderRadius: BorderRadius.all(Radius.circular(2)),
              child: LinearProgressIndicator(minHeight: 4),
            ),
          ),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              error,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.error,
                height: 1.35,
              ),
            ),
          ),
        Expanded(child: _results(context)),
      ],
    );
  }

  Widget _results(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = AppSurfaces.of(context);
    if (_dictionaries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            AppStrings.dictionaryNoInstalled,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    if (_loading) return const SizedBox.shrink();
    if (_entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            AppStrings.dictionaryNoMatches,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: _entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final entry = _entries[index];
        return Material(
          color: surfaces.surface2,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: surfaces.hairline, width: 0.6),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    entry.headword,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  for (final definition in entry.definitions)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: SelectableText(
                        _plainDefinition(definition),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.35,
                        ),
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
