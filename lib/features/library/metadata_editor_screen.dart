import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';
import '../metadata/metadata_rules.dart';
import 'book_details.dart';
import 'library_store.dart';
import '../../core/app_icons.dart';
import '../../core/app_surfaces.dart';

/// Reader edits for the core bibliographic fields (FR-MET-06, FR-MET-07).
///
/// Saved fields become `reader` provenance and locked, so later automatic
/// updates cannot overwrite them.
class MetadataEditorScreen extends StatefulWidget {
  const MetadataEditorScreen({
    super.key,
    required this.store,
    required this.bookId,
  });

  final LibraryStore store;
  final String bookId;

  @override
  State<MetadataEditorScreen> createState() => _MetadataEditorScreenState();
}

class _AuthorDraft {
  _AuthorDraft({required String name, required this.role})
    : name = TextEditingController(text: name);

  final TextEditingController name;
  String role;

  void dispose() => name.dispose();
}

class _MetadataEditorScreenState extends State<MetadataEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _subtitle = TextEditingController();
  final _seriesName = TextEditingController();
  final _seriesIndex = TextEditingController();
  final _seriesTotal = TextEditingController();
  final _publisher = TextEditingController();
  final _publishDate = TextEditingController();
  final _language = TextEditingController();
  final _description = TextEditingController();
  final _tagInput = TextEditingController();
  final List<_AuthorDraft> _authors = [];
  final Set<String> _tags = {};

  List<({String id, String name, int count})> _allTags = const [];
  BookDetails? _details;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _subtitle.dispose();
    _seriesName.dispose();
    _seriesIndex.dispose();
    _seriesTotal.dispose();
    _publisher.dispose();
    _publishDate.dispose();
    _language.dispose();
    _description.dispose();
    _tagInput.dispose();
    for (final author in _authors) {
      author.dispose();
    }
    super.dispose();
  }

  void _load() {
    final repository = widget.store.repository;
    final details = repository?.loadBookDetails(widget.bookId);
    if (details == null) {
      setState(() => _loading = false);
      return;
    }
    _title.text = details.title;
    _subtitle.text = details.subtitle ?? '';
    _seriesName.text = details.seriesName ?? '';
    final indexDisplay =
        details.seriesIndexDisplay ??
        (details.seriesIndex == null ? '' : _formatIndex(details.seriesIndex!));
    _seriesIndex.text = indexDisplay;
    _seriesTotal.text = details.seriesTotal?.toString() ?? '';
    _publisher.text = details.publisher ?? '';
    _publishDate.text = details.publishDate ?? '';
    _language.text = details.language == 'und' ? '' : details.language;
    _description.text = details.description ?? '';
    for (final author in _authors) {
      author.dispose();
    }
    _authors
      ..clear()
      ..addAll([
        for (final a in details.authors)
          _AuthorDraft(name: a.name, role: a.role),
      ]);
    _tags
      ..clear()
      ..addAll(details.tags);
    _allTags = repository!.listTags();
    setState(() {
      _details = details;
      _loading = false;
    });
  }

  String _formatIndex(double value) {
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toString();
  }

  void _refreshDetails() {
    final details = widget.store.repository?.loadBookDetails(widget.bookId);
    if (details == null || !mounted) return;
    setState(() => _details = details);
  }

  Future<void> _unlock(List<String> fields) async {
    final repository = widget.store.repository;
    if (repository == null) return;
    for (final field in fields) {
      repository.metadata.unlockField(widget.bookId, field);
    }
    _refreshDetails();
    widget.store.reload();
  }

  Future<void> _unlockAll() async {
    final repository = widget.store.repository;
    if (repository == null) return;
    repository.metadata.unlockAllFields(widget.bookId);
    _refreshDetails();
    widget.store.reload();
  }

  void _addAuthor() {
    setState(() {
      _authors.add(_AuthorDraft(name: '', role: 'author'));
    });
  }

  void _addTag([String? value]) {
    final name = cleanText(value ?? _tagInput.text);
    if (name != null) {
      _tags.removeWhere((tag) => tag.toLowerCase() == name.toLowerCase());
      _tags.add(name);
    }
    _tagInput.clear();
    setState(() {});
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final repository = widget.store.repository;
    if (repository == null || _details == null) return;
    setState(() => _saving = true);
    try {
      final indexText = _seriesIndex.text.trim();
      final index = indexText.isEmpty
          ? null
          : double.tryParse(indexText.replaceAll(',', '.'));
      final date = parseDateText(_publishDate.text);
      final edits = BookMetadataEdits(
        title: _title.text,
        subtitle: _subtitle.text,
        authors: [
          for (final author in _authors)
            if (cleanText(author.name.text) != null)
              AuthorEntry(name: author.name.text.trim(), role: author.role),
        ],
        seriesName: _seriesName.text,
        seriesIndex: index,
        seriesIndexDisplay: index == null ? null : indexText,
        seriesTotal: int.tryParse(_seriesTotal.text.trim()),
        publisher: _publisher.text,
        publishDate: date?.text,
        publishDatePrecision: date?.precision,
        language: _language.text,
        description: _description.text,
        tags: _tags.toList(),
      );
      repository.saveReaderMetadata(widget.bookId, edits);
      widget.store.reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text(AppStrings.savedMessage)));
      Navigator.of(context).pop(true);
    } on Object {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text(AppStrings.saveFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = _details;
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.editMetadata),
        actions: [
          FilledButton(
            onPressed: _saving || details == null ? null : _save,
            child: const Text(AppStrings.save),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : details == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(AppStrings.bookNotFound),
              ),
            )
          : Form(
              key: _formKey,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                    children: [
                      if (details.locks.isNotEmpty) ...[
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _unlockAll,
                            icon: const Icon(AppIcons.lockOpen, size: 18),
                            label: const Text(AppStrings.unlockAll),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      _panel(
                        context,
                        children: [
                          TextFormField(
                            controller: _title,
                            decoration: const InputDecoration(
                              labelText: AppStrings.titleLabel,
                            ),
                            validator: (value) =>
                                (value == null || value.trim().isEmpty)
                                ? AppStrings.titleRequired
                                : null,
                          ),
                          _sourceRow('title', const ['title']),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _subtitle,
                            decoration: const InputDecoration(
                              labelText: AppStrings.subtitleLabel,
                            ),
                          ),
                          _sourceRow('subtitle', const ['subtitle']),
                        ],
                      ),
                      const SizedBox(height: 24),
                      _panel(
                        context,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  AppStrings.authorsLabel,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _addAuthor,
                                icon: const Icon(AppIcons.add, size: 18),
                                label: const Text(AppStrings.addAuthor),
                              ),
                            ],
                          ),
                          if (_authors.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                AppStrings.unknownAuthor,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                              ),
                            ),
                          for (var i = 0; i < _authors.length; i++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _authorRow(i),
                            ),
                          _sourceRow('authors', const ['authors']),
                        ],
                      ),
                      const SizedBox(height: 24),
                      _panel(
                        context,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextFormField(
                                  controller: _seriesName,
                                  decoration: const InputDecoration(
                                    labelText: AppStrings.seriesLabel,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  controller: _seriesIndex,
                                  decoration: const InputDecoration(
                                    labelText: AppStrings.seriesIndexLabel,
                                  ),
                                  validator: _validateSeriesIndex,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 1,
                                child: TextFormField(
                                  controller: _seriesTotal,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: AppStrings.seriesTotalLabel,
                                  ),
                                  validator: (value) {
                                    final text = value?.trim() ?? '';
                                    if (text.isEmpty) return null;
                                    return int.tryParse(text) == null
                                        ? AppStrings.invalidSeriesTotal
                                        : null;
                                  },
                                ),
                              ),
                            ],
                          ),
                          _sourceRow('seriesName', const [
                            'seriesName',
                            'seriesIndex',
                            'seriesIndexDisplay',
                            'seriesTotal',
                            'seriesSource',
                          ]),
                        ],
                      ),
                      const SizedBox(height: 24),
                      _panel(
                        context,
                        children: [
                          TextFormField(
                            controller: _publisher,
                            decoration: const InputDecoration(
                              labelText: AppStrings.publisherLabel,
                            ),
                          ),
                          _sourceRow('publisher', const ['publisher']),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _publishDate,
                            decoration: const InputDecoration(
                              labelText: AppStrings.publishDateLabel,
                              hintText: AppStrings.publishDateHint,
                            ),
                            validator: (value) {
                              final text = value?.trim() ?? '';
                              if (text.isEmpty) return null;
                              return parseDateText(text) == null
                                  ? AppStrings.invalidDate
                                  : null;
                            },
                          ),
                          _sourceRow('publishDate', const [
                            'publishDate',
                            'publishDatePrecision',
                          ]),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _language,
                            decoration: const InputDecoration(
                              labelText: AppStrings.languageLabel,
                              hintText: AppStrings.languageHint,
                            ),
                          ),
                          _sourceRow('language', const ['language']),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _description,
                            minLines: 3,
                            maxLines: 8,
                            decoration: const InputDecoration(
                              labelText: AppStrings.descriptionLabel,
                            ),
                          ),
                          _sourceRow('description', const ['description']),
                        ],
                      ),
                      const SizedBox(height: 24),
                      _panel(
                        context,
                        children: [
                          Text(
                            AppStrings.tagsLabel,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: 12),
                          if (_tags.isNotEmpty) ...[
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final tag
                                    in _tags.toList()..sort(
                                      (a, b) => a.toLowerCase().compareTo(
                                        b.toLowerCase(),
                                      ),
                                    ))
                                  InputChip(
                                    label: Text(tag),
                                    onDeleted: () => setState(() {
                                      _tags.remove(tag);
                                    }),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                          ],
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _tagInput,
                                  decoration: const InputDecoration(
                                    hintText: AppStrings.tagHint,
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                  ),
                                  onSubmitted: (_) => _addTag(),
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: _addTag,
                                child: const Text(AppStrings.addTag),
                              ),
                            ],
                          ),
                          ..._tagSuggestions(),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  String? _validateSeriesIndex(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final parsed = double.tryParse(text.replaceAll(',', '.'));
    if (parsed == null || parsed < 0) return AppStrings.invalidSeriesIndex;
    return null;
  }

  List<Widget> _tagSuggestions() {
    final query = _tagInput.text.trim().toLowerCase();
    if (query.isEmpty) return const [];
    final matches = _allTags
        .where(
          (tag) =>
              tag.name.toLowerCase().contains(query) &&
              !_tags.any((t) => t.toLowerCase() == tag.name.toLowerCase()),
        )
        .take(8)
        .toList();
    if (matches.isEmpty) return const [];
    return [
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final tag in matches)
            ActionChip(
              label: Text('${tag.name} (${tag.count})'),
              onPressed: () => _addTag(tag.name),
            ),
        ],
      ),
    ];
  }

  Widget _authorRow(int index) {
    final draft = _authors[index];
    final roles = <String>{
      ...creatorRoles,
      for (final author in _authors) author.role,
    }.toList();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: TextFormField(
            controller: draft.name,
            decoration: const InputDecoration(
              labelText: AppStrings.authorNameLabel,
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 160,
          child: DropdownButtonFormField<String>(
            initialValue: draft.role,
            dropdownColor: AppSurfaces.of(context).glassPanel,
            borderRadius: BorderRadius.circular(14),
            decoration: const InputDecoration(labelText: AppStrings.roleLabel),
            items: [
              for (final role in roles)
                DropdownMenuItem(
                  value: role,
                  child: Text(AppStrings.creatorRoleLabel(role)),
                ),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() => draft.role = value);
            },
          ),
        ),
        const SizedBox(width: 8),
        _TonalIconButton(
          tooltip: AppStrings.remove,
          icon: AppIcons.close,
          onPressed: () {
            setState(() {
              _authors.removeAt(index).dispose();
            });
          },
        ),
      ],
    );
  }

  Widget _sourceRow(String field, List<String> unlockFields) {
    final details = _details;
    if (details == null) return const SizedBox.shrink();
    final source = details.provenance[field];
    final locked = details.locks.contains(field);
    if (source == null && !locked) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final label = source == null
        ? AppStrings.locked
        : AppStrings.sourceLabel(source);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Row(
        children: [
          Icon(
            locked ? AppIcons.lock : AppIcons.info,
            size: 14,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
          if (locked) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => _unlock(unlockFields),
              child: const Text(AppStrings.unlockField),
            ),
          ],
        ],
      ),
    );
  }

  Widget _panel(BuildContext context, {required List<Widget> children}) {
    final surfaces = AppSurfaces.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surfaces.surface2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: surfaces.hairline, width: 0.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _TonalIconButton extends StatelessWidget {
  const _TonalIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      style: IconButton.styleFrom(
        backgroundColor: scheme.surfaceContainerHighest,
        foregroundColor: scheme.onSurface,
        fixedSize: const Size(36, 36),
        minimumSize: const Size(36, 36),
        padding: EdgeInsets.zero,
        iconSize: 20,
      ),
    );
  }
}
