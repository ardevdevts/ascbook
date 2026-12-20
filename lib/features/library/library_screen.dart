import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/app_icons.dart';
import '../../core/app_status_colors.dart';
import '../../core/app_surfaces.dart';
import '../../core/external_imports.dart';
import '../../l10n/strings.dart';
import '../about/about_screen.dart';
import '../reader/epub_reader_screen.dart';
import '../reader/pdf_reader_screen.dart';
import '../reader/text_reader_screen.dart';
import '../settings/app_settings.dart';
import '../settings/settings_screen.dart';
import '../stats/reading_stats_screen.dart';
import 'book_actions.dart';
import 'book_detail_screen.dart';
import 'book_importer.dart';
import 'book_record.dart';
import 'external_document.dart';
import 'library_filter.dart';
import 'library_location.dart';
import 'library_store.dart';
import 'management_dialogs.dart';
import 'metadata_editor_screen.dart';
import 'pdf_password_dialog.dart';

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
  bool _fabMenuOpen = false;
  int _importTotal = 0;
  int _importDone = 0;
  StreamSubscription<ExternalImportRequest>? _externalImportsSub;
  final List<ExternalImportRequest> _queuedExternalImports = [];

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  int _tabIndex = 0;
  bool _chromeVisible = true;
  double _lastScrollOffset = 0;
  final ScrollController _libraryScrollController = ScrollController();
  final TextEditingController _sidebarFilterController =
      TextEditingController();
  final FocusNode _sidebarFilterFocusNode = FocusNode();
  final Set<String> _expandedSections = {
    'status',
    'format',
    'collections',
    'tags',
    'authors',
  };
  String? _statusFilter;
  BookFormat? _formatFilter;
  String? _collectionFilter;
  String? _tagFilter;
  String? _authorFilter;

  LibraryFilter get _filter => LibraryFilter(
    status: _statusFilter,
    format: _formatFilter,
    collectionId: _collectionFilter,
    tag: _tagFilter,
    author: _authorFilter,
  );

  /// Lowercase search haystack per book id, computed once per book instance
  /// so every keystroke/filter change reuses it instead of rebuilding strings.
  final Map<String, String> _bookHaystacks = {};
  List<BookRecord>? _haystackSource;

  void _refreshHaystacks(List<BookRecord> books) {
    if (identical(_haystackSource, books)) return;
    _haystackSource = books;
    final currentIds = books.map((book) => book.id).toSet();
    _bookHaystacks.removeWhere((id, _) => !currentIds.contains(id));
    for (final book in books) {
      _bookHaystacks.putIfAbsent(book.id, () => bookSearchHaystack(book));
    }
  }

  @override
  void initState() {
    super.initState();
    _libraryScrollController.addListener(_onLibraryScroll);
    _externalImportsSub = ExternalImports.requests.listen(
      _onExternalImportRequest,
    );
    unawaited(ExternalImports.init());
    unawaited(_load());
  }

  @override
  void dispose() {
    _externalImportsSub?.cancel();
    _libraryScrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _sidebarFilterController.dispose();
    _sidebarFilterFocusNode.dispose();
    super.dispose();
  }

  void _onLibraryScroll() {
    if (!_libraryScrollController.hasClients) return;
    final offset = _libraryScrollController.offset;
    final delta = offset - _lastScrollOffset;
    _lastScrollOffset = offset;
    if (offset <= 0) {
      if (!_chromeVisible) setState(() => _chromeVisible = true);
      return;
    }
    if (delta > 2 && _chromeVisible) {
      setState(() => _chromeVisible = false);
    } else if (delta < -2 && !_chromeVisible) {
      setState(() => _chromeVisible = true);
    }
  }

  Future<void> _load() async {
    try {
      final root = await LibraryLocation.resolveRoot();
      final store = LibraryStore(root);
      await store.load();
      await widget.settings.load(store.repository!);
      if (!mounted) return;
      setState(() {
        _store = store;
        _loading = false;
      });
      _drainExternalImports();
      if (isDesktopPlatform && !await LibraryLocation.hasSavedPath()) {
        if (!mounted) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_askFirstRunLocation());
        });
      }
    } on Object {
      // No documents directory (e.g. in a widget test): show an empty library.
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _askFirstRunLocation() async {
    final store = _store;
    if (store == null || !mounted) return;
    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.libraryLocationTitle),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(AppStrings.firstRunLocationBody),
              const SizedBox(height: 8),
              Text(
                store.rootDirectory.path,
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('default'),
            child: const Text(AppStrings.keepDefault),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('choose'),
            child: const Text(AppStrings.chooseFolder),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'default') {
      await LibraryLocation.savePath(store.rootDirectory.path);
      return;
    }
    final folderUri = await FilePicker.pickDirectory();
    if (folderUri == null || !mounted) return;
    final String path;
    try {
      path = folderUri.toFilePath();
    } on UnsupportedError {
      return;
    }
    try {
      await store.switchTo(Directory(path));
      await widget.settings.load(store.repository!);
      if (mounted) setState(() {});
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(AppStrings.libraryLocationFailed)),
        );
      }
    }
  }

  void _onExternalImportRequest(ExternalImportRequest request) {
    _queuedExternalImports.add(request);
    _drainExternalImports();
  }

  void _drainExternalImports() {
    if (_store == null || _loading || _queuedExternalImports.isEmpty) return;
    if (_importing) return;
    final request = _queuedExternalImports.removeAt(0);
    final work = request.openFirst
        ? _openExternalPaths(request.paths)
        : _importPaths(request.paths);
    unawaited(work.whenComplete(_drainExternalImports));
  }

  Future<void> _addBooks() async {
    final store = _store;
    if (store == null || _importing) return;
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: supportedBookExtensions,
    );
    if (files.isEmpty || !mounted) return;
    await _importPaths([
      for (final file in files)
        if (file.path != null) file.path!,
    ]);
  }

  Future<void> _addFolder() async {
    final store = _store;
    if (store == null || _importing) return;
    final folderUri = await FilePicker.pickDirectory();
    if (folderUri == null || !mounted) return;
    final String folder;
    try {
      folder = folderUri.toFilePath();
    } on UnsupportedError {
      return;
    }
    final files = await findSupportedBookFiles(folder);
    if (!mounted) return;
    if (files.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.importFolderEmpty)),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.importFolderTitle),
        content: Text(AppStrings.importFolderConfirm(files.length)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(AppStrings.import),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _importPaths(files);
  }

  Future<void> _importPaths(List<String> paths) async {
    final store = _store;
    if (store == null || _importing || paths.isEmpty) return;

    setState(() {
      _importing = true;
      _importTotal = paths.length;
      _importDone = 0;
    });
    final importer = BookImporter(store);
    final messages = <String>[];
    var added = 0;
    for (final path in paths) {
      var outcome = await importer.importFile(path);
      while (outcome.requiresPassword || outcome.wrongPassword) {
        if (!mounted) return;
        final password = await showPdfPasswordDialog(
          context,
          errorText: outcome.wrongPassword
              ? AppStrings.pdfPasswordIncorrect
              : null,
        );
        if (password == null) break;
        outcome = await importer.importFile(path, password: password);
      }
      final book = outcome.book;
      if (book != null) {
        store.add(book, probed: outcome.probed);
        added++;
      } else if (outcome.isDuplicate) {
        messages.add(AppStrings.duplicateBook);
      } else if (outcome.requiresPassword || outcome.wrongPassword) {
        messages.add(AppStrings.passwordProtectedPdf);
      } else if (outcome.errorMessage != null) {
        messages.add(outcome.errorMessage!);
      }
      if (!mounted) return;
      setState(() => _importDone++);
    }
    await store.save();
    if (!mounted) return;
    setState(() {
      _importing = false;
      _importTotal = 0;
      _importDone = 0;
    });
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

  Future<void> _openBook(BookRecord book, {bool external = false}) async {
    final store = _store;
    if (store == null) return;
    final root = store.rootDirectory;
    final repository = external ? null : store.repository;
    void onPosition(Map<String, Object?> positionJson, double progress) {
      if (!external) _saveProgress(book, positionJson, progress);
    }

    final page = switch (book.format) {
      BookFormat.epub => EpubReaderScreen(
        book: book,
        rootDirectory: root,
        settings: widget.settings,
        repository: repository,
        onPosition: onPosition,
      ),
      BookFormat.pdf => PdfReaderScreen(
        book: book,
        rootDirectory: root,
        settings: widget.settings,
        repository: repository,
        onPosition: onPosition,
      ),
      BookFormat.text => TextReaderScreen(
        book: book,
        rootDirectory: root,
        settings: widget.settings,
        repository: repository,
        onPosition: onPosition,
      ),
    };
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) setState(() {});
  }

  /// Opens files handed over by the OS directly, without adding them to the
  /// library. Multiple files open one after another, each after the previous
  /// reader is closed.
  Future<void> _openExternalPaths(List<String> paths) async {
    for (final path in paths) {
      final record = await externalDocumentRecord(path);
      if (record == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(AppStrings.externalOpenUnsupported)),
        );
        continue;
      }
      if (!mounted) return;
      await _openBook(record, external: true);
    }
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

  void _openBookById(String bookId) {
    final books = _store?.books ?? const <BookRecord>[];
    final index = books.indexWhere((book) => book.id == bookId);
    if (index >= 0) _openBook(books[index]);
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {});
  }

  void _clearFilters() {
    _searchFocusNode.unfocus();
    setState(() {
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
    final statusCounts = <String, int>{};
    final formatCounts = <BookFormat, int>{};
    final collectionCounts = <String, int>{};
    final tagCounts = <String, int>{};
    final authorCounts = <String, int>{};
    for (final book in allBooks) {
      statusCounts.update(book.status, (v) => v + 1, ifAbsent: () => 1);
      formatCounts.update(book.format, (v) => v + 1, ifAbsent: () => 1);
      for (final id in book.collectionIds.toSet()) {
        collectionCounts.update(id, (v) => v + 1, ifAbsent: () => 1);
      }
      for (final tag in {for (final tag in book.tags) tag.toLowerCase()}) {
        tagCounts.update(tag, (v) => v + 1, ifAbsent: () => 1);
      }
      for (final author in {
        for (final author in book.authors) author.toLowerCase(),
      }) {
        authorCounts.update(author, (v) => v + 1, ifAbsent: () => 1);
      }
    }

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
        selected: false,
        tileColor: selected ? scheme.primary.withValues(alpha: 0.15) : null,
        leading: Icon(
          icon,
          size: 20,
          color: selected ? scheme.primary : scheme.onSurfaceVariant,
        ),
        title: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelMedium?.copyWith(
            color: selected ? scheme.primary : scheme.onSurface,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        trailing: count == null
            ? null
            : Text(
                '$count',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: selected
                      ? scheme.primary
                      : scheme.onSurface.withValues(alpha: 0.40),
                ),
              ),
        onTap: onTap,
      );
    }

    final query = _sidebarFilterController.text.trim().toLowerCase();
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
    final showAllBooks = matches(AppStrings.allBooks);
    final noMatches =
        searching &&
        visibleStatus.isEmpty &&
        visibleFormats.isEmpty &&
        visibleCollections.isEmpty &&
        visibleTags.isEmpty &&
        visibleAuthors.isEmpty &&
        !showAllBooks;

    final items = <Widget Function()>[
      () => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
        child: TextField(
          controller: _sidebarFilterController,
          focusNode: _sidebarFilterFocusNode,
          onTapOutside: (_) => _sidebarFilterFocusNode.unfocus(),
          decoration: InputDecoration(
            hintText: AppStrings.filterSidebar,
            prefixIcon: const Icon(AppIcons.search, size: 18),
            suffixIcon: _sidebarFilterController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: AppStrings.clearSearch,
                    icon: const Icon(AppIcons.clear, size: 16),
                    onPressed: () {
                      _sidebarFilterController.clear();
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
        () => Padding(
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
      if (showAllBooks) ...[
        () => sectionHeader(AppStrings.libraryTitle),
        () => row(
          icon: AppIcons.library,
          label: AppStrings.allBooks,
          count: allBooks.length,
          selected: !_hasScope,
          onTap: () => select(_clearScope),
        ),
      ],
      if (visibleStatus.isNotEmpty) ...[
        () => searching
            ? sectionHeader(AppStrings.statusFilter)
            : collapsibleHeader('status', AppStrings.statusFilter),
        if (searching || _expandedSections.contains('status'))
          for (final option in visibleStatus)
            () => row(
              icon: option.$3,
              label: option.$2,
              count: statusCounts[option.$1] ?? 0,
              selected: _statusFilter == option.$1,
              onTap: () => select(() => _selectScope(status: option.$1)),
            ),
      ],
      if (visibleFormats.isNotEmpty) ...[
        () => searching
            ? sectionHeader(AppStrings.formatFilter)
            : collapsibleHeader('format', AppStrings.formatFilter),
        if (searching || _expandedSections.contains('format'))
          for (final format in visibleFormats)
            () => row(
              icon: switch (format) {
                BookFormat.epub => AppIcons.formatEpub,
                BookFormat.pdf => AppIcons.formatPdf,
                BookFormat.text => AppIcons.formatText,
              },
              label: format.label,
              count: formatCounts[format] ?? 0,
              selected: _formatFilter == format,
              onTap: () => select(() => _selectScope(format: format)),
            ),
      ],
      if (visibleCollections.isNotEmpty) ...[
        () => searching
            ? sectionHeader(AppStrings.collectionsSection)
            : collapsibleHeader('collections', AppStrings.collectionsSection),
        if (searching || _expandedSections.contains('collections'))
          for (final collection in visibleCollections)
            () => row(
              icon: AppIcons.collections,
              label: collection.name,
              count: collectionCounts[collection.id] ?? 0,
              selected: _collectionFilter == collection.id,
              onTap: () =>
                  select(() => _selectScope(collectionId: collection.id)),
            ),
      ],
      if (visibleTags.isNotEmpty) ...[
        () => searching
            ? sectionHeader(AppStrings.tagsSection)
            : collapsibleHeader('tags', AppStrings.tagsSection),
        if (searching || _expandedSections.contains('tags'))
          for (final tag in visibleTags)
            () => row(
              icon: AppIcons.tags,
              label: tag.name,
              count: tagCounts[tag.name.toLowerCase()] ?? 0,
              selected: _tagFilter == tag.name,
              onTap: () => select(() => _selectScope(tag: tag.name)),
            ),
      ],
      if (visibleAuthors.isNotEmpty) ...[
        () => searching
            ? sectionHeader(AppStrings.authorsSection)
            : collapsibleHeader('authors', AppStrings.authorsSection),
        if (searching || _expandedSections.contains('authors'))
          for (final author in visibleAuthors)
            () => row(
              icon: AppIcons.authors,
              label: author.name,
              count: authorCounts[author.name.toLowerCase()] ?? 0,
              selected: _authorFilter == author.name,
              onTap: () => select(() => _selectScope(author: author.name)),
            ),
      ],
    ];

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 96),
      itemCount: items.length,
      itemBuilder: (context, index) => items[index](),
    );
  }

  /// Width the book grid actually lays out in: the window minus the wide
  /// sidebar when it is shown.
  double _gridContentWidth(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final showSidebar =
        width >= 900 && _tabIndex == 0 && (_store?.books.isNotEmpty ?? false);
    return width - (showSidebar ? 281 : 0);
  }

  Future<void> _openSizeDialog() async {
    final isGrid = widget.settings.libraryPrefs.viewMode == 'grid';
    final maxColumns = _maxGridColumnsForWidth(_gridContentWidth(context));
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final prefs = widget.settings.libraryPrefs;
          final gridValue = prefs.gridColumns.clamp(1, maxColumns).toDouble();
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
                    max: isGrid ? maxColumns.toDouble() : 140,
                    divisions: isGrid
                        ? (maxColumns > 1 ? maxColumns - 1 : null)
                        : 23,
                    label: isGrid
                        ? '${gridValue.round()}'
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
                          ? '${gridValue.round()}'
                          : '${prefs.listSize.round()} px',
                    ),
                  ),
                  if (isGrid && maxColumns < _gridMaxColumns) ...[
                    const SizedBox(height: 4),
                    Text(
                      AppStrings.gridColumnsLimit(maxColumns),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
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
      showDragHandle: true,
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

  PreferredSizeWidget _appBar(BuildContext context) {
    final surfaces = AppSurfaces.of(context);
    final title = switch (_tabIndex) {
      0 => AppStrings.libraryTitle,
      1 => AppStrings.searchTab,
      2 => AppStrings.statistics,
      _ => AppStrings.moreSection,
    };
    return AppBar(
      automaticallyImplyLeading: false,
      backgroundColor: surfaces.surface1,
      title: Text(title),
      actions: [
        if (_importing && _tabIndex == 0)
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
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(0.6),
        child: Container(height: 0.6, color: surfaces.hairline),
      ),
    );
  }

  Widget _libraryTab(BuildContext context) {
    final theme = Theme.of(context);
    final store = _store;
    final allBooks = store?.books ?? const <BookRecord>[];
    final canImport = store != null && !_importing;
    final prefs = widget.settings.libraryPrefs;
    _refreshHaystacks(allBooks);
    final visible = sortLibraryBooks(
      applyLibraryFilter(allBooks, _filter, bookHaystacks: _bookHaystacks),
      librarySortFromName(prefs.sort),
    );
    final hasLibrary = allBooks.isNotEmpty;
    final scopeLabel = _scopeLabel();
    final continueReading = _filter.activeCount == 0
        ? sortLibraryBooks(allBooks, LibrarySort.recent)
              .where(
                (book) =>
                    book.status == 'reading' ||
                    (book.progress > 0 && book.progress < 1),
              )
              .take(8)
              .toList()
        : const <BookRecord>[];

    return CustomScrollView(
      controller: _libraryScrollController,
      slivers: [
        if (_importing)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    value: _importTotal > 0 ? _importDone / _importTotal : null,
                    minHeight: 4,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    AppStrings.importProgress(_importDone, _importTotal),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (hasLibrary)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: scopeLabel == null
                            ? const SizedBox.shrink()
                            : Text(
                                scopeLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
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
                ],
              ),
            ),
          ),
        if (continueReading.isNotEmpty)
          SliverToBoxAdapter(
            child: _ContinueReadingRow(
              books: continueReading,
              onOpen: _openBook,
            ),
          ),
        _loading
            ? const SliverFillRemaining(
                hasScrollBody: false,
                child: _LibraryLoading(),
              )
            : !hasLibrary
            ? SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyLibrary(
                  onAdd: canImport ? _addBooks : null,
                  importing: _importing,
                ),
              )
            : visible.isEmpty
            ? SliverFillRemaining(
                hasScrollBody: false,
                child: _NoResults(onClear: _clearFilters),
              )
            : prefs.viewMode == 'list'
            ? _BookList(
                books: visible,
                rootDirectory: store!.rootDirectory,
                rowSize: prefs.listSize,
                onOpen: _openBook,
                onMenu: _showBookMenu,
                sliver: true,
              )
            : _BookGrid(
                books: visible,
                rootDirectory: store!.rootDirectory,
                columns: prefs.gridColumns,
                coverOnly: prefs.gridCoverOnly,
                onOpen: _openBook,
                onMenu: _showBookMenu,
              ),
      ],
    );
  }

  Widget _searchTab(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final allBooks = _store?.books ?? const <BookRecord>[];
    final query = _searchController.text.trim();
    final hasQuery = query.isNotEmpty;
    _refreshHaystacks(allBooks);
    final results = hasQuery
        ? sortLibraryBooks(
            applyLibraryFilter(
              allBooks,
              LibraryFilter(query: query),
              bookHaystacks: _bookHaystacks,
            ),
            librarySortFromName(widget.settings.libraryPrefs.sort),
          )
        : const <BookRecord>[];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              color: scheme.surface,
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                onTapOutside: (_) => _searchFocusNode.unfocus(),
                textInputAction: TextInputAction.search,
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
                  filled: true,
                  fillColor: scheme.surfaceContainerHighest,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),
        ),
        if (hasQuery && results.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                AppStrings.showingBooks(results.length, allBooks.length),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        Expanded(
          child: !hasQuery
              ? _SearchMessage(
                  icon: AppIcons.search,
                  title: AppStrings.searchEmptyTitle,
                  body: AppStrings.searchEmptyBody,
                )
              : results.isEmpty
              ? _SearchMessage(
                  icon: AppIcons.searchOff,
                  title: AppStrings.noResultsTitle,
                  body: AppStrings.searchNoResultsBody,
                )
              : _BookList(
                  books: results,
                  rootDirectory: _store!.rootDirectory,
                  rowSize: widget.settings.libraryPrefs.listSize,
                  onOpen: _openBook,
                  onMenu: _showBookMenu,
                ),
        ),
      ],
    );
  }

  Widget _statsTab(BuildContext context) {
    final repository = _store?.repository;
    if (repository == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return ReadingStatsScreen(
      repository: repository,
      rootDirectory: _store!.rootDirectory,
      settings: widget.settings,
      embedded: true,
      onOpenBook: _openBookById,
    );
  }

  Widget _moreTab(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget tile({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
    }) {
      return ListTile(
        leading: Icon(icon, size: 20),
        title: Text(label),
        trailing: Icon(AppIcons.chevronRight, size: 18, color: scheme.outline),
        onTap: onTap,
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            Card(
              child: Column(
                children: [
                  tile(
                    icon: AppIcons.authors,
                    label: AppStrings.manageAuthors,
                    onTap: _manageAuthors,
                  ),
                  const Divider(height: 1),
                  tile(
                    icon: AppIcons.tags,
                    label: AppStrings.manageTags,
                    onTap: _manageTags,
                  ),
                  const Divider(height: 1),
                  tile(
                    icon: AppIcons.collections,
                    label: AppStrings.manageCollections,
                    onTap: _manageCollections,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  tile(
                    icon: AppIcons.tune,
                    label: AppStrings.settings,
                    onTap: _openSettings,
                  ),
                  const Divider(height: 1),
                  tile(
                    icon: AppIcons.info,
                    label: AppStrings.about,
                    onTap: _openAbout,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final allBooks = store?.books ?? const <BookRecord>[];
    final canImport = store != null && !_importing;
    final hasLibrary = allBooks.isNotEmpty;
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 900;
    final showSidebar = hasLibrary && _tabIndex == 0;

    final surfaces = AppSurfaces.of(context);
    final fabBottom =
        math.max(12.0, MediaQuery.viewPaddingOf(context).bottom) +
        kBottomNavigationBarHeight +
        16;

    return Scaffold(
      key: _scaffoldKey,
      extendBody: true,
      appBar: _appBar(context),
      drawer: showSidebar && !isWide
          ? Drawer(
              width: 300,
              backgroundColor: surfaces.surface1,
              child: SafeArea(child: _sidebar(context, inDrawer: true)),
            )
          : null,
      body: Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () {
              _searchFocusNode.unfocus();
              _sidebarFilterFocusNode.unfocus();
            },
            child: Row(
              children: [
                if (isWide && showSidebar) ...[
                  SizedBox(
                    width: 280,
                    child: Material(
                      color: surfaces.surface1,
                      child: _sidebar(context, inDrawer: false),
                    ),
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 0.6,
                    color: scheme.outlineVariant,
                  ),
                ],
                Expanded(
                  child: switch (_tabIndex) {
                    0 => _libraryTab(context),
                    1 => _searchTab(context),
                    2 => _statsTab(context),
                    _ => _moreTab(context),
                  },
                ),
              ],
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: ExternalImports.dragging,
            builder: (context, dragging, _) => dragging
                ? const Positioned.fill(child: _DropTargetOverlay())
                : const SizedBox.shrink(),
          ),
          if ((!isWide && showSidebar) || (_tabIndex == 0 && hasLibrary))
            Positioned(
              left: 16,
              bottom: fabBottom,
              child: _ChromeReveal(
                visible: _chromeVisible,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!isWide && showSidebar)
                      _TonalFab(
                        tooltip: AppStrings.openSidebar,
                        icon: AppIcons.sidebar,
                        onPressed: () =>
                            _scaffoldKey.currentState?.openDrawer(),
                      ),
                    if (!isWide && showSidebar && _tabIndex == 0 && hasLibrary)
                      const SizedBox(width: 12),
                    if (_tabIndex == 0 && hasLibrary)
                      _TonalFab(
                        tooltip: AppStrings.displayControls,
                        icon: AppIcons.tune,
                        onPressed: _openDisplaySheet,
                      ),
                  ],
                ),
              ),
            ),
          if (_fabMenuOpen)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _fabMenuOpen = false),
              ),
            ),
          if (_tabIndex == 0 && store != null)
            Positioned(
              right: 16,
              bottom: fabBottom,
              child: _ChromeReveal(
                visible: _chromeVisible,
                child: _LibraryFabMenu(
                  open: _fabMenuOpen,
                  onToggle: () {
                    FocusScope.of(context).unfocus();
                    setState(() => _fabMenuOpen = !_fabMenuOpen);
                  },
                  onClose: () => setState(() => _fabMenuOpen = false),
                  enabled: canImport && !_importing,
                  importing: _importing,
                  onAddBooks: _addBooks,
                  onImportFolder: _addFolder,
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _ChromeReveal(
        visible: _chromeVisible,
        slideOffset: 0.6,
        child: RepaintBoundary(
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: scheme.shadow.withValues(alpha: 0.30),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: surfaces.surface1.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: surfaces.hairline, width: 1),
                    ),
                    child: BottomNavigationBar(
                      backgroundColor: Colors.transparent,
                      elevation: 0,
                      type: BottomNavigationBarType.fixed,
                      currentIndex: _tabIndex,
                      onTap: (index) => setState(() {
                        _tabIndex = index;
                        _fabMenuOpen = false;
                        _chromeVisible = true;
                      }),
                      items: const [
                        BottomNavigationBarItem(
                          icon: Icon(AppIcons.library),
                          label: AppStrings.libraryTitle,
                        ),
                        BottomNavigationBarItem(
                          icon: Icon(AppIcons.search),
                          label: AppStrings.searchTab,
                        ),
                        BottomNavigationBarItem(
                          icon: Icon(AppIcons.graph),
                          label: AppStrings.statistics,
                        ),
                        BottomNavigationBarItem(
                          icon: Icon(AppIcons.more),
                          label: AppStrings.moreSection,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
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

class _DropTargetOverlay extends StatelessWidget {
  const _DropTargetOverlay();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: ColoredBox(
        color: scheme.scrim.withValues(alpha: 0.45),
        child: Center(
          child: Container(
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: scheme.primary, width: 2),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(AppIcons.upload, size: 44, color: scheme.primary),
                const SizedBox(height: 12),
                Text(
                  AppStrings.dropToImportTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  AppStrings.dropToImportBody,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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

class _SearchMessage extends StatelessWidget {
  const _SearchMessage({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: theme.colorScheme.outline),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContinueReadingRow extends StatelessWidget {
  const _ContinueReadingRow({required this.books, required this.onOpen});

  final List<BookRecord> books;
  final ValueChanged<BookRecord> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = AppSurfaces.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
          child: Text(
            AppStrings.continueReading,
            style: theme.textTheme.titleSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        SizedBox(
          height: 104,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: books.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final book = books[index];
              final progress = book.progress.clamp(0.0, 1.0);
              final author = book.authors.isEmpty
                  ? AppStrings.unknownAuthor
                  : book.displayAuthor;
              return SizedBox(
                width: 220,
                child: Material(
                  color: surfaces.surface2,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: surfaces.hairline, width: 1),
                  ),
                  child: InkWell(
                    onTap: () => onOpen(book),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                AppIcons.book,
                                size: 18,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  book.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const Spacer(),
                          Row(
                            children: [
                              Expanded(
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 3,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${(progress * 100).round()}%',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurface.withValues(
                                    alpha: 0.40,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Divider(
          height: 1,
          thickness: 0.6,
          color: scheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ],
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

const double _gridHorizontalPadding = 16;
const double _gridSpacing = 16;
const double _gridMinTileWidth = 96;
const int _gridMaxColumns = 8;

/// Largest column count whose tiles still reach [_gridMinTileWidth].
int _maxGridColumnsForWidth(double width) {
  final usable = width - _gridHorizontalPadding * 2;
  final fit = ((usable + _gridSpacing) / (_gridMinTileWidth + _gridSpacing))
      .floor();
  return fit.clamp(1, _gridMaxColumns);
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
    return SliverLayoutBuilder(
      builder: (context, constraints) =>
          _grid(context, constraints.crossAxisExtent),
    );
  }

  Widget _grid(BuildContext context, double width) {
    final count = columns.clamp(1, _maxGridColumnsForWidth(width));
    final actualWidth =
        (width - _gridHorizontalPadding * 2 - (count - 1) * _gridSpacing) /
        count;
    final coverHeight = actualWidth * 1.45;
    final coverCacheHeight =
        (coverHeight * MediaQuery.devicePixelRatioOf(context)).ceil();

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(
        _gridHorizontalPadding,
        12,
        _gridHorizontalPadding,
        96,
      ),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: count,
          crossAxisSpacing: _gridSpacing,
          mainAxisSpacing: coverOnly ? 12 : 20,
          mainAxisExtent: coverHeight + (coverOnly ? 20 : 114),
        ),
        delegate: SliverChildBuilderDelegate((context, index) {
          final book = books[index];
          return _BookCard(
            book: book,
            rootDirectory: rootDirectory,
            coverOnly: coverOnly,
            coverCacheHeight: coverCacheHeight,
            onTap: () => onOpen(book),
            onMenu: onMenu,
          );
        }, childCount: books.length),
      ),
    );
  }
}

String _authorLabel(BookRecord book) =>
    book.authors.isEmpty ? AppStrings.unknownAuthor : book.displayAuthor;

Offset _menuButtonOffset(BuildContext context) {
  final box = context.findRenderObject();
  return box is RenderBox
      ? box.localToGlobal(box.size.bottomLeft(Offset.zero))
      : Offset.zero;
}

class _BookList extends StatelessWidget {
  const _BookList({
    required this.books,
    required this.rootDirectory,
    required this.rowSize,
    required this.onOpen,
    required this.onMenu,
    this.sliver = false,
  });

  final List<BookRecord> books;
  final Directory rootDirectory;
  final double rowSize;
  final ValueChanged<BookRecord> onOpen;
  final Future<void> Function(BuildContext, Offset, BookRecord) onMenu;
  final bool sliver;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final height = rowSize.clamp(48.0, 140.0);
    final coverCacheHeight = (height * MediaQuery.devicePixelRatioOf(context))
        .ceil();
    Widget row(BuildContext context, int index) {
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
          child: Semantics(
            button: true,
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
                                cacheHeight: coverCacheHeight,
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
                    const SizedBox(width: 4),
                    Builder(
                      builder: (buttonContext) => IconButton(
                        tooltip: AppStrings.bookMenuTooltip,
                        icon: const Icon(AppIcons.more, size: 20),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => onMenu(
                          buttonContext,
                          _menuButtonOffset(buttonContext),
                          book,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (sliver) {
      return SliverPadding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 96),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(row, childCount: books.length),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 96),
      itemCount: books.length,
      itemBuilder: row,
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
    this.coverCacheHeight,
  });

  final BookRecord book;
  final Directory rootDirectory;
  final bool coverOnly;
  final VoidCallback onTap;
  final Future<void> Function(BuildContext, Offset, BookRecord) onMenu;
  final int? coverCacheHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = AppSurfaces.of(context);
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
            child: Stack(
              fit: StackFit.expand,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Material(
                    color: surfaces.surface2,
                    clipBehavior: Clip.antiAlias,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: surfaces.hairline, width: 1),
                    ),
                    child: Semantics(
                      button: true,
                      child: InkWell(
                        onTap: onTap,
                        child: coverPath != null && File(coverPath).existsSync()
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(13),
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(13),
                                    border: Border.all(
                                      color: surfaces.coverOutline,
                                      width: 1,
                                    ),
                                  ),
                                  child: Image.file(
                                    File(coverPath),
                                    cacheHeight: coverCacheHeight,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
                                    alignment: Alignment.center,
                                    errorBuilder: (_, _, _) =>
                                        const _CoverPlaceholder(),
                                  ),
                                ),
                              )
                            : const _CoverPlaceholder(),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 4,
                  right: 4,
                  child: Builder(
                    builder: (buttonContext) => Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: surfaces.surface2,
                        shape: BoxShape.circle,
                      ),
                      clipBehavior: Clip.antiAlias,
                      alignment: Alignment.center,
                      child: IconButton(
                        tooltip: AppStrings.bookMenuTooltip,
                        icon: const Icon(AppIcons.more, size: 18),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => onMenu(
                          buttonContext,
                          _menuButtonOffset(buttonContext),
                          book,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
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
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.40,
                        ),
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
    final statusColors = AppStatusColors.of(context);

    // Status keeps its semantic color regardless of dynamic color.
    final (label, background, foreground) = switch (status) {
      'reading' => (
        AppStrings.statusReading,
        statusColors.readingBackground,
        statusColors.readingForeground,
      ),
      'finished' => (
        AppStrings.statusFinished,
        statusColors.finishedBackground,
        statusColors.finishedForeground,
      ),
      'abandoned' => (
        AppStrings.statusAbandoned,
        statusColors.abandonedBackground,
        statusColors.abandonedForeground,
      ),
      _ => (
        AppStrings.statusUnread,
        statusColors.unreadBackground,
        statusColors.unreadForeground,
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

/// Material 3 FAB menu: a primary FAB that, when pressed, expands into a
/// vertical list of labeled actions above it.
class _LibraryFabMenu extends StatelessWidget {
  const _LibraryFabMenu({
    required this.open,
    required this.onToggle,
    required this.onClose,
    required this.enabled,
    required this.importing,
    required this.onAddBooks,
    required this.onImportFolder,
  });

  final bool open;
  final VoidCallback onToggle;
  final VoidCallback onClose;
  final bool enabled;
  final bool importing;
  final VoidCallback? onAddBooks;
  final VoidCallback? onImportFolder;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomRight,
          child: open
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _FabMenuItem(
                      icon: AppIcons.folder,
                      label: AppStrings.importFolder,
                      onPressed: onImportFolder,
                      onClose: onClose,
                    ),
                    const SizedBox(height: 10),
                    _FabMenuItem(
                      icon: AppIcons.add,
                      label: AppStrings.addBooks,
                      onPressed: onAddBooks,
                      onClose: onClose,
                    ),
                    const SizedBox(height: 10),
                  ],
                )
              : const SizedBox.shrink(),
        ),
        _FabButton(
          open: open,
          enabled: enabled,
          importing: importing,
          onPressed: onToggle,
        ),
      ],
    );
  }
}

class _FabButton extends StatelessWidget {
  const _FabButton({
    required this.open,
    required this.enabled,
    required this.importing,
    required this.onPressed,
  });

  final bool open;
  final bool enabled;
  final bool importing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = importing || enabled
        ? scheme.primary
        : scheme.primary.withValues(alpha: 0.45);
    final foreground = enabled
        ? scheme.onPrimary
        : scheme.onPrimary.withValues(alpha: 0.55);
    final onTap = importing ? null : (enabled ? onPressed : null);

    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: fill,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: importing
                ? Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(foreground),
                      ),
                    ),
                  )
                : AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (child, animation) => RotationTransition(
                      turns: Tween<double>(
                        begin: 0.75,
                        end: 1,
                      ).animate(animation),
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                    child: Icon(
                      open ? AppIcons.close : AppIcons.add,
                      key: ValueKey(open),
                      color: foreground,
                      size: 20,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _FabMenuItem extends StatelessWidget {
  const _FabMenuItem({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.onClose,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = AppSurfaces.of(context);
    final enabled = onPressed != null;
    final foreground = enabled
        ? scheme.onSurface
        : scheme.onSurface.withValues(alpha: 0.38);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: surfaces.surface3,
        borderRadius: BorderRadius.circular(28),
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: enabled
              ? () {
                  onClose();
                  onPressed!.call();
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: foreground, size: 18),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Slides a piece of bottom chrome out of view when the library is scrolled
/// down, and brings it back when scrolling up.
class _ChromeReveal extends StatelessWidget {
  const _ChromeReveal({
    required this.visible,
    required this.child,
    this.slideOffset = 0.5,
  });

  final bool visible;
  final Widget child;
  final double slideOffset;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedSlide(
        offset: visible ? Offset.zero : Offset(0, slideOffset),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 160),
          child: child,
        ),
      ),
    );
  }
}

/// Gray tonal FAB-style circular button used for secondary actions pinned
/// above the bottom nav (sidebar toggle, display controls).
class _TonalFab extends StatefulWidget {
  const _TonalFab({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String? tooltip;
  final VoidCallback onPressed;

  @override
  State<_TonalFab> createState() => _TonalFabState();
}

class _TonalFabState extends State<_TonalFab> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final surfaces = AppSurfaces.of(context);
    final active = _hovered || _pressed;

    final fill = active ? surfaces.surface4 : surfaces.surface3;
    final iconColor = active ? scheme.onSurface : scheme.onSurfaceVariant;

    final child = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onPressed,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: fill,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Icon(widget.icon, color: iconColor, size: 20),
        ),
      ),
    );

    return widget.tooltip == null
        ? child
        : Tooltip(message: widget.tooltip!, child: child);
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
