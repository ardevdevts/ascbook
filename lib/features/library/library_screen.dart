import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../l10n/strings.dart';
import '../about/about_screen.dart';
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

const List<(String, String, IconData)> _statusOptions = [
  ('unread', AppStrings.statusUnread, AppIcons.statusUnread),
  ('reading', AppStrings.statusReading, AppIcons.statusReading),
  ('finished', AppStrings.statusFinished, AppIcons.statusFinished),
  ('abandoned', AppStrings.statusAbandoned, AppIcons.statusAbandoned),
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

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _searchExpanded = false;
  int _tabIndex = 0;
  final TextEditingController _sidebarSearchController =
      TextEditingController();
  final FocusNode _sidebarSearchFocusNode = FocusNode();
  final Set<String> _expandedSections = {};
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
    _searchFocusNode.addListener(_handleSearchFocusChange);
    unawaited(_load());
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.removeListener(_handleSearchFocusChange);
    _searchFocusNode.dispose();
    _sidebarSearchController.dispose();
    _sidebarSearchFocusNode.dispose();
    super.dispose();
  }

  void _handleSearchFocusChange() {
    if (_searchFocusNode.hasFocus ||
        _searchController.text.isNotEmpty ||
        !_searchExpanded) {
      return;
    }
    setState(() => _searchExpanded = false);
  }

  void _expandSearch() {
    setState(() {
      _tabIndex = 0;
      _searchExpanded = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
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

  Future<void> _openAbout() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const AboutScreen()));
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

  Future<void> _manageCollections() async {
    final store = _store;
    if (store == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => CollectionsDialog(store: store),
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
    setState(() {
      if (!_searchFocusNode.hasFocus) _searchExpanded = false;
    });
  }

  void _clearFilters() {
    _searchController.clear();
    _searchFocusNode.unfocus();
    setState(() {
      _searchExpanded = false;
      _statusFilter = null;
      _formatFilter = null;
      _collectionFilter = null;
      _tagFilter = null;
      _authorFilter = null;
    });
  }

  void _selectScope({
    String? status,
    BookFormat? format,
    String? collectionId,
    String? tag,
    String? author,
  }) {
    setState(() {
      _statusFilter = status;
      _formatFilter = format;
      _collectionFilter = collectionId;
      _tagFilter = tag;
      _authorFilter = author;
    });
  }

  void _clearScope() => _selectScope();

  void _toggleSection(String id) {
    setState(() {
      if (!_expandedSections.remove(id)) _expandedSections.add(id);
    });
  }

  bool get _hasScope =>
      _statusFilter != null ||
      _formatFilter != null ||
      _collectionFilter != null ||
      _tagFilter != null ||
      _authorFilter != null;

  String? _scopeLabel() {
    if (_statusFilter != null) {
      return _statusOptions
          .firstWhere(
            (option) => option.$1 == _statusFilter,
            orElse: () => _statusOptions.first,
          )
          .$2;
    }
    if (_formatFilter != null) return _formatFilter!.label;
    final repository = _store?.repository;
    if (_collectionFilter != null) {
      final name = repository
          ?.listCollections()
          .where((c) => c.id == _collectionFilter)
          .map((c) => c.name)
          .followedBy([AppStrings.collectionFilter])
          .first;
      return name;
    }
    if (_tagFilter != null) return _tagFilter;
    if (_authorFilter != null) return _authorFilter;
    return null;
  }

  Widget _sidebar(BuildContext context, {required bool inDrawer}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final allBooks = _store?.books ?? const <BookRecord>[];
    final repository = _store?.repository;
    final collections = repository?.listCollections() ?? const [];
    final tags = repository?.listTags() ?? const [];
    final authors = repository?.listAuthors() ?? const [];
    int countFor(LibraryFilter filter) =>
        applyLibraryFilter(allBooks, filter).length;

    void select(VoidCallback change) {
      change();
      if (inDrawer) Navigator.of(context).pop();
    }

    final headerStyle = theme.textTheme.labelMedium?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    );

    Widget sectionHeader(String label) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
      child: Text(label, style: headerStyle),
    );

    Widget collapsibleHeader(String id, String label) {
      final expanded = _expandedSections.contains(id);
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _toggleSection(id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 8, 4),
          child: Row(
            children: [
              Expanded(child: Text(label, style: headerStyle)),
              Icon(
                expanded ? AppIcons.chevronDown : AppIcons.chevronRight,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      );
    }

    Widget row({
      required IconData icon,
      required String label,
      int? count,
      bool selected = false,
      required VoidCallback onTap,
    }) {
      return ListTile(
        dense: true,
        leading: Icon(icon, size: 20),
        title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: count == null
            ? null
            : Text(
                '$count',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
                ),
              ),
        selected: selected,
        onTap: onTap,
      );
    }

    void run(VoidCallback action) {
      if (inDrawer) Navigator.of(context).pop();
      action();
    }

    final query = _sidebarSearchController.text.trim().toLowerCase();
    final searching = query.isNotEmpty;
    bool matches(String label) =>
        !searching || label.toLowerCase().contains(query);
    final visibleStatus = _statusOptions
        .where((option) => matches(option.$2))
        .toList();
    final visibleFormats = BookFormat.values
        .where((format) => matches(format.label))
        .toList();
    final visibleCollections = collections
        .where((collection) => matches(collection.name))
        .toList();
    final visibleTags = tags.where((tag) => matches(tag.name)).toList();
    final visibleAuthors = authors
        .where((author) => matches(author.name))
        .toList();
    final showStatistics = matches(AppStrings.statistics);
    final showAuthors = matches(AppStrings.manageAuthors);
    final showTags = matches(AppStrings.manageTags);
    final showCollections = matches(AppStrings.manageCollections);
    final showSettings = matches(AppStrings.settings);
    final showAbout = matches(AppStrings.about);
    final showMore =
        showStatistics ||
        showAuthors ||
        showTags ||
        showCollections ||
        showSettings ||
        showAbout;
    final showAllBooks = matches(AppStrings.allBooks);
    final noMatches =
        searching &&
        visibleStatus.isEmpty &&
        visibleFormats.isEmpty &&
        visibleCollections.isEmpty &&
        visibleTags.isEmpty &&
        visibleAuthors.isEmpty &&
        !showMore &&
        !showAllBooks;

    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
          child: TextField(
            controller: _sidebarSearchController,
            focusNode: _sidebarSearchFocusNode,
            onTapOutside: (_) => _sidebarSearchFocusNode.unfocus(),
            decoration: InputDecoration(
              hintText: AppStrings.searchSidebar,
              prefixIcon: const Icon(AppIcons.search, size: 18),
              suffixIcon: _sidebarSearchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: AppStrings.clearSearch,
                      icon: const Icon(AppIcons.clear, size: 16),
                      onPressed: () {
                        _sidebarSearchController.clear();
                        setState(() {});
                      },
                    ),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        if (noMatches)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                AppStrings.sidebarNoResults,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        if (showMore) ...[
          sectionHeader(AppStrings.moreSection),
          if (showStatistics)
            row(
              icon: AppIcons.graph,
              label: AppStrings.statistics,
              onTap: () => run(_openStatistics),
            ),
          if (showAuthors)
            row(
              icon: AppIcons.authors,
              label: AppStrings.manageAuthors,
              onTap: () => run(_manageAuthors),
            ),
          if (showTags)
            row(
              icon: AppIcons.tags,
              label: AppStrings.manageTags,
              onTap: () => run(_manageTags),
            ),
          if (showCollections)
            row(
              icon: AppIcons.collections,
              label: AppStrings.manageCollections,
              onTap: () => run(_manageCollections),
            ),
          if (showSettings)
            row(
              icon: AppIcons.tune,
              label: AppStrings.settings,
              onTap: () => run(_openSettings),
            ),
          if (showAbout)
            row(
              icon: AppIcons.info,
              label: AppStrings.about,
              onTap: () => run(_openAbout),
            ),
        ],
        if (showAllBooks) ...[
          sectionHeader(AppStrings.libraryTitle),
          row(
            icon: AppIcons.library,
            label: AppStrings.allBooks,
            count: allBooks.length,
            selected: !_hasScope,
            onTap: () => select(_clearScope),
          ),
        ],
        if (visibleStatus.isNotEmpty) ...[
          if (searching)
            sectionHeader(AppStrings.statusFilter)
          else
            collapsibleHeader('status', AppStrings.statusFilter),
          if (searching || _expandedSections.contains('status'))
            for (final option in visibleStatus)
              row(
                icon: option.$3,
                label: option.$2,
                count: countFor(LibraryFilter(status: option.$1)),
                selected: _statusFilter == option.$1,
                onTap: () => select(() => _selectScope(status: option.$1)),
              ),
        ],
        if (visibleFormats.isNotEmpty) ...[
          if (searching)
            sectionHeader(AppStrings.formatFilter)
          else
            collapsibleHeader('format', AppStrings.formatFilter),
          if (searching || _expandedSections.contains('format'))
            for (final format in visibleFormats)
              row(
                icon: format == BookFormat.epub
                    ? AppIcons.formatEpub
                    : AppIcons.formatPdf,
                label: format.label,
                count: countFor(LibraryFilter(format: format)),
                selected: _formatFilter == format,
                onTap: () => select(() => _selectScope(format: format)),
              ),
        ],
        if (visibleCollections.isNotEmpty) ...[
          if (searching)
            sectionHeader(AppStrings.collectionsSection)
          else
            collapsibleHeader('collections', AppStrings.collectionsSection),
          if (searching || _expandedSections.contains('collections'))
            for (final collection in visibleCollections)
              row(
                icon: AppIcons.collections,
                label: collection.name,
                count: countFor(LibraryFilter(collectionId: collection.id)),
                selected: _collectionFilter == collection.id,
                onTap: () =>
                    select(() => _selectScope(collectionId: collection.id)),
              ),
        ],
        if (visibleTags.isNotEmpty) ...[
          if (searching)
            sectionHeader(AppStrings.tagsSection)
          else
            collapsibleHeader('tags', AppStrings.tagsSection),
          if (searching || _expandedSections.contains('tags'))
            for (final tag in visibleTags)
              row(
                icon: AppIcons.tags,
                label: tag.name,
                count: countFor(LibraryFilter(tag: tag.name)),
                selected: _tagFilter == tag.name,
                onTap: () => select(() => _selectScope(tag: tag.name)),
              ),
        ],
        if (visibleAuthors.isNotEmpty) ...[
          if (searching)
            sectionHeader(AppStrings.authorsSection)
          else
            collapsibleHeader('authors', AppStrings.authorsSection),
          if (searching || _expandedSections.contains('authors'))
            for (final author in visibleAuthors)
              row(
                icon: AppIcons.authors,
                label: author.name,
                count: countFor(LibraryFilter(author: author.name)),
                selected: _authorFilter == author.name,
                onTap: () => select(() => _selectScope(author: author.name)),
              ),
        ],
      ],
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

  Future<void> _openDisplaySheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final prefs = widget.settings.libraryPrefs;
            final isGrid = prefs.viewMode == 'grid';
            final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.7,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 36,
                            height: 4,
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.outlineVariant,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        Text(
                          AppStrings.displayControls,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                AppStrings.sortBy,
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                            ),
                            DropdownButton<String>(
                              value: prefs.sort,
                              items: _sortOptions
                                  .map(
                                    (option) => DropdownMenuItem<String>(
                                      value: option.$1,
                                      child: Text(option.$2),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (value) {
                                if (value == null) return;
                                widget.settings.setLibrarySort(value);
                                setSheetState(() {});
                              },
                            ),
                          ],
                        ),
                        const Divider(height: 24),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                          ),
                          leading: Icon(
                            isGrid ? AppIcons.viewList : AppIcons.viewGrid,
                          ),
                          title: Text(
                            isGrid ? AppStrings.listView : AppStrings.gridView,
                          ),
                          onTap: () {
                            _toggleViewMode();
                            setSheetState(() {});
                          },
                        ),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                          ),
                          leading: const Icon(AppIcons.viewSize),
                          title: Text(AppStrings.viewSize),
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            _openSizeDialog();
                          },
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final allBooks = store?.books ?? const <BookRecord>[];
    final canImport = store != null && !_importing;
    final prefs = widget.settings.libraryPrefs;
    final filter = _filter;
    final visible = sortLibraryBooks(
      applyLibraryFilter(allBooks, filter),
      librarySortFromName(prefs.sort),
    );
    final hasLibrary = allBooks.isNotEmpty;
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 900;
    final showSidebar = hasLibrary;
    final scopeLabel = _scopeLabel();
    final searchActive =
        _searchExpanded || _searchController.text.isNotEmpty;
    final showSearchField = hasLibrary && searchActive;

    return Scaffold(
      key: _scaffoldKey,
      drawer: showSidebar && !isWide
          ? Drawer(
              width: 300,
              backgroundColor: scheme.surface,
              child: SafeArea(child: _sidebar(context, inDrawer: true)),
            )
          : null,
      appBar: _tabIndex == 1
          ? null
          : AppBar(
              automaticallyImplyLeading: false,
              leading: showSidebar && !isWide
                  ? IconButton(
                      tooltip: AppStrings.openSidebar,
                      icon: const Icon(AppIcons.sidebar),
                      onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                    )
                  : null,
              leadingWidth: 40,
              titleSpacing: 0,
              title: showSearchField
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: SizedBox(
                        height: 40,
                        child: TextField(
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          onTapOutside: (_) => _searchFocusNode.unfocus(),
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
                  : const Text(AppStrings.appTitle),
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
                  IconButton(
                    tooltip: AppStrings.displayControls,
                    icon: const Icon(AppIcons.tune),
                    onPressed: _openDisplaySheet,
                  ),
              ],
            ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => _searchFocusNode.unfocus(),
        child: Row(
        children: [
          if (isWide && showSidebar && _tabIndex != 1) ...[
            SizedBox(width: 280, child: _sidebar(context, inDrawer: false)),
            VerticalDivider(
              width: 1,
              thickness: 0.6,
              color: scheme.outlineVariant,
            ),
          ],
          Expanded(
            child: _tabIndex == 1
                ? (store?.repository != null
                    ? ReadingStatsScreen(repository: store!.repository!)
                    : const Center(child: CircularProgressIndicator()))
                : Column(
                    children: [
                      if (_importing) const LinearProgressIndicator(),
                      if (hasLibrary) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
                          child: Row(
                            children: [
                              Expanded(
                                child: scopeLabel == null
                                    ? const SizedBox.shrink()
                                    : Text(
                                        scopeLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                              ),
                              if (scopeLabel != null)
                                TextButton(
                                  onPressed: _clearScope,
                                  child: const Text(AppStrings.clear),
                                ),
                            ],
                          ),
                        ),
                      ],
                      Expanded(
                        child: _loading
                            ? const _LibraryLoading()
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
                                onMenu: _showBookMenu,
                              )
                            : _BookGrid(
                                books: visible,
                                rootDirectory: store!.rootDirectory,
                                columns: prefs.gridColumns,
                                coverOnly: prefs.gridCoverOnly,
                                onOpen: _openBook,
                                onMenu: _showBookMenu,
                              ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
      ),
      floatingActionButton: _tabIndex != 1 && _store != null
          ? FloatingActionButton(
              tooltip: AppStrings.addBooksTooltip,
              onPressed: canImport ? _addBooks : null,
              shape: const StadiumBorder(),
              child: _importing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(AppIcons.add),
            )
          : null,
      extendBody: true,
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(28),
          color: scheme.surfaceContainerHigh,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: BottomNavigationBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              type: BottomNavigationBarType.fixed,
              currentIndex: _tabIndex,
              onTap: (index) {
                if (index == 2) {
                  _expandSearch();
                  return;
                }
                setState(() => _tabIndex = index);
              },
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(AppIcons.library),
                  label: AppStrings.libraryTitle,
                ),
                BottomNavigationBarItem(
                  icon: Icon(AppIcons.graph),
                  label: AppStrings.statistics,
                ),
                BottomNavigationBarItem(
                  icon: Icon(AppIcons.search),
                  label: AppStrings.searchTab,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showBookMenu(
    BuildContext context,
    Offset globalPosition,
    BookRecord book,
  ) async {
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
    if (!mounted || selected == null) return;
    await _runBookAction(selected, book);
  }

  Future<void> _runBookAction(String action, BookRecord book) async {
    final store = _store;
    if (store == null) return;
    switch (action) {
      case 'details':
        _openDetails(book);
      case 'edit':
        await _editMetadata(book);
      case 'status':
        final next = await showBookStatusDialog(context, book.status);
        if (next == null || next == book.status || !mounted) return;
        store.repository?.setReadingStatus(book.id, next);
        store.reload();
        if (mounted) setState(() {});
      case 'collection':
        final changed = await showBookCollectionsDialog(
          context,
          store,
          book.id,
        );
        if (!changed || !mounted) return;
        store.reload();
        setState(() {});
      case 'tag':
        final changed = await showBookTagsDialog(context, store, book);
        if (!changed || !mounted) return;
        store.reload();
        setState(() {});
      case 'author':
        final changed = await showBookAuthorsDialog(context, store, book);
        if (!changed || !mounted) return;
        store.reload();
        setState(() {});
      case 'remove':
        await _removeBook(book);
    }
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
            Icon(
              AppIcons.searchOff,
              size: 56,
              color: theme.colorScheme.outline,
            ),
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
            Icon(AppIcons.book, size: 64, color: theme.colorScheme.outline),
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
    required this.onMenu,
  });

  final List<BookRecord> books;
  final Directory rootDirectory;
  final int columns;
  final bool coverOnly;
  final ValueChanged<BookRecord> onOpen;
  final Future<void> Function(BuildContext, Offset, BookRecord) onMenu;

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
              onMenu: onMenu,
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
    required this.onMenu,
  });

  final List<BookRecord> books;
  final Directory rootDirectory;
  final double rowSize;
  final ValueChanged<BookRecord> onOpen;
  final Future<void> Function(BuildContext, Offset, BookRecord) onMenu;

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
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPressStart: (details) =>
                onMenu(context, details.globalPosition, book),
            onSecondaryTapDown: (details) =>
                onMenu(context, details.globalPosition, book),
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
                  ],
                ),
              ),
            ),
          ),
        );
      },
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
    value: 'status',
    child: ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(AppIcons.checkCircle),
      title: Text(AppStrings.changeStatus),
    ),
  ),
  PopupMenuItem(
    value: 'collection',
    child: ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(AppIcons.collections),
      title: Text(AppStrings.addToCollection),
    ),
  ),
  PopupMenuItem(
    value: 'tag',
    child: ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(AppIcons.tags),
      title: Text(AppStrings.addTagAction),
    ),
  ),
  PopupMenuItem(
    value: 'author',
    child: ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(AppIcons.authors),
      title: Text(AppStrings.addAuthorAction),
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
    required this.onMenu,
  });

  final BookRecord book;
  final Directory rootDirectory;
  final bool coverOnly;
  final VoidCallback onTap;
  final Future<void> Function(BuildContext, Offset, BookRecord) onMenu;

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
      onLongPressStart: (details) =>
          onMenu(context, details.globalPosition, book),
      onSecondaryTapDown: (details) =>
          onMenu(context, details.globalPosition, book),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SizedBox(
              width: double.infinity,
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
                          width: double.infinity,
                          height: double.infinity,
                          alignment: Alignment.center,
                          errorBuilder: (_, _, _) => const _CoverPlaceholder(),
                        )
                      : const _CoverPlaceholder(),
                ),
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
    final isDark = theme.brightness == Brightness.dark;

    // Status colors are semantic and stay fixed regardless of dynamic color.
    final (label, background, foreground) = switch (status) {
      'reading' => (
        AppStrings.statusReading,
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDCE6F5),
        isDark ? const Color(0xFFAFC6E8) : const Color(0xFF1E3A5F),
      ),
      'finished' => (
        AppStrings.statusFinished,
        isDark ? const Color(0xFF1E3F2A) : const Color(0xFFDCEFD9),
        isDark ? const Color(0xFFA8D5A2) : const Color(0xFF1E3F2A),
      ),
      'abandoned' => (
        AppStrings.statusAbandoned,
        isDark ? const Color(0xFF4A1F1F) : const Color(0xFFF5DADA),
        isDark ? const Color(0xFFE8A6A6) : const Color(0xFF4A1F1F),
      ),
      _ => (
        AppStrings.statusUnread,
        isDark ? const Color(0xFF3A3A3C) : const Color(0xFFE5E5EA),
        isDark ? const Color(0xFF98989F) : const Color(0xFF6D6D72),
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

class _LibraryLoading extends StatelessWidget {
  const _LibraryLoading();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Center(
      child: Semantics(
        liveRegion: true,
        label: AppStrings.loadingLibrary,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(
                dimension: 88,
                child: Icon(
                  AppIcons.book,
                  size: 40,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              AppStrings.appTitle,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppStrings.loadingLibrary,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            const SizedBox(
              width: 136,
              child: LinearProgressIndicator(minHeight: 4),
            ),
          ],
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
        child: Icon(AppIcons.book, size: 40, color: theme.colorScheme.outline),
      ),
    );
  }
}
