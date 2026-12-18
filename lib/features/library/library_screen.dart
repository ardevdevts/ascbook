import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../l10n/strings.dart';
import '../reader/epub_reader_screen.dart';
import '../reader/pdf_reader_screen.dart';
import '../settings/app_settings.dart';
import '../settings/settings_screen.dart';
import '../stats/reading_stats_screen.dart';
import 'book_actions.dart';
import 'book_detail_screen.dart';
import 'book_importer.dart';
import 'book_record.dart';
import 'library_filter.dart';
import 'library_store.dart';
import 'management_dialogs.dart';
import 'metadata_editor_screen.dart';
import '../../core/app_icons.dart';

const List<(String, String)> _sortOptions = [
  ('recent', AppStrings.sortRecent),
  ('added', AppStrings.sortAdded),
  ('title', AppStrings.sortTitle),
  ('author', AppStrings.sortAuthor),
  ('series', AppStrings.sortSeries),
  ('progress', AppStrings.sortProgress),
  ('published', AppStrings.sortPublished),
  ('size', AppStrings.sortSize),
];

/// The home screen: the local library with search, filters, view modes,
/// import, and open actions.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.settings});

  final AppSettingsController settings;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  LibraryStore? _store;
  bool _loading = true;
  bool _importing = false;

  final TextEditingController _searchController = TextEditingController();
  String? _statusFilter;
  BookFormat? _formatFilter;
  String? _collectionFilter;
  String? _tagFilter;
  String? _authorFilter;

  LibraryFilter get _filter => LibraryFilter(
    query: _searchController.text,
    status: _statusFilter,
    format: _formatFilter,
    collectionId: _collectionFilter,
    tag: _tagFilter,
    author: _authorFilter,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final documents = await getApplicationDocumentsDirectory();
      final store = LibraryStore(documents);
      await store.load();
      await widget.settings.load(store.repository!);
      if (!mounted) return;
      setState(() {
        _store = store;
        _loading = false;
      });
    } on Object {
      // No documents directory (e.g. in a widget test): show an empty library.
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _addBooks() async {
    final store = _store;
    if (store == null || _importing) return;
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['epub', 'pdf'],
    );
    if (files.isEmpty || !mounted) return;

    setState(() => _importing = true);
    final importer = BookImporter(store);
    final messages = <String>[];
    var added = 0;
    for (final file in files) {
      final path = file.path;
      if (path == null) continue;
      final outcome = await importer.importFile(path);
      final book = outcome.book;
      if (book != null) {
        store.add(book, probed: outcome.probed);
        added++;
        if (mounted) setState(() {});
      } else if (outcome.isDuplicate) {
        messages.add(AppStrings.duplicateBook);
      } else if (outcome.errorMessage != null) {
        messages.add(outcome.errorMessage!);
      }
    }
    await store.save();
    if (!mounted) return;
    setState(() => _importing = false);
    if (messages.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(messages.join('\n'))));
    } else if (added > 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AppStrings.booksAdded(added))));
    }
  }

  Future<void> _removeBook(BookRecord book) async {
    final store = _store;
    if (store == null) return;
    await deleteBookWithFeedback(
      context,
      store,
      book,
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
  }

  void _openDetails(BookRecord book) {
    final store = _store;
    if (store == null) return;
    unawaited(
      Navigator.of(context)
          .push(
            MaterialPageRoute<void>(
              builder: (_) => BookDetailScreen(
                store: store,
                bookId: book.id,
                onOpen: _openBook,
                onChanged: () {
                  if (mounted) setState(() {});
                },
              ),
            ),
          )
          .then((_) {
            if (mounted) setState(() {});
          }),
    );
  }

  Future<void> _editMetadata(BookRecord book) async {
    final store = _store;
    if (store == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MetadataEditorScreen(store: store, bookId: book.id),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openSettings() async {
    final store = _store;
    if (store == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(settings: widget.settings, store: store),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openStatistics() async {
    final repository = _store?.repository;
    if (repository == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReadingStatsScreen(repository: repository),
      ),
    );
  }

  Future<void> _manageAuthors() async {
    final store = _store;
    if (store == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => AuthorsDialog(store: store),
    );
    if (mounted) setState(() {});
  }

  Future<void> _manageTags() async {
    final store = _store;
    if (store == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => TagsDialog(store: store),
    );
    if (mounted) setState(() {});
  }

  void _openBook(BookRecord book) {
    final store = _store;
    if (store == null) return;
    final page = switch (book.format) {
      BookFormat.epub => EpubReaderScreen(
        book: book,
        rootDirectory: store.rootDirectory,
        settings: widget.settings,
        repository: store.repository,
        onPosition: (positionJson, progress) =>
            _saveProgress(book, positionJson, progress),
      ),
      BookFormat.pdf => PdfReaderScreen(
        book: book,
        rootDirectory: store.rootDirectory,
        settings: widget.settings,
        repository: store.repository,
        onPosition: (positionJson, progress) =>
            _saveProgress(book, positionJson, progress),
      ),
    };
    unawaited(
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => page))
          .then((_) {
            if (mounted) setState(() {});
          }),
    );
  }

  void _saveProgress(
    BookRecord book,
    Map<String, Object?> positionJson,
    double progress,
  ) {
    final store = _store;
    if (store == null) return;
    final updated = book.copyWith(
      lastOpenedAt: DateTime.now(),
      progress: progress.clamp(0, 1).toDouble(),
      positionJson: positionJson,
    );
    store.replace(updated);
    unawaited(store.save());
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {});
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _statusFilter = null;
      _formatFilter = null;
      _collectionFilter = null;
      _tagFilter = null;
      _authorFilter = null;
    });
  }

  Future<void> _openFilters() async {
    final repository = _store?.repository;
    if (repository == null) return;
    final collections = repository.listCollections();
    final tags = repository.listTags();
    final authors = repository.listAuthors();
    var status = _statusFilter;
    var format = _formatFilter;
    var collectionId = _collectionFilter;
    var tag = _tagFilter;
    var author = _authorFilter;

    final result =
        await showDialog<
          ({
            String? status,
            BookFormat? format,
            String? collectionId,
            String? tag,
            String? author,
          })
        >(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, setDialogState) {
              final theme = Theme.of(context);
              Widget label(String text) => Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 6),
                child: Text(text, style: theme.textTheme.labelLarge),
              );
              return AlertDialog(
                title: const Text(AppStrings.filters),
                content: SizedBox(
                  width: 420,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label(AppStrings.statusFilter),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text(AppStrings.anyOption),
                              selected: status == null,
                              onSelected: (_) =>
                                  setDialogState(() => status = null),
                            ),
                            for (final entry in const [
                              ('unread', AppStrings.statusUnread),
                              ('reading', AppStrings.statusReading),
                              ('finished', AppStrings.statusFinished),
                              ('abandoned', AppStrings.statusAbandoned),
                            ])
                              ChoiceChip(
                                label: Text(entry.$2),
                                selected: status == entry.$1,
                                onSelected: (_) =>
                                    setDialogState(() => status = entry.$1),
                              ),
                          ],
                        ),
                        label(AppStrings.formatFilter),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text(AppStrings.anyOption),
                              selected: format == null,
                              onSelected: (_) =>
                                  setDialogState(() => format = null),
                            ),
                            for (final value in BookFormat.values)
                              ChoiceChip(
                                label: Text(value.label),
                                selected: format == value,
                                onSelected: (_) =>
                                    setDialogState(() => format = value),
                              ),
                          ],
                        ),
                        label(AppStrings.collectionFilter),
                        _filterDropdown(
                          value: collectionId ?? '',
                          options: [
                            ('', AppStrings.anyOption),
                            for (final c in collections) (c.id, c.name),
                          ],
                          onChanged: (value) => setDialogState(
                            () => collectionId = value.isEmpty ? null : value,
                          ),
                        ),
                        label(AppStrings.tagFilter),
                        _filterDropdown(
                          value: tag ?? '',
                          options: [
                            ('', AppStrings.anyOption),
                            for (final t in tags) (t.name, t.name),
                          ],
                          onChanged: (value) => setDialogState(
                            () => tag = value.isEmpty ? null : value,
                          ),
                        ),
                        label(AppStrings.authorFilter),
                        _filterDropdown(
                          value: author ?? '',
                          options: [
                            ('', AppStrings.anyOption),
                            for (final a in authors) (a.name, a.name),
                          ],
                          onChanged: (value) => setDialogState(
                            () => author = value.isEmpty ? null : value,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => setDialogState(() {
                      status = null;
                      format = null;
                      collectionId = null;
                      tag = null;
                      author = null;
                    }),
                    child: const Text(AppStrings.clearAll),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text(AppStrings.cancel),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop((
                      status: status,
                      format: format,
                      collectionId: collectionId,
                      tag: tag,
                      author: author,
                    )),
                    child: const Text(AppStrings.apply),
                  ),
                ],
              );
            },
          ),
        );
    if (result == null) return;
    setState(() {
      _statusFilter = result.status;
      _formatFilter = result.format;
      _collectionFilter = result.collectionId;
      _tagFilter = result.tag;
      _authorFilter = result.author;
    });
  }

  Widget _filterDropdown({
    required String value,
    required List<(String, String)> options,
    required ValueChanged<String> onChanged,
  }) {
    final valid = options.any((option) => option.$1 == value) ? value : '';
    final scheme = Theme.of(context).colorScheme;
    return InputDecorator(
      decoration: const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: valid,
          isExpanded: true,
          dropdownColor: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
          icon: Icon(AppIcons.chevronDown, color: scheme.onSurfaceVariant),
          items: [
            for (final option in options)
              DropdownMenuItem(
                value: option.$1,
                child: Text(option.$2, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (next) => onChanged(next ?? ''),
        ),
      ),
    );
  }

  Future<void> _openSizeDialog() async {
    final isGrid = widget.settings.libraryPrefs.viewMode == 'grid';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final prefs = widget.settings.libraryPrefs;
          final gridValue = prefs.gridColumns.toDouble().clamp(1.0, 8.0);
          final listValue = prefs.listSize.clamp(48.0, 140.0);
          return AlertDialog(
            title: const Text(AppStrings.viewSize),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isGrid ? AppStrings.columnsLabel : AppStrings.listSizeLabel,
                  ),
                  Slider(
                    value: isGrid ? gridValue : listValue,
                    min: isGrid ? 1 : 48,
                    max: isGrid ? 8 : 140,
                    divisions: isGrid ? 7 : 23,
                    label: isGrid
                        ? '${prefs.gridColumns}'
                        : '${prefs.listSize.round()}',
                    onChanged: (next) {
                      if (isGrid) {
                        widget.settings.setLibraryColumns(next.round());
                      } else {
                        widget.settings.setLibraryListSize(next);
                      }
                      setDialogState(() {});
                    },
                  ),
                  Center(
                    child: Text(
                      isGrid
                          ? '${prefs.gridColumns}'
                          : '${prefs.listSize.round()} px',
                    ),
                  ),
                  if (isGrid) ...[
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(AppStrings.coverOnlyLabel),
                      subtitle: const Text(AppStrings.coverOnlyDescription),
                      value: prefs.gridCoverOnly,
                      onChanged: (value) {
                        widget.settings.setLibraryCoverOnly(value);
                        setDialogState(() {});
                      },
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text(AppStrings.close),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    final allBooks = store?.books ?? const <BookRecord>[];
    final canImport = store != null && !_importing;
    final prefs = widget.settings.libraryPrefs;
    final filter = _filter;
    final visible = sortLibraryBooks(
      applyLibraryFilter(allBooks, filter),
      librarySortFromName(prefs.sort),
    );
    final hasLibrary = allBooks.isNotEmpty;
    final isCompact = MediaQuery.sizeOf(context).width < 600;
    final filterCount = [
      _statusFilter != null,
      _formatFilter != null,
      _collectionFilter != null,
      _tagFilter != null,
      _authorFilter != null,
    ].where((value) => value).length;
    final viewModeLabel = prefs.viewMode == 'grid'
        ? AppStrings.listView
        : AppStrings.gridView;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: hasLibrary
            ? Padding(
                padding: const EdgeInsets.only(left: 12),
                child: SizedBox(
                  height: 40,
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: AppStrings.searchLibraryHint,
                      prefixIcon: const Icon(AppIcons.search),
                      suffixIcon: _searchController.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: AppStrings.clearSearch,
                              icon: const Icon(AppIcons.clear),
                              onPressed: _clearSearch,
                            ),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              )
            : null,
        actions: [
          if (_importing)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          if (hasLibrary)
            PopupMenuButton<String>(
              tooltip: AppStrings.sortBy,
              icon: const Icon(AppIcons.sort),
              initialValue: prefs.sort,
              onSelected: widget.settings.setLibrarySort,
              itemBuilder: (context) => [
                for (final option in _sortOptions)
                  PopupMenuItem(
                    value: option.$1,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 22,
                          child: prefs.sort == option.$1
                              ? const Icon(AppIcons.check, size: 18)
                              : null,
                        ),
                        Text(option.$2),
                      ],
                    ),
                  ),
              ],
            ),
          if (hasLibrary && !isCompact) ...[
            IconButton(
              tooltip: AppStrings.filters,
              onPressed: _openFilters,
              icon: Badge(
                isLabelVisible: filterCount > 0,
                label: Text('$filterCount'),
                child: const Icon(AppIcons.filters),
              ),
            ),
            IconButton(
              tooltip: viewModeLabel,
              onPressed: _toggleViewMode,
              icon: Icon(
                prefs.viewMode == 'grid'
                    ? AppIcons.viewList
                    : AppIcons.viewGrid,
              ),
            ),
            IconButton(
              tooltip: AppStrings.viewSize,
              onPressed: _openSizeDialog,
              icon: const Icon(AppIcons.viewSize),
            ),
          ],
          if (store != null)
            PopupMenuButton<String>(
              tooltip: AppStrings.moreOptions,
              icon: Badge(
                isLabelVisible: isCompact && filterCount > 0,
                label: Text('$filterCount'),
                child: const Icon(AppIcons.more),
              ),
              onSelected: (value) {
                if (value == 'filters') _openFilters();
                if (value == 'viewMode') _toggleViewMode();
                if (value == 'viewSize') _openSizeDialog();
                if (value == 'clearFilters') _clearFilters();
                if (value == 'authors') _manageAuthors();
                if (value == 'tags') _manageTags();
                if (value == 'statistics') _openStatistics();
                if (value == 'settings') _openSettings();
              },
              itemBuilder: (context) => [
                if (isCompact && hasLibrary) ...[
                  PopupMenuItem(
                    value: 'filters',
                    child: Text(AppStrings.filters),
                  ),
                  PopupMenuItem(value: 'viewMode', child: Text(viewModeLabel)),
                  const PopupMenuItem(
                    value: 'viewSize',
                    child: Text(AppStrings.viewSize),
                  ),
                ],
                if (filter.isActive)
                  const PopupMenuItem(
                    value: 'clearFilters',
                    child: Text(AppStrings.clearFilters),
                  ),
                const PopupMenuItem(
                  value: 'authors',
                  child: Text(AppStrings.manageAuthors),
                ),
                const PopupMenuItem(
                  value: 'tags',
                  child: Text(AppStrings.manageTags),
                ),
                const PopupMenuItem(
                  value: 'statistics',
                  child: Text(AppStrings.statistics),
                ),
                const PopupMenuItem(
                  value: 'settings',
                  child: Text(AppStrings.settings),
                ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          if (_importing) const LinearProgressIndicator(),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : !hasLibrary
                ? _EmptyLibrary(
                    onAdd: canImport ? _addBooks : null,
                    importing: _importing,
                  )
                : visible.isEmpty
                ? _NoResults(onClear: _clearFilters)
                : prefs.viewMode == 'list'
                ? _BookList(
                    books: visible,
                    rootDirectory: store!.rootDirectory,
                    rowSize: prefs.listSize,
                    onOpen: _openBook,
                    onDetails: _openDetails,
                    onEdit: _editMetadata,
                    onRemove: _removeBook,
                  )
                : _BookGrid(
                    books: visible,
                    rootDirectory: store!.rootDirectory,
                    columns: prefs.gridColumns,
                    coverOnly: prefs.gridCoverOnly,
                    onOpen: _openBook,
                    onDetails: _openDetails,
                    onEdit: _editMetadata,
                    onRemove: _removeBook,
                  ),
          ),
        ],
      ),
      floatingActionButton: allBooks.isEmpty || !canImport
          ? null
          : FloatingActionButton.extended(
              onPressed: _addBooks,
              icon: const Icon(AppIcons.add),
              label: const Text(AppStrings.addBooks),
            ),
    );
  }

  void _toggleViewMode() {
    final viewMode = widget.settings.libraryPrefs.viewMode;
    widget.settings.setLibraryViewMode(viewMode == 'grid' ? 'list' : 'grid');
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({required this.onClear});

  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(AppIcons.searchOff, size: 56, color: theme.colorScheme.outline),
            const SizedBox(height: 12),
            Text(AppStrings.noResultsTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              AppStrings.noResultsBody,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onClear,
              child: const Text(AppStrings.clearFilters),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.onAdd, required this.importing});

  final VoidCallback? onAdd;
  final bool importing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              AppIcons.book,
              size: 64,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              AppStrings.emptyLibraryTitle,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(
                AppStrings.emptyLibraryBody,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onAdd,
              icon: importing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(AppIcons.library),
              label: const Text(AppStrings.addBooks),
            ),
          ],
        ),
      ),
    );
  }
}

class _BookGrid extends StatelessWidget {
  const _BookGrid({
    required this.books,
    required this.rootDirectory,
    required this.columns,
    required this.coverOnly,
    required this.onOpen,
    required this.onDetails,
    required this.onEdit,
    required this.onRemove,
  });

  final List<BookRecord> books;
  final Directory rootDirectory;
  final int columns;
  final bool coverOnly;
  final ValueChanged<BookRecord> onOpen;
  final ValueChanged<BookRecord> onDetails;
  final ValueChanged<BookRecord> onEdit;
  final ValueChanged<BookRecord> onRemove;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final count = columns.clamp(1, 8);
        final actualWidth = (width - 32 - (count - 1) * 16) / count;
        final coverHeight = actualWidth * 1.45;
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: count,
            crossAxisSpacing: 16,
            mainAxisSpacing: coverOnly ? 12 : 20,
            mainAxisExtent: coverHeight + (coverOnly ? 20 : 114),
          ),
          itemCount: books.length,
          itemBuilder: (context, index) {
            final book = books[index];
            return _BookCard(
              book: book,
              rootDirectory: rootDirectory,
              coverOnly: coverOnly,
              onTap: () => onOpen(book),
              onDetails: () => onDetails(book),
              onEdit: () => onEdit(book),
              onRemove: () => onRemove(book),
            );
          },
        );
      },
    );
  }
}

String _authorLabel(BookRecord book) =>
    book.authors.isEmpty ? AppStrings.unknownAuthor : book.displayAuthor;

class _BookList extends StatelessWidget {
  const _BookList({
    required this.books,
    required this.rootDirectory,
    required this.rowSize,
    required this.onOpen,
    required this.onDetails,
    required this.onEdit,
    required this.onRemove,
  });

  final List<BookRecord> books;
  final Directory rootDirectory;
  final double rowSize;
  final ValueChanged<BookRecord> onOpen;
  final ValueChanged<BookRecord> onDetails;
  final ValueChanged<BookRecord> onEdit;
  final ValueChanged<BookRecord> onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final height = rowSize.clamp(48.0, 140.0);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 96),
      itemCount: books.length,
      itemBuilder: (context, index) {
        final book = books[index];
        final coverPath = book.coverRelativePath == null
            ? null
            : p.join(rootDirectory.path, book.coverRelativePath!);
        return SizedBox(
          height: height + 12,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => onOpen(book),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  ClipRRect(
                                            borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                      width: height * 0.68,
                      height: height,
                      child: coverPath != null && File(coverPath).existsSync()
                          ? Image.file(
                              File(coverPath),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const _CoverPlaceholder(),
                            )
                          : const _CoverPlaceholder(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          book.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _authorLabel(book),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (book.progress > 0) ...[
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: book.progress.clamp(0.0, 1.0),
                            minHeight: 3,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusPill(status: book.status),
                  const SizedBox(width: 8),
                  _BookMenu(
                    onDetails: () => onDetails(book),
                    onEdit: () => onEdit(book),
                    onRemove: () => onRemove(book),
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

class _BookMenu extends StatelessWidget {
  const _BookMenu({
    required this.onDetails,
    required this.onEdit,
    required this.onRemove,
  });

  final VoidCallback onDetails;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: AppStrings.bookMenuTooltip,
      icon: const Icon(AppIcons.more, size: 20),
      padding: EdgeInsets.zero,
      onSelected: (value) {
        if (value == 'details') onDetails();
        if (value == 'edit') onEdit();
        if (value == 'remove') onRemove();
      },
      itemBuilder: (context) => _bookMenuEntries(),
    );
  }
}

List<PopupMenuEntry<String>> _bookMenuEntries() => const [
  PopupMenuItem(
    value: 'details',
    child: ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(AppIcons.info),
      title: Text(AppStrings.details),
    ),
  ),
  PopupMenuItem(
    value: 'edit',
    child: ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(AppIcons.edit),
      title: Text(AppStrings.editMetadata),
    ),
  ),
  PopupMenuItem(
    value: 'remove',
    child: ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(AppIcons.delete),
      title: Text(AppStrings.removeBook),
    ),
  ),
];

class _BookCard extends StatelessWidget {
  const _BookCard({
    required this.book,
    required this.rootDirectory,
    required this.coverOnly,
    required this.onTap,
    required this.onDetails,
    required this.onEdit,
    required this.onRemove,
  });

  final BookRecord book;
  final Directory rootDirectory;
  final bool coverOnly;
  final VoidCallback onTap;
  final VoidCallback onDetails;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  Future<void> _showMenu(BuildContext context, Offset globalPosition) async {
    final overlay = Overlay.of(context).context.findRenderObject();
    if (overlay is! RenderBox) return;
    final local = overlay.globalToLocal(globalPosition);
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        local.dx,
        local.dy,
        overlay.size.width - local.dx,
        overlay.size.height - local.dy,
      ),
      items: _bookMenuEntries(),
    );
    if (selected == 'details') onDetails();
    if (selected == 'edit') onEdit();
    if (selected == 'remove') onRemove();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final coverPath = book.coverRelativePath == null
        ? null
        : p.join(rootDirectory.path, book.coverRelativePath!);
    final author = _authorLabel(book);
    final progress = book.progress.clamp(0.0, 1.0);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPressStart: (details) => _showMenu(context, details.globalPosition),
      onSecondaryTapDown: (details) =>
          _showMenu(context, details.globalPosition),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Material(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              elevation: 0,
              child: InkWell(
                onTap: onTap,
                child: coverPath != null && File(coverPath).existsSync()
                    ? Image.file(
                        File(coverPath),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const _CoverPlaceholder(),
                      )
                    : const _CoverPlaceholder(),
              ),
            ),
          ),
          if (coverOnly) ...[
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      progress > 0 ? '${(progress * 100).round()}%' : '0%',
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _StatusPill(status: book.status),
                ],
              ),
            ),
          ],
          if (!coverOnly) ...[
            const SizedBox(height: 8),
            Text(
              book.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: Text(
                    author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _StatusPill(status: book.status),
              ],
            ),
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: progress > 0
                  ? Text(
                      '${(progress * 100).round()}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    )
                  : const SizedBox(height: 12),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 3,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final (label, background, foreground) = switch (status) {
      'reading' => (
        AppStrings.statusReading,
        theme.colorScheme.primaryContainer,
        theme.colorScheme.onPrimaryContainer,
      ),
      'finished' => (
        AppStrings.statusFinished,
        theme.colorScheme.secondaryContainer,
        theme.colorScheme.onSecondaryContainer,
      ),
      'abandoned' => (
        AppStrings.statusAbandoned,
        theme.colorScheme.errorContainer,
        theme.colorScheme.onErrorContainer,
      ),
      _ => (
        AppStrings.statusUnread,
        theme.colorScheme.surfaceContainerHighest,
        theme.colorScheme.onSurfaceVariant,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _CoverPlaceholder extends StatelessWidget {
  const _CoverPlaceholder();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.colorScheme.surfaceContainerHighest,
            theme.colorScheme.surfaceContainer,
          ],
        ),
      ),
      child: Center(
        child: Icon(
          AppIcons.book,
          size: 40,
          color: theme.colorScheme.outline,
        ),
      ),
    );
  }
}
