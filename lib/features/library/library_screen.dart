import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/app_icons.dart';
import '../../core/app_status_colors.dart';
import '../../core/app_surfaces.dart';
import '../../core/external_imports.dart';
import '../../core/glass_surface.dart';
import '../../l10n/strings.dart';
import '../about/about_screen.dart';
import '../reader/epub_reader_screen.dart';
import '../reader/pdf_reader_screen.dart';
import '../reader/text_reader_screen.dart';
import '../settings/app_settings.dart';
import '../settings/settings_screen.dart';
import '../stats/reading_stats_screen.dart';
import '../sync/drive_sync_controller.dart';
import '../sync/drive_sync_status_button.dart';
import '../settings/google_drive_settings_screen.dart';
import '../settings/library_storage_settings_screen.dart';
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

const double _navBarItemWidth = 56;
const double _navBarItemHeight = 44;
const double _navBarGap = 4;
const double _navBarPadding = 6;
const double _navBarHeight = _navBarItemHeight + _navBarPadding * 2;
const double _navBarPillWidth =
    _navBarItemWidth * 4 + _navBarGap * 3 + _navBarPadding * 2;
const double _navBarHorizontalMargin = 16;
const double _navBarBottomMargin = 12;
const double _bottomBarGap = 12;
const double _fabSize = _navBarHeight;
const double _moreMenuWidth = 300;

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
  DriveSyncController? _sync;
  bool _loading = true;
  bool _importing = false;
  bool _fabMenuOpen = false;
  bool _moreMenuOpen = false;
  int _importTotal = 0;
  int _importDone = 0;
  StreamSubscription<ExternalImportRequest>? _externalImportsSub;
  final List<ExternalImportRequest> _queuedExternalImports = [];

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  int _tabIndex = 0;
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
  final Set<String> _selectedBookIds = {};

  bool get _selectionMode => _selectedBookIds.isNotEmpty;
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
    _externalImportsSub = ExternalImports.requests.listen(
      _onExternalImportRequest,
    );
    unawaited(ExternalImports.init());
    unawaited(_load());
  }

  @override
  void dispose() {
    _sync?.removeListener(_onSyncChanged);
    _sync?.dispose();
    _externalImportsSub?.cancel();
    _libraryScrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _sidebarFilterController.dispose();
    _sidebarFilterFocusNode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final root = await LibraryLocation.resolveRoot();
      final store = LibraryStore(root);
      await store.load();
      await widget.settings.load(store.repository!);
      final sync = DriveSyncController(store: store, settings: widget.settings);
      sync.addListener(_onSyncChanged);
      await sync.init();
      if (!mounted) return;
      setState(() {
        _store = store;
        _sync = sync;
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

  void _onSyncChanged() {
    if (mounted) setState(() {});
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
      await _sync?.reloadAfterStoreChange();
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
    _sync?.onLocalChange();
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
    _sync?.onLocalChange();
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
                sync: _sync,
                onOpen: _openBook,
                onChanged: () {
                  if (mounted) setState(() {});
                },
              ),
            ),
          )
          .then((_) {
            _sync?.onLocalChange();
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
    _sync?.onLocalChange();
    if (mounted) setState(() {});
  }

  Future<void> _openSettings() async {
    final store = _store;
    final sync = _sync;
    if (store == null || sync == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            SettingsScreen(settings: widget.settings, store: store, sync: sync),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openSyncSettings() async {
    final store = _store;
    final sync = _sync;
    if (store == null || sync == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GoogleDriveSettingsScreen(
          settings: widget.settings,
          store: store,
          sync: sync,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openAbout() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const AboutScreen()));
  }

  Future<void> _openStorageSettings() async {
    final store = _store;
    if (store == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LibraryStorageSettingsScreen(
          settings: widget.settings,
          store: store,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  void _selectTab(int index) {
    setState(() {
      _tabIndex = index;
      _fabMenuOpen = false;
      _moreMenuOpen = false;
    });
  }

  void _toggleMoreMenu() {
    FocusScope.of(context).unfocus();
    setState(() {
      _fabMenuOpen = false;
      _moreMenuOpen = !_moreMenuOpen;
    });
  }

  void _closeMoreMenu() {
    if (_moreMenuOpen) setState(() => _moreMenuOpen = false);
  }

  void _runMoreAction(VoidCallback action) {
    setState(() => _moreMenuOpen = false);
    action();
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

  Future<bool> _downloadBook(BookRecord book, {bool showDone = true}) async {
    final sync = _sync;
    if (sync == null || !sync.connected) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(AppStrings.googleDriveDownloadNeedsConnection),
          ),
        );
      }
      return false;
    }
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text(AppStrings.googleDriveDownloading)),
    );
    final ok = await sync.downloadBook(book.id);
    if (!mounted) return ok;
    messenger.hideCurrentSnackBar();
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            AppStrings.googleDriveDownloadFailed(sync.lastError ?? ''),
          ),
        ),
      );
      return false;
    }
    setState(() {});
    if (showDone) {
      messenger.showSnackBar(
        const SnackBar(content: Text(AppStrings.googleDriveDownloadDone)),
      );
    }
    return true;
  }

  Future<void> _openBook(BookRecord book, {bool external = false}) async {
    final store = _store;
    if (store == null) return;
    var target = book;
    if (!external && target.cloudOnly) {
      final downloaded = await _downloadBook(target, showDone: false);
      if (!downloaded || !mounted) return;
      final index = store.books.indexWhere((b) => b.id == target.id);
      if (index >= 0) target = store.books[index];
    }
    final root = store.rootDirectory;
    final repository = external ? null : store.repository;
    void onPosition(Map<String, Object?> positionJson, double progress) {
      if (!external) _saveProgress(target, positionJson, progress);
    }

    final page = switch (target.format) {
      BookFormat.epub => EpubReaderScreen(
        book: target,
        rootDirectory: root,
        settings: widget.settings,
        repository: repository,
        onPosition: onPosition,
      ),
      BookFormat.pdf => PdfReaderScreen(
        book: target,
        rootDirectory: root,
        settings: widget.settings,
        repository: repository,
        onPosition: onPosition,
      ),
      BookFormat.text => TextReaderScreen(
        book: target,
        rootDirectory: root,
        settings: widget.settings,
        repository: repository,
        onPosition: onPosition,
      ),
    };
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    _sync?.onLocalChange();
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
    _sync?.onLocalChange();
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

  void _toggleBookSelection(BookRecord book) {
    setState(() {
      if (_selectedBookIds.contains(book.id)) {
        _selectedBookIds.remove(book.id);
      } else {
        _selectedBookIds.add(book.id);
      }
    });
  }

  void _clearSelection() {
    setState(_selectedBookIds.clear);
  }

  void _handleLongPressBook(BookRecord book) {
    if (!_selectionMode) {
      _toggleBookSelection(book);
    } else {
      _toggleBookSelection(book);
    }
  }

  Future<void> _deleteSelectedBooks() async {
    final store = _store;
    if (store == null || _selectedBookIds.isEmpty) return;
    final count = _selectedBookIds.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.deleteTitle),
        content: Text(AppStrings.selectedBooksCount(count)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(AppStrings.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ids = [..._selectedBookIds];
    for (final id in ids) {
      await store.deleteBook(id, keepStats: false, deleteFile: true);
    }
    _sync?.onLocalChange();
    _clearSelection();
    if (mounted) setState(() {});
  }

  Future<void> _runSelectionAction(String action) async {
    switch (action) {
      case 'status':
        await _changeSelectedStatus();
      case 'collection':
        await _addSelectedToCollections();
      case 'tag':
        await _addSelectedTags();
      case 'author':
        await _addSelectedAuthors();
      case 'sync':
        await _syncSelected();
      case 'unsync':
        await _unsyncSelected();
      case 'remove':
        await _deleteSelectedBooks();
    }
  }

  Future<void> _changeSelectedStatus() async {
    final store = _store;
    if (store == null || _selectedBookIds.isEmpty) return;
    final next = await showBookStatusDialog(context, '');
    if (next == null || !mounted) return;
    for (final id in _selectedBookIds) {
      store.repository?.setReadingStatus(id, next);
    }
    store.reload();
    if (mounted) setState(() {});
  }

  Future<void> _addSelectedToCollections() async {
    final store = _store;
    if (store == null || _selectedBookIds.isEmpty) return;
    final repository = store.repository;
    if (repository == null) return;
    final collections = repository.listCollections();
    final selectedCollections = <String>{};
    final newName = TextEditingController();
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
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: collections.length,
                    itemBuilder: (context, index) {
                      final collection = collections[index];
                      return CheckboxListTile(
                        value: selectedCollections.contains(collection.id),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(collection.name),
                        onChanged: (value) => setDialogState(() {
                          if (value == true) {
                            selectedCollections.add(collection.id);
                          } else {
                            selectedCollections.remove(collection.id);
                          }
                        }),
                      );
                    },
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
                      ),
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
    if (changed != true || !mounted) {
      newName.dispose();
      return;
    }
    final name = newName.text.trim();
    if (name.isNotEmpty) {
      final id = repository.createCollection(name);
      if (!collections.any((c) => c.id == id)) {
        collections.add((id: id, name: name, position: collections.length));
      }
      selectedCollections.add(id);
    }
    for (final collectionId in selectedCollections) {
      for (final bookId in _selectedBookIds) {
        repository.addBookToCollection(collectionId, bookId);
      }
    }
    newName.dispose();
    store.reload();
    if (mounted) setState(() {});
  }

  Future<void> _addSelectedTags() async {
    final store = _store;
    if (store == null || _selectedBookIds.isEmpty) return;
    final repository = store.repository;
    if (repository == null) return;
    final tags = <String>[];
    final input = TextEditingController();
    final changed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text(AppStrings.addTagAction),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (tags.isNotEmpty) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tag in tags)
                        InputChip(
                          label: Text(tag),
                          onDeleted: () => setDialogState(() {
                            tags.remove(tag);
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
                        controller: input,
                        decoration: const InputDecoration(
                          labelText: AppStrings.tagHint,
                        ),
                        onSubmitted: (_) {
                          final cleaned = input.text.trim();
                          if (cleaned.isNotEmpty &&
                              !tags.any(
                                (t) => t.toLowerCase() == cleaned.toLowerCase(),
                              )) {
                            tags.add(cleaned);
                            input.clear();
                            setDialogState(() {});
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () {
                        final cleaned = input.text.trim();
                        if (cleaned.isNotEmpty &&
                            !tags.any(
                              (t) => t.toLowerCase() == cleaned.toLowerCase(),
                            )) {
                          tags.add(cleaned);
                          input.clear();
                          setDialogState(() {});
                        }
                      },
                      child: const Text(AppStrings.addTag),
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
    if (changed != true || !mounted) {
      input.dispose();
      return;
    }
    for (final bookId in _selectedBookIds) {
      if (!store.books.any((b) => b.id == bookId)) continue;
      final book = store.books.firstWhere((b) => b.id == bookId);
      final merged = [...book.tags];
      for (final t in tags) {
        if (!merged.any((x) => x.toLowerCase() == t.toLowerCase())) {
          merged.add(t);
        }
      }
      repository.setBookTags(bookId, merged);
    }
    input.dispose();
    store.reload();
    if (mounted) setState(() {});
  }

  Future<void> _addSelectedAuthors() async {
    final store = _store;
    if (store == null || _selectedBookIds.isEmpty) return;
    final repository = store.repository;
    if (repository == null) return;
    final authors = <String>[];
    final input = TextEditingController();
    final changed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text(AppStrings.authorsLabel),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (authors.isNotEmpty) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final author in authors)
                        InputChip(
                          label: Text(author),
                          onDeleted: () => setDialogState(() {
                            authors.remove(author);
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
                        controller: input,
                        decoration: const InputDecoration(
                          labelText: AppStrings.newAuthor,
                        ),
                        onSubmitted: (_) {
                          final cleaned = input.text.trim();
                          if (cleaned.isNotEmpty &&
                              !authors.any(
                                (a) => a.toLowerCase() == cleaned.toLowerCase(),
                              )) {
                            authors.add(cleaned);
                            input.clear();
                            setDialogState(() {});
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () {
                        final cleaned = input.text.trim();
                        if (cleaned.isNotEmpty &&
                            !authors.any(
                              (a) => a.toLowerCase() == cleaned.toLowerCase(),
                            )) {
                          authors.add(cleaned);
                          input.clear();
                          setDialogState(() {});
                        }
                      },
                      child: const Text(AppStrings.create),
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
    if (changed != true || !mounted) {
      input.dispose();
      return;
    }
    for (final author in authors) {
      for (final bookId in _selectedBookIds) {
        repository.addAuthorToBook(bookId, author);
      }
    }
    input.dispose();
    store.reload();
    if (mounted) setState(() {});
  }

  Future<void> _syncSelected() async {
    final sync = _sync;
    if (sync == null || _selectedBookIds.isEmpty) return;
    for (final id in [..._selectedBookIds]) {
      if (!sync.isBookSelected(id)) {
        await sync.toggleBook(id);
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _unsyncSelected() async {
    final sync = _sync;
    if (sync == null || _selectedBookIds.isEmpty) return;
    for (final id in [..._selectedBookIds]) {
      if (sync.isBookSelected(id)) {
        await sync.toggleBook(id);
      }
    }
    if (mounted) setState(() {});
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
      fontSize: 11,
      fontWeight: FontWeight.w600,
    );

    Widget sectionHeader(String label) => Padding(
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 6),
      child: Text(label, style: headerStyle),
    );

    Widget collapsibleHeader(String id, String label) {
      final expanded = _expandedSections.contains(id);
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _toggleSection(id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 16, 10, 6),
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
      return Material(
        color: selected
            ? scheme.primary.withValues(alpha: 0.15)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          hoverColor: scheme.onSurface.withValues(alpha: 0.06),
          onTap: onTap,
          child: SizedBox(
            height: 38,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: selected ? scheme.primary : scheme.onSurface,
                        fontSize: 13.5,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (count != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      '$count',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: selected
                            ? scheme.primary
                            : scheme.onSurface.withValues(alpha: 0.40),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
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
        padding: const EdgeInsets.only(bottom: 4),
        child: SizedBox(
          height: 36,
          child: TextField(
            controller: _sidebarFilterController,
            focusNode: _sidebarFilterFocusNode,
            onTapOutside: (_) => _sidebarFilterFocusNode.unfocus(),
            style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13.5),
            decoration: InputDecoration(
              hintText: AppStrings.filterSidebar,
              prefixIcon: const Icon(AppIcons.search, size: 18),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 34,
                minHeight: 36,
              ),
              suffixIcon: _sidebarFilterController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: AppStrings.clearSearch,
                      icon: const Icon(AppIcons.clear, size: 16),
                      onPressed: () {
                        _sidebarFilterController.clear();
                        setState(() {});
                      },
                      style: IconButton.styleFrom(
                        fixedSize: const Size(32, 32),
                        minimumSize: const Size(32, 32),
                        maximumSize: const Size(32, 32),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: const CircleBorder(),
                      ),
                    ),
              suffixIconConstraints: const BoxConstraints(
                minWidth: 34,
                minHeight: 36,
              ),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 8,
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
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
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 120),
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
    return width - (showSidebar ? 280 : 0);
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
    await showGlassSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final prefs = widget.settings.libraryPrefs;
            final isGrid = prefs.viewMode == 'grid';
            final theme = Theme.of(context);
            final scheme = theme.colorScheme;
            final surfaces = AppSurfaces.of(context);
            final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottomInset),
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
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 48,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  AppStrings.sortBy,
                                  style: theme.textTheme.labelLarge,
                                ),
                              ),
                              Container(
                                height: 40,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: prefs.sort,
                                    isDense: true,
                                    padding: EdgeInsets.zero,
                                    iconSize: 20,
                                    iconEnabledColor: scheme.onSurfaceVariant,
                                    dropdownColor: surfaces.glassPanel,
                                    borderRadius: BorderRadius.circular(14),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: scheme.onSurface,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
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
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 16),
                        ListTile(
                          minTileHeight: 48,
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
                          minTileHeight: 48,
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

  ButtonStyle _appBarButtonStyle(ColorScheme scheme) => IconButton.styleFrom(
    backgroundColor: scheme.surfaceContainerHighest,
    foregroundColor: scheme.onSurface,
    fixedSize: const Size(36, 36),
    minimumSize: const Size(36, 36),
    maximumSize: const Size(36, 36),
    padding: EdgeInsets.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    shape: const CircleBorder(),
  );

  Widget _appBarAction({
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      style: _appBarButtonStyle(Theme.of(context).colorScheme),
    );
  }

  PreferredSizeWidget _appBar(
    BuildContext context, {
    required bool showSidebar,
    required bool hasLibrary,
  }) {
    final narrow = MediaQuery.sizeOf(context).width < 900;
    final surfaces = AppSurfaces.of(context);
    final scheme = Theme.of(context).colorScheme;
    final title = switch (_tabIndex) {
      0 => AppStrings.libraryTitle,
      1 => AppStrings.searchTab,
      _ => AppStrings.statistics,
    };
    final actions = <Widget>[
      if (_importing && _tabIndex == 0)
        const SizedBox(
          width: 36,
          height: 36,
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      if (_selectionMode)
        PopupMenuButton<String>(
          tooltip: AppStrings.bookMenuTooltip,
          icon: const Icon(AppIcons.more, size: 20),
          style: _appBarButtonStyle(scheme),
          onOpened: _closeMoreMenu,
          onSelected: _runSelectionAction,
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'status',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(AppIcons.checkCircle),
                title: const Text(AppStrings.changeStatus),
              ),
            ),
            PopupMenuItem(
              value: 'collection',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(AppIcons.collections),
                title: const Text(AppStrings.addToCollection),
              ),
            ),
            PopupMenuItem(
              value: 'tag',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(AppIcons.tags),
                title: const Text(AppStrings.addTagAction),
              ),
            ),
            PopupMenuItem(
              value: 'author',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(AppIcons.authors),
                title: const Text(AppStrings.addAuthorAction),
              ),
            ),
            PopupMenuItem(
              value: 'sync',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(AppIcons.cloud),
                title: const Text(AppStrings.googleDriveSyncBookActionOn),
              ),
            ),
            PopupMenuItem(
              value: 'unsync',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(AppIcons.checkCircle),
                title: const Text(AppStrings.googleDriveSyncBookActionOff),
              ),
            ),
            PopupMenuItem(
              value: 'remove',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(AppIcons.delete),
                title: const Text(AppStrings.removeBook),
              ),
            ),
          ],
        ),
      if (!_selectionMode && _sync != null)
        Listener(
          onPointerDown: (_) => _closeMoreMenu(),
          child: DriveSyncStatusButton(
            controller: _sync!,
            onManage: _openSyncSettings,
          ),
        ),
      if (!_selectionMode && _tabIndex == 0 && hasLibrary)
        _appBarAction(
          tooltip: AppStrings.displayControls,
          icon: AppIcons.tune,
          onPressed: () {
            _closeMoreMenu();
            _openDisplaySheet();
          },
        ),
    ];
    return AppBar(
      automaticallyImplyLeading: false,
      leading: _selectionMode
          ? _appBarAction(
              tooltip: AppStrings.clearSelection,
              icon: AppIcons.clear,
              onPressed: () {
                _closeMoreMenu();
                _clearSelection();
              },
            )
          : (showSidebar && narrow
                ? _appBarAction(
                    tooltip: AppStrings.openSidebar,
                    icon: AppIcons.sidebar,
                    onPressed: () {
                      _closeMoreMenu();
                      _scaffoldKey.currentState?.openDrawer();
                    },
                  )
                : null),
      backgroundColor: surfaces.surface1,
      title: Text(
        _selectionMode
            ? AppStrings.selectedBooksCount(_selectedBookIds.length)
            : title,
      ),
      actions: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          actions[i],
        ],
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
              .take(3)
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
        if (hasLibrary && scopeLabel != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      scopeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _clearScope,
                    child: const Text(AppStrings.clear),
                  ),
                ],
              ),
            ),
          ),
        if (continueReading.isNotEmpty)
          SliverToBoxAdapter(
            child: _ContinueReadingRow(
              books: continueReading,
              rootDirectory: store!.rootDirectory,
              coverOnly: prefs.gridCoverOnly,
              onOpen: _openBook,
              onMenu: _showBookMenu,
              bookSyncStatus: _bookSyncStatus,
              selectedIds: _selectedBookIds,
              onToggleSelection: _toggleBookSelection,
              onLongPress: _handleLongPressBook,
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
                selectedIds: _selectedBookIds,
                onToggleSelection: _toggleBookSelection,
                onLongPress: _handleLongPressBook,
                sliver: true,
              )
            : _BookGrid(
                books: visible,
                rootDirectory: store!.rootDirectory,
                columns: prefs.gridColumns,
                coverOnly: prefs.gridCoverOnly,
                onOpen: _openBook,
                onMenu: _showBookMenu,
                bookSyncStatus: _bookSyncStatus,
                selectedIds: _selectedBookIds,
                onToggleSelection: _toggleBookSelection,
                onLongPress: _handleLongPressBook,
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
          child: SizedBox(
            height: 40,
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              onTapOutside: (_) => _searchFocusNode.unfocus(),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: AppStrings.searchLibraryHint,
                prefixIcon: const Icon(AppIcons.search, size: 20),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 40,
                  minHeight: 40,
                ),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: AppStrings.clearSearch,
                        icon: const Icon(AppIcons.clear, size: 18),
                        onPressed: _clearSearch,
                        style: IconButton.styleFrom(
                          fixedSize: const Size(32, 32),
                          minimumSize: const Size(32, 32),
                          maximumSize: const Size(32, 32),
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: const CircleBorder(),
                        ),
                      ),
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 40,
                  minHeight: 40,
                ),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        if (hasQuery && results.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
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
                  selectedIds: _selectedBookIds,
                  onToggleSelection: _toggleBookSelection,
                  onLongPress: _handleLongPressBook,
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

  @override
  Widget build(BuildContext context) {
    final store = _store;
    final allBooks = store?.books ?? const <BookRecord>[];
    final canImport = store != null && !_importing;
    final hasLibrary = allBooks.isNotEmpty;
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 900;
    final showSidebar = hasLibrary && _tabIndex == 0;

    final surfaces = AppSurfaces.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final bottomBarBottom = bottomInset + _navBarBottomMargin;
    final showFab = _tabIndex == 0 && store != null;
    final groupWidth =
        _navBarPillWidth + (showFab ? _bottomBarGap + _fabSize : 0);
    final groupLeft = (width - groupWidth) / 2;
    final pillLeft = groupLeft;
    final pillRight = pillLeft + _navBarPillWidth;
    final fabRightOffset = groupLeft;
    final menuLeftMin = math.min(_navBarHorizontalMargin, pillLeft);
    final menuWidth = math.max(
      160.0,
      math.min(_moreMenuWidth, pillRight - menuLeftMin),
    );
    final menuRight = width - pillRight;

    return Scaffold(
      key: _scaffoldKey,
      appBar: _appBar(
        context,
        showSidebar: showSidebar,
        hasLibrary: hasLibrary,
      ),
      drawer: showSidebar && !isWide
          ? Drawer(
              width: 300,
              backgroundColor: surfaces.surface1,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(20),
                ),
                side: BorderSide(color: surfaces.hairline, width: 0.6),
              ),
              child: SafeArea(child: _sidebar(context, inDrawer: true)),
            )
          : null,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final menuMaxHeight = math.max(
            160.0,
            constraints.maxHeight - bottomBarBottom - 16,
          );
          return Stack(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  _searchFocusNode.unfocus();
                  _sidebarFilterFocusNode.unfocus();
                },
                child: Row(
                  children: [
                    if (isWide && showSidebar)
                      SizedBox(
                        width: 280,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: surfaces.surface1,
                            border: Border(
                              right: BorderSide(
                                color: surfaces.hairline,
                                width: 0.6,
                              ),
                            ),
                          ),
                          child: Material(
                            type: MaterialType.transparency,
                            child: _sidebar(context, inDrawer: false),
                          ),
                        ),
                      ),
                    Expanded(
                      child: switch (_tabIndex) {
                        0 => _libraryTab(context),
                        1 => _searchTab(context),
                        _ => _statsTab(context),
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
              if (_fabMenuOpen)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _fabMenuOpen = false),
                  ),
                ),
              Positioned(
                left: pillLeft,
                bottom: bottomBarBottom,
                child: RepaintBoundary(
                  child: _FloatingNavBar(
                    selectedIndex: _tabIndex,
                    moreOpen: _moreMenuOpen,
                    onSelect: _selectTab,
                    onToggleMore: _toggleMoreMenu,
                  ),
                ),
              ),
              if (showFab)
                Positioned(
                  right: fabRightOffset,
                  bottom: bottomBarBottom,
                  child: RepaintBoundary(
                    child: _LibraryFabMenu(
                      open: _fabMenuOpen,
                      onToggle: () {
                        FocusScope.of(context).unfocus();
                        setState(() {
                          _moreMenuOpen = false;
                          _fabMenuOpen = !_fabMenuOpen;
                        });
                      },
                      onClose: () => setState(() => _fabMenuOpen = false),
                      enabled: canImport && !_importing,
                      importing: _importing,
                      onAddBooks: _addBooks,
                      onImportFolder: _addFolder,
                    ),
                  ),
                ),
              if (_moreMenuOpen)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _closeMoreMenu,
                  ),
                ),
              Positioned(
                right: menuRight,
                bottom: bottomBarBottom,
                child: IgnorePointer(
                  ignoring: !_moreMenuOpen,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    reverseDuration: const Duration(milliseconds: 160),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(
                          begin: 0.2,
                          end: 1,
                        ).animate(animation),
                        alignment: Alignment.bottomRight,
                        child: child,
                      ),
                    ),
                    child: _moreMenuOpen
                        ? _MoreMenuPanel(
                            key: const ValueKey('more-menu'),
                            width: menuWidth,
                            maxHeight: menuMaxHeight,
                            selectedTab: _tabIndex,
                            onSelectTab: _selectTab,
                            onOpenStorage: () =>
                                _runMoreAction(_openStorageSettings),
                            onOpenDisplay: () =>
                                _runMoreAction(_openDisplaySheet),
                            onManageAuthors: () =>
                                _runMoreAction(_manageAuthors),
                            onManageTags: () => _runMoreAction(_manageTags),
                            onManageCollections: () =>
                                _runMoreAction(_manageCollections),
                            onOpenSettings: () => _runMoreAction(_openSettings),
                            onOpenAbout: () => _runMoreAction(_openAbout),
                          )
                        : const SizedBox.shrink(
                            key: ValueKey('more-menu-closed'),
                          ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  BookSyncStatus _bookSyncStatus(BookRecord book) =>
      _sync?.bookStatus(book.id) ?? BookSyncStatus.notSelected;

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
      items: _bookMenuEntries(
        synced: _sync?.isBookSelected(book.id) ?? false,
        cloudOnly: book.cloudOnly,
      ),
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
      case 'download':
        await _downloadBook(book);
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
      case 'sync':
        await _sync?.toggleBook(book.id);
        if (mounted) setState(() {});
      case 'remove':
        await _removeBook(book);
    }
  }

  void _toggleViewMode() {
    final viewMode = widget.settings.libraryPrefs.viewMode;
    widget.settings.setLibraryViewMode(viewMode == 'grid' ? 'list' : 'grid');
  }
}

class _FloatingNavBar extends StatelessWidget {
  const _FloatingNavBar({
    required this.selectedIndex,
    required this.moreOpen,
    required this.onSelect,
    required this.onToggleMore,
  });

  final int selectedIndex;
  final bool moreOpen;
  final ValueChanged<int> onSelect;
  final VoidCallback onToggleMore;

  @override
  Widget build(BuildContext context) {
    final surfaces = AppSurfaces.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_navBarHeight / 2),
        boxShadow: surfaces.glassShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_navBarHeight / 2),
        child: BackdropFilter(
          enabled: !moreOpen,
          filter: ImageFilter.blur(
            sigmaX: AppSurfaces.glassBlur,
            sigmaY: AppSurfaces.glassBlur,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: surfaces.glassFill,
              borderRadius: BorderRadius.circular(_navBarHeight / 2),
              border: Border.all(color: surfaces.glassBorder, width: 0.6),
            ),
            child: Padding(
              padding: const EdgeInsets.all(_navBarPadding),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _NavBarItem(
                    icon: AppIcons.library,
                    tooltip: AppStrings.libraryTitle,
                    selected: selectedIndex == 0,
                    onTap: () => onSelect(0),
                  ),
                  const SizedBox(width: _navBarGap),
                  _NavBarItem(
                    icon: AppIcons.search,
                    tooltip: AppStrings.searchTab,
                    selected: selectedIndex == 1,
                    onTap: () => onSelect(1),
                  ),
                  const SizedBox(width: _navBarGap),
                  _NavBarItem(
                    icon: AppIcons.graph,
                    tooltip: AppStrings.statistics,
                    selected: selectedIndex == 2,
                    onTap: () => onSelect(2),
                  ),
                  const SizedBox(width: _navBarGap),
                  _NavBarItem(
                    icon: moreOpen ? AppIcons.unfoldLess : AppIcons.unfoldMore,
                    tooltip: AppStrings.moreOptions,
                    selected: moreOpen,
                    onTap: onToggleMore,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavBarItem extends StatelessWidget {
  const _NavBarItem({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: selected ? scheme.secondaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(_navBarItemHeight / 2),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(_navBarItemHeight / 2),
          onTap: onTap,
          hoverColor: scheme.onSurface.withValues(alpha: 0.06),
          child: SizedBox(
            width: _navBarItemWidth,
            height: _navBarItemHeight,
            child: Icon(
              icon,
              size: 22,
              color: selected
                  ? scheme.onSurface
                  : scheme.onSurface.withValues(alpha: 0.78),
            ),
          ),
        ),
      ),
    );
  }
}

class _MoreMenuPanel extends StatelessWidget {
  const _MoreMenuPanel({
    super.key,
    required this.width,
    required this.maxHeight,
    required this.selectedTab,
    required this.onSelectTab,
    required this.onOpenStorage,
    required this.onOpenDisplay,
    required this.onManageAuthors,
    required this.onManageTags,
    required this.onManageCollections,
    required this.onOpenSettings,
    required this.onOpenAbout,
  });

  final double width;
  final double maxHeight;
  final int selectedTab;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onOpenStorage;
  final VoidCallback onOpenDisplay;
  final VoidCallback onManageAuthors;
  final VoidCallback onManageTags;
  final VoidCallback onManageCollections;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenAbout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = AppSurfaces.of(context);
    final radius = BorderRadius.circular(20);

    Widget item({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
      bool selected = false,
    }) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        child: Material(
          color: selected ? scheme.secondaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap,
            hoverColor: scheme.onSurface.withValues(alpha: 0.06),
            child: SizedBox(
              height: 44,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Icon(icon, size: 20, color: scheme.onSurface),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurface,
                          fontSize: 15,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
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

    return SizedBox(
      width: width,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: surfaces.glassPanelShadow,
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: AppSurfaces.glassPanelBlur,
                  sigmaY: AppSurfaces.glassPanelBlur,
                ),
                child: Material(
                  color: surfaces.glassPanel,
                  shape: RoundedRectangleBorder(
                    borderRadius: radius,
                    side: BorderSide(
                      color: surfaces.glassPanelBorder,
                      width: 0.6,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Tooltip(
                                message: AppStrings.libraryStorageSection,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: onOpenStorage,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 4,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 28,
                                          height: 28,
                                          decoration: BoxDecoration(
                                            color: scheme.primary,
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            AppIcons.book,
                                            size: 16,
                                            color: scheme.onPrimary,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            AppStrings.appTitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                        const SizedBox(width: 2),
                                        Icon(
                                          AppIcons.chevronDown,
                                          size: 16,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Tooltip(
                              message: AppStrings.displayControls,
                              child: Material(
                                color: scheme.surfaceContainerHighest,
                                shape: const CircleBorder(),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: onOpenDisplay,
                                  child: SizedBox(
                                    width: 36,
                                    height: 36,
                                    child: Icon(
                                      AppIcons.sort,
                                      size: 20,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Divider(
                        height: 0.6,
                        thickness: 0.6,
                        color: scheme.outlineVariant,
                      ),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              item(
                                icon: AppIcons.library,
                                label: AppStrings.libraryTitle,
                                selected: selectedTab == 0,
                                onTap: () => onSelectTab(0),
                              ),
                              item(
                                icon: AppIcons.search,
                                label: AppStrings.searchTab,
                                selected: selectedTab == 1,
                                onTap: () => onSelectTab(1),
                              ),
                              item(
                                icon: AppIcons.graph,
                                label: AppStrings.statistics,
                                selected: selectedTab == 2,
                                onTap: () => onSelectTab(2),
                              ),
                              const SizedBox(height: 4),
                              Divider(
                                height: 0.6,
                                thickness: 0.6,
                                color: scheme.outlineVariant,
                                indent: 12,
                                endIndent: 12,
                              ),
                              const SizedBox(height: 4),
                              item(
                                icon: AppIcons.authors,
                                label: AppStrings.manageAuthors,
                                onTap: onManageAuthors,
                              ),
                              item(
                                icon: AppIcons.tags,
                                label: AppStrings.manageTags,
                                onTap: onManageTags,
                              ),
                              item(
                                icon: AppIcons.collections,
                                label: AppStrings.manageCollections,
                                onTap: onManageCollections,
                              ),
                              item(
                                icon: AppIcons.settings,
                                label: AppStrings.settings,
                                onTap: onOpenSettings,
                              ),
                              item(
                                icon: AppIcons.info,
                                label: AppStrings.about,
                                onTap: onOpenAbout,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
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
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: GlassSurface(
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 28,
                ),
                decoration: BoxDecoration(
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
              size: 64,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              AppStrings.noResultsTitle,
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              AppStrings.noResultsBody,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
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
            Icon(icon, size: 64, color: theme.colorScheme.outline),
            const SizedBox(height: 16),
            Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 14,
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
  const _ContinueReadingRow({
    required this.books,
    required this.rootDirectory,
    required this.coverOnly,
    required this.onOpen,
    required this.onMenu,
    required this.bookSyncStatus,
    this.selectedIds = const <String>{},
    this.onToggleSelection,
    this.onLongPress,
  });

  final List<BookRecord> books;
  final Directory rootDirectory;
  final bool coverOnly;
  final ValueChanged<BookRecord> onOpen;
  final Future<void> Function(BuildContext, Offset, BookRecord) onMenu;
  final BookSyncStatus Function(BookRecord) bookSyncStatus;
  final Set<String> selectedIds;
  final ValueChanged<BookRecord>? onToggleSelection;
  final ValueChanged<BookRecord>? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = AppSurfaces.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth =
            ((constraints.maxWidth - 16 * 2 - 12 * 2 - _gridSpacing * 2) / 3)
                .clamp(88.0, 140.0)
                .toDouble();
        final coverHeight = (cardWidth - _cardPadding * 2) * 1.45;
        final cardHeight =
            coverHeight +
            _cardPadding * 2 +
            (coverOnly ? _cardCoverOnlyTextHeight : _cardTextHeight);
        final coverCacheHeight =
            (coverHeight * MediaQuery.devicePixelRatioOf(context)).ceil();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: surfaces.surface1,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: surfaces.hairline, width: 0.6),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    child: Row(
                      children: [
                        Icon(AppIcons.book, size: 18, color: scheme.primary),
                        const SizedBox(width: 8),
                        Text(
                          AppStrings.continueReading,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: scheme.onSurface,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: cardHeight,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      scrollDirection: Axis.horizontal,
                      itemCount: books.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(width: _gridSpacing),
                      itemBuilder: (context, index) {
                        final book = books[index];
                        return SizedBox(
                          width: cardWidth,
                          child: _BookCard(
                            book: book,
                            rootDirectory: rootDirectory,
                            coverOnly: coverOnly,
                            syncStatus: bookSyncStatus(book),
                            coverCacheHeight: coverCacheHeight,
                            selected: selectedIds.contains(book.id),
                            selectionMode: selectedIds.isNotEmpty,
                            onTap: () => selectedIds.isNotEmpty
                                ? onToggleSelection?.call(book)
                                : onOpen(book),
                            onLongPress: () => onLongPress?.call(book),
                            onMenu: onMenu,
                          ),
                        );
                      },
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
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(
                AppStrings.emptyLibraryBody,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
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
const double _gridSpacing = 12;
const double _gridMinTileWidth = 96;
const int _gridMaxColumns = 8;
const double _cardPadding = 4;
const double _cardCoverRadius = 10;
const double _cardTextHeight = 114;
const double _cardCoverOnlyTextHeight = 24;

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
    required this.bookSyncStatus,
    this.selectedIds = const <String>{},
    this.onToggleSelection,
    this.onLongPress,
  });

  final List<BookRecord> books;
  final Directory rootDirectory;
  final int columns;
  final bool coverOnly;
  final ValueChanged<BookRecord> onOpen;
  final Future<void> Function(BuildContext, Offset, BookRecord) onMenu;
  final BookSyncStatus Function(BookRecord) bookSyncStatus;
  final Set<String> selectedIds;
  final ValueChanged<BookRecord>? onToggleSelection;
  final ValueChanged<BookRecord>? onLongPress;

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
    final coverHeight = (actualWidth - _cardPadding * 2) * 1.45;
    final coverCacheHeight =
        (coverHeight * MediaQuery.devicePixelRatioOf(context)).ceil();

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(
        _gridHorizontalPadding,
        12,
        _gridHorizontalPadding,
        120,
      ),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: count,
          crossAxisSpacing: _gridSpacing,
          mainAxisSpacing: _gridSpacing,
          mainAxisExtent:
              coverHeight +
              _cardPadding * 2 +
              (coverOnly ? _cardCoverOnlyTextHeight : _cardTextHeight),
        ),
        delegate: SliverChildBuilderDelegate((context, index) {
          final book = books[index];
          return _BookCard(
            book: book,
            rootDirectory: rootDirectory,
            coverOnly: coverOnly,
            syncStatus: bookSyncStatus(book),
            coverCacheHeight: coverCacheHeight,
            selected: selectedIds.contains(book.id),
            selectionMode: selectedIds.isNotEmpty,
            onTap: () => selectedIds.isNotEmpty
                ? onToggleSelection?.call(book)
                : onOpen(book),
            onLongPress: () => onLongPress?.call(book),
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
    this.selectedIds = const <String>{},
    this.onToggleSelection,
    this.onLongPress,
    this.sliver = false,
  });

  final List<BookRecord> books;
  final Directory rootDirectory;
  final double rowSize;
  final ValueChanged<BookRecord> onOpen;
  final Future<void> Function(BuildContext, Offset, BookRecord) onMenu;
  final Set<String> selectedIds;
  final ValueChanged<BookRecord>? onToggleSelection;
  final ValueChanged<BookRecord>? onLongPress;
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
      final selected = selectedIds.contains(book.id);
      final selectionMode = selectedIds.isNotEmpty;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SizedBox(
          height: height + 12,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPressStart: (_) => onLongPress?.call(book),
            onSecondaryTapDown: (details) =>
                onMenu(context, details.globalPosition, book),
            child: Semantics(
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => selectionMode
                    ? onToggleSelection?.call(book)
                    : onOpen(book),
                child: Container(
                  decoration: selected
                      ? BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                        )
                      : null,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          width: height * 0.68,
                          height: height,
                          child:
                              coverPath != null && File(coverPath).existsSync()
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
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _authorLabel(book),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 12.5,
                              ),
                            ),
                            if (book.progress > 0) ...[
                              const SizedBox(height: 4),
                              LinearProgressIndicator(
                                value: book.progress.clamp(0.0, 1.0),
                                minHeight: 3,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (selected)
                        Icon(
                          AppIcons.checkCircle,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                      if (book.cloudOnly) ...[
                        const SizedBox(width: 4),
                        Tooltip(
                          message: AppStrings.googleDriveCloudOnly,
                          child: Icon(
                            AppIcons.cloudDownload,
                            size: 16,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                      const SizedBox(width: 4),
                      _StatusPill(status: book.status),
                      const SizedBox(width: 4),
                      Builder(
                        builder: (buttonContext) => IconButton(
                          tooltip: AppStrings.bookMenuTooltip,
                          icon: const Icon(AppIcons.more, size: 20),
                          onPressed: () => onMenu(
                            buttonContext,
                            _menuButtonOffset(buttonContext),
                            book,
                          ),
                          style: IconButton.styleFrom(
                            foregroundColor: theme.colorScheme.onSurfaceVariant,
                            fixedSize: const Size(32, 32),
                            minimumSize: const Size(32, 32),
                            maximumSize: const Size(32, 32),
                            padding: EdgeInsets.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: const CircleBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (sliver) {
      return SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(row, childCount: books.length),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      itemCount: books.length,
      itemBuilder: row,
    );
  }
}

List<PopupMenuEntry<String>> _bookMenuEntries({
  required bool synced,
  bool cloudOnly = false,
}) => [
  const PopupMenuItem(
    value: 'details',
    child: ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(AppIcons.info),
      title: Text(AppStrings.details),
    ),
  ),
  if (cloudOnly)
    const PopupMenuItem(
      value: 'download',
      child: ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(AppIcons.download),
        title: Text(AppStrings.googleDriveDownload),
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
  const PopupMenuItem(
    value: 'author',
    child: ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(AppIcons.authors),
      title: Text(AppStrings.addAuthorAction),
    ),
  ),
  PopupMenuItem(
    value: 'sync',
    child: ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(synced ? AppIcons.checkCircle : AppIcons.cloud),
      title: Text(
        synced
            ? AppStrings.googleDriveSyncBookActionOff
            : AppStrings.googleDriveSyncBookActionOn,
      ),
    ),
  ),
  const PopupMenuItem(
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
    this.syncStatus = BookSyncStatus.notSelected,
    this.coverCacheHeight,
    this.selected = false,
    this.selectionMode = false,
    this.onLongPress,
  });

  final BookRecord book;
  final Directory rootDirectory;
  final bool coverOnly;
  final BookSyncStatus syncStatus;
  final VoidCallback onTap;
  final Future<void> Function(BuildContext, Offset, BookRecord) onMenu;
  final int? coverCacheHeight;
  final bool selected;
  final bool selectionMode;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = AppSurfaces.of(context);
    final coverPath = book.coverRelativePath == null
        ? null
        : p.join(rootDirectory.path, book.coverRelativePath!);
    final author = _authorLabel(book);
    final progress = book.progress.clamp(0.0, 1.0);
    final statusColors = AppStatusColors.of(context);
    final progressColor = switch (book.status) {
      'reading' => statusColors.readingForeground,
      'finished' => statusColors.finishedForeground,
      'abandoned' => statusColors.abandonedForeground,
      _ => statusColors.unreadForeground,
    };

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPressStart: (details) {
        if (onLongPress != null) {
          onLongPress!();
        } else {
          onMenu(context, details.globalPosition, book);
        }
      },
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
                      side: BorderSide(
                        color: selected
                            ? theme.colorScheme.primary
                            : surfaces.hairline,
                        width: selected ? 2 : 0.6,
                      ),
                    ),
                    child: Semantics(
                      button: true,
                      child: InkWell(
                        onTap: onTap,
                        child: Padding(
                          padding: const EdgeInsets.all(_cardPadding),
                          child:
                              coverPath != null && File(coverPath).existsSync()
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    _cardCoverRadius,
                                  ),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(
                                        _cardCoverRadius,
                                      ),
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
                              : ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    _cardCoverRadius,
                                  ),
                                  child: const _CoverPlaceholder(),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: _SyncBadge(
                    status: syncStatus,
                    cloudOnly: book.cloudOnly,
                  ),
                ),
                if (selected)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        AppIcons.check,
                        size: 14,
                        color: Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Builder(
                    builder: (buttonContext) => IconButton(
                      tooltip: AppStrings.bookMenuTooltip,
                      icon: const Icon(AppIcons.more, size: 18),
                      onPressed: () => onMenu(
                        buttonContext,
                        _menuButtonOffset(buttonContext),
                        book,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: surfaces.surface2,
                        foregroundColor: theme.colorScheme.onSurface,
                        fixedSize: const Size(32, 32),
                        minimumSize: const Size(32, 32),
                        maximumSize: const Size(32, 32),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: const CircleBorder(),
                        side: BorderSide(color: surfaces.hairline, width: 0.6),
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
              child: Text(
                progress > 0 ? '${(progress * 100).round()}%' : '0%',
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: progressColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          if (!coverOnly) ...[
            const SizedBox(height: 8),
            Text(
              book.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w500,
              ),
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
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: progress > 0
                  ? Text(
                      '${(progress * 100).round()}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: progressColor,
                        fontWeight: FontWeight.w600,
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
                color: progressColor,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Small permanent sync mark on the cover: a check circle when synced,
/// otherwise a muted cloud.
class _SyncBadge extends StatelessWidget {
  const _SyncBadge({required this.status, this.cloudOnly = false});

  final BookSyncStatus status;
  final bool cloudOnly;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (cloudOnly) {
      const label = AppStrings.googleDriveCloudOnly;
      return Tooltip(
        message: label,
        child: Semantics(
          label: label,
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: scheme.primary,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              AppIcons.cloudDownload,
              size: 13,
              color: scheme.onPrimary,
            ),
          ),
        ),
      );
    }
    final synced = status == BookSyncStatus.synced;
    final syncing = status == BookSyncStatus.syncing;
    final icon = synced
        ? AppIcons.checkCircle
        : syncing
        ? AppIcons.sync
        : AppIcons.cloud;
    final label = switch (status) {
      BookSyncStatus.synced => AppStrings.googleDriveSyncBookOn,
      BookSyncStatus.syncing => AppStrings.googleDriveSyncBookSyncing,
      BookSyncStatus.waiting => AppStrings.googleDriveSyncBookWaiting,
      BookSyncStatus.failed => AppStrings.googleDriveSyncBookFailed,
      BookSyncStatus.notConnected => AppStrings.googleDriveSyncBookNotConnected,
      BookSyncStatus.notSelected => AppStrings.googleDriveSyncBookOff,
    };
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        child: Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: synced || syncing
                ? scheme.primary
                : scheme.surfaceContainerHighest.withValues(alpha: 0.92),
            shape: BoxShape.circle,
            border: synced || syncing
                ? null
                : Border.all(color: scheme.outlineVariant, width: 0.6),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 13,
            color: synced || syncing
                ? scheme.onPrimary
                : scheme.onSurfaceVariant,
          ),
        ),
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
    final surfaces = AppSurfaces.of(context);
    final foreground = importing || enabled
        ? scheme.onSurface
        : scheme.onSurface.withValues(alpha: 0.38);
    final onTap = importing ? null : (enabled ? onPressed : null);

    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: surfaces.glassShadow,
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: AppSurfaces.glassBlur,
            sigmaY: AppSurfaces.glassBlur,
          ),
          child: Material(
            color: surfaces.glassFill,
            shape: CircleBorder(
              side: BorderSide(color: surfaces.glassBorder, width: 0.6),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: _fabSize,
                height: _fabSize,
                child: importing
                    ? Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              foreground,
                            ),
                          ),
                        ),
                      )
                    : AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        transitionBuilder: (child, animation) =>
                            RotationTransition(
                              turns: Tween<double>(
                                begin: 0.75,
                                end: 1,
                              ).animate(animation),
                              child: FadeTransition(
                                opacity: animation,
                                child: child,
                              ),
                            ),
                        child: Icon(
                          open ? AppIcons.close : AppIcons.add,
                          key: ValueKey(open),
                          color: foreground,
                          size: 24,
                        ),
                      ),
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
    final enabled = onPressed != null;
    final foreground = enabled
        ? scheme.onSurface
        : scheme.onSurface.withValues(alpha: 0.38);

    return GlassSurface(
      compact: true,
      borderRadius: BorderRadius.circular(28),
      child: Material(
        type: MaterialType.transparency,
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

class _LibraryLoading extends StatelessWidget {
  const _LibraryLoading();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Semantics(
          liveRegion: true,
          label: AppStrings.loadingLibrary,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(AppIcons.book, size: 64, color: scheme.outline),
              const SizedBox(height: 16),
              Text(
                AppStrings.appTitle,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppStrings.loadingLibrary,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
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
