import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../l10n/strings.dart';
import '../metadata/metadata_rules.dart';
import 'book_actions.dart';
import 'book_details.dart';
import 'book_record.dart';
import 'library_store.dart';
import 'metadata_editor_screen.dart';

/// One page per book (FR-LIB-05): full metadata with sources, reading state,
/// file facts, and the actions read, edit, collections, and delete.
class BookDetailScreen extends StatefulWidget {
  const BookDetailScreen({
    super.key,
    required this.store,
    required this.bookId,
    required this.onOpen,
    required this.onChanged,
  });

  final LibraryStore store;
  final String bookId;
  final ValueChanged<BookRecord> onOpen;
  final VoidCallback onChanged;

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  BookDetails? _details;
  BookRecord? _book;

  @override
  void initState() {
    super.initState();
    _read();
  }

  void _read() {
    _details = widget.store.repository?.loadBookDetails(widget.bookId);
    final index = widget.store.books.indexWhere((b) => b.id == widget.bookId);
    _book = index < 0 ? null : widget.store.books[index];
  }

  void _reload() {
    if (!mounted) return;
    setState(_read);
  }

  Future<void> _editMetadata() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            MetadataEditorScreen(store: widget.store, bookId: widget.bookId),
      ),
    );
    _reload();
    widget.onChanged();
  }

  Future<void> _delete() async {
    final book = _book;
    if (book == null) return;
    var deleted = false;
    await deleteBookWithFeedback(
      context,
      widget.store,
      book,
      onChanged: () {
        deleted = true;
        widget.onChanged();
      },
    );
    if (deleted && mounted) Navigator.of(context).pop();
  }

  Future<void> _editCollections() async {
    final repository = widget.store.repository;
    if (repository == null) return;
    final collections = repository.listCollections();
    final selected = repository.collectionIdsForBook(widget.bookId);
    final newName = TextEditingController();

    void createLocal(StateSetter setDialogState) {
      final name = cleanText(newName.text);
      if (name == null) return;
      final id = repository.createCollection(name);
      collections.add((id: id, name: name, position: collections.length));
      selected.add(id);
      newName.clear();
      setDialogState(() {});
    }

    final changed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text(AppStrings.addToCollection),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (collections.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(AppStrings.noCollections),
                  ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final collection in collections)
                        CheckboxListTile(
                          value: selected.contains(collection.id),
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(collection.name),
                          onChanged: (value) => setDialogState(() {
                            if (value == true) {
                              selected.add(collection.id);
                            } else {
                              selected.remove(collection.id);
                            }
                          }),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: newName,
                        decoration: const InputDecoration(
                          labelText: AppStrings.newCollection,
                        ),
                        onSubmitted: (_) => createLocal(setDialogState),
                      ),
                    ),
                    IconButton(
                      tooltip: AppStrings.create,
                      icon: const Icon(Icons.add),
                      onPressed: () => createLocal(setDialogState),
                    ),
                  ],
                ),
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
              child: const Text(AppStrings.save),
            ),
          ],
        ),
      ),
    );
    if (changed != true) return;
    for (final collection in collections) {
      if (selected.contains(collection.id)) {
        repository.addBookToCollection(collection.id, widget.bookId);
      } else {
        repository.removeBookFromCollection(collection.id, widget.bookId);
      }
    }
    _reload();
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final details = _details;
    final book = _book;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          details?.title ?? AppStrings.details,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (details != null)
            IconButton(
              tooltip: AppStrings.editMetadata,
              icon: const Icon(Icons.edit_outlined),
              onPressed: _editMetadata,
            ),
        ],
      ),
      body: details == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(AppStrings.bookNotFound),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _header(context, details, book),
                    _readingSection(context, details),
                    _metadataSection(context, details),
                    _collectionsSection(context, details),
                    _fileSection(context, details),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _header(
    BuildContext context,
    BookDetails details,
    BookRecord? book,
  ) {
    final theme = Theme.of(context);
    final coverPath = details.coverRelativePath == null
        ? null
        : p.join(widget.store.rootDirectory.path, details.coverRelativePath!);
    final hasCover = coverPath != null && File(coverPath).existsSync();
    final authors = details.displayAuthors.isEmpty
        ? AppStrings.unknownAuthor
        : details.displayAuthors.map((a) => a.name).join(', ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 140,
            height: 200,
            child: hasCover
                ? Image.file(
                    File(coverPath),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const _CoverFallback(),
                  )
                : const _CoverFallback(),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(details.title, style: theme.textTheme.headlineSmall),
              if (details.subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  details.subtitle!,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Text(authors, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: book == null ? null : () => widget.onOpen(book),
                    icon: const Icon(Icons.menu_book_outlined),
                    label: const Text(AppStrings.read),
                  ),
                  OutlinedButton.icon(
                    onPressed: _editMetadata,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text(AppStrings.editMetadata),
                  ),
                  OutlinedButton.icon(
                    onPressed: _editCollections,
                    icon: const Icon(Icons.collections_bookmark_outlined),
                    label: const Text(AppStrings.addToCollection),
                  ),
                  OutlinedButton.icon(
                    onPressed: book == null ? null : _delete,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text(AppStrings.delete),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _readingSection(BuildContext context, BookDetails details) {
    final children = <Widget>[
      _infoRow(
        context,
        AppStrings.statusLabel,
        AppStrings.statusLabelFor(details.status),
      ),
      _infoRow(
        context,
        AppStrings.progressLabel,
        '${(details.progress * 100).round()}%',
      ),
      _infoRow(
        context,
        AppStrings.lastReadLabel,
        details.lastReadAt == null
            ? AppStrings.never
            : _formatDateTime(details.lastReadAt!),
      ),
      if (details.totalActiveSeconds != null)
        _infoRow(
          context,
          AppStrings.timeReadLabel,
          _formatDuration(details.totalActiveSeconds!),
        ),
      if (details.sessionCount != null)
        _infoRow(
          context,
          AppStrings.sessionsLabel,
          '${details.sessionCount}',
        ),
    ];
    return _Section(title: AppStrings.readingSection, children: children);
  }

  Widget _metadataSection(BuildContext context, BookDetails details) {
    final theme = Theme.of(context);
    final authorText = details.authors.isEmpty
        ? null
        : details.authors
              .map(
                (a) => a.role == 'author'
                    ? a.name
                    : '${a.name} (${AppStrings.creatorRoleLabel(a.role)})',
              )
              .join(', ');
    final seriesText = details.seriesName == null
        ? null
        : [
            details.seriesName!,
            if (details.seriesIndexDisplay != null)
              '#${details.seriesIndexDisplay}'
            else if (details.seriesIndex != null)
              _formatIndex(details.seriesIndex!),
            if (details.seriesTotal != null) 'of ${details.seriesTotal}',
          ].join(' ');
    final languageText =
        details.language == 'und' || details.language.isEmpty
        ? AppStrings.unspecifiedLanguage
        : details.language;
    return _Section(
      title: AppStrings.metadataSection,
      children: [
        _infoRow(
          context,
          AppStrings.subtitleLabel,
          details.subtitle,
          field: 'subtitle',
        ),
        _infoRow(
          context,
          AppStrings.authorsLabel,
          authorText,
          field: 'authors',
        ),
        _infoRow(
          context,
          AppStrings.seriesLabel,
          seriesText,
          field: 'seriesName',
        ),
        _infoRow(
          context,
          AppStrings.publisherLabel,
          details.publisher,
          field: 'publisher',
        ),
        _infoRow(
          context,
          AppStrings.publishDateLabel,
          details.publishDate,
          field: 'publishDate',
        ),
        _infoRow(
          context,
          AppStrings.languageLabel,
          languageText,
          field: 'language',
        ),
        _infoRow(
          context,
          AppStrings.descriptionLabel,
          details.description,
          field: 'description',
        ),
        if (details.tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.tagsLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tag in details.tags) Chip(label: Text(tag)),
                  ],
                ),
              ],
            ),
          ),
        if (details.subjects.isNotEmpty)
          _infoRow(
            context,
            AppStrings.subjectsLabel,
            details.subjects.join(', '),
            field: 'subjects',
          ),
        if (details.identifiers.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.identifiersLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                for (final id in details.identifiers)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${id.scheme.toUpperCase()}: ${id.value}',
                        ),
                      ),
                      if (id.isValid == false)
                        Text(
                          AppStrings.invalidIdentifier,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _collectionsSection(BuildContext context, BookDetails details) {
    return _Section(
      title: AppStrings.collectionsSection,
      children: [
        if (details.collections.isEmpty)
          const Text(AppStrings.noCollections)
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final collection in details.collections)
                Chip(label: Text(collection.name)),
            ],
          ),
      ],
    );
  }

  Widget _fileSection(BuildContext context, BookDetails details) {
    return _Section(
      title: AppStrings.fileSection,
      children: [
        _infoRow(context, AppStrings.formatLabel, details.format.toUpperCase()),
        _infoRow(context, AppStrings.filePathLabel, details.originalFileName),
        _infoRow(
          context,
          AppStrings.fileSizeLabel,
          _formatBytes(details.fileSizeBytes),
        ),
        _infoRow(context, AppStrings.addedLabel, _formatDate(details.addedAt)),
        if (details.pageCount != null)
          _infoRow(context, AppStrings.pagesLabel, '${details.pageCount}'),
        if (details.wordCount != null)
          _infoRow(context, AppStrings.wordsLabel, '${details.wordCount}'),
      ],
    );
  }

  Widget _infoRow(
    BuildContext context,
    String label,
    String? value, {
    String? field,
  }) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final source = field == null ? null : _details?.provenance[field];
    final locked = field != null && (_details?.locks.contains(field) ?? false);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(value, style: theme.textTheme.bodyMedium),
          if (source != null) ...[
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  locked ? Icons.lock_outline : Icons.info_outline,
                  size: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 3),
                Text(
                  AppStrings.sourceLabel(source),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _formatIndex(double value) {
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toString();
  }

  String _formatDateTime(DateTime value) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${value.year}-${two(value.month)}-${two(value.day)} '
        '${two(value.hour)}:${two(value.minute)}';
  }

  String _formatDate(DateTime value) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${value.year}-${two(value.month)}-${two(value.day)}';
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _formatDuration(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final minutes = seconds ~/ 60;
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    if (hours == 0) return '${minutes}m';
    return '${hours}h ${rest}m';
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          ...children,
          const Divider(height: 24),
        ],
      ),
    );
  }
}

class _CoverFallback extends StatelessWidget {
  const _CoverFallback();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.menu_book_outlined,
          size: 40,
          color: theme.colorScheme.outline,
        ),
      ),
    );
  }
}
