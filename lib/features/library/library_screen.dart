import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;
import 'package:path/path.dart' as p;

import '../../core/app_icons.dart';
import '../../core/app_status_colors.dart';
import '../../core/external_imports.dart';
import '../../core/m3_surface.dart';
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
import '../../core/m3_switch_tile.dart';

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

/// The home screen: the local library with books, tags, collections, series,
/// and authors tabs, plus search, filters, view modes, import, and open actions.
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
  int _importTotal = 0;
  int _importDone = 0;
  StreamSubscription<ExternalImportRequest>? _externalImportsSub;
  final List<ExternalImportRequest> _queuedExternalImports = [];

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  int _tabIndex = 0;
  int _libraryTabIndex = 0;
  final ScrollController _libraryScrollController = ScrollController();
  final Set<String> _selectedBookIds = {};

  bool get _selectionMode => _selectedBookIds.isNotEmpty;
  String? _statusFilter;
  BookFormat? _formatFilter;
  ({String id, String name})? _collectionScope;
  String? _tagScope;
  String? _authorScope;
  String? _seriesScope;

  LibraryFilter get _filter => LibraryFilter(
    status: _statusFilter,
    format: _formatFilter,
    collectionId: _collectionScope?.id,
    tag: _tagScope,
    author: _authorScope,
    series: _seriesScope,
  );

  /// Lowercase search haystack per book id, computed once per book instance
  /// so every keystroke/filter change reuses it instead of rebuilding strings.
  final Map<String, String> _bookHaystacks = {};
  List<BookRecord>? _haystackSource;

  /// Cached browse entries for the tags, collections, series, and authors
  /// library tabs, refreshed only when the books list instance changes.
  List<BookRecord>? _browseSource;
  List<({String id, String name, int count})>? _tagEntries;
  List<({String id, String name, int position})>? _collectionEntries;
  List<({String id, String name, String sortName, int count})>? _authorEntries;
  List<({String name, int count})>? _seriesEntries;

  void _refreshBrowseEntries(List<BookRecord> books) {
    if (identical(_browseSource, books)) return;
    _browseSource = books;
    final repository = _store?.repository;
    _tagEntries = repository?.listTags();
    _collectionEntries = repository?.listCollections();
    _authorEntries = repository?.listAuthors();
    final seriesCounts = <String, int>{};
    for (final book in books) {
      final series = book.seriesName?.trim();
      if (series == null || series.isEmpty) continue;
      seriesCounts.update(series, (count) => count + 1, ifAbsent: () => 1);
    }
    final seriesEntries = [
      for (final entry in seriesCounts.entries)
        (name: entry.key, count: entry.value),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _seriesEntries = seriesEntries;
  }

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
          M3EButton.text(
            onPressed: () => Navigator.of(dialogContext).pop('default'),
            child: const Text(AppStrings.keepDefault),
          ),
          M3EButton.filled(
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
          M3EButton.text(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          M3EButton.filled(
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
    });
  }

  void _closeMoreMenu() {}

  Widget _sheetTitle(BuildContext context, String title) {
    final theme = Theme.of(context);
    return Text(
      title,
      style: theme.textTheme.headlineSmall?.copyWith(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
    );
  }

  Widget _sheetSectionHeader(
    BuildContext context,
    String label, {
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  Widget _sheetCard(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    int? count,
    bool selected = false,
    bool first = false,
    bool last = false,
    bool radio = false,
    bool showChevron = true,
    bool dangerous = false,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = dangerous
        ? scheme.error
        : selected
        ? scheme.onPrimaryContainer
        : scheme.onSurface;
    final iconForeground = dangerous
        ? scheme.error
        : selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    final trailingColor = dangerous
        ? scheme.error
        : selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    return M3ECard(
      variant: M3ECardVariant.filled,
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(last ? 8 : 16),
        bottom: Radius.circular(first ? 8 : 16),
      ),
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: selected
                      ? scheme.onPrimaryContainer.withValues(alpha: 0.12)
                      : scheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: iconForeground),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: foreground,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 8),
                Text(
                  '$count',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: selected
                        ? scheme.onPrimaryContainer.withValues(alpha: 0.8)
                        : scheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              if (radio || selected || showChevron) ...[
                const SizedBox(width: 8),
                if (radio)
                  Icon(
                    selected
                        ? AppIcons.radioSelected
                        : AppIcons.radioUnselected,
                    size: 18,
                    color: trailingColor,
                  )
                else if (selected)
                  Icon(AppIcons.check, size: 18, color: trailingColor)
                else if (showChevron)
                  Icon(AppIcons.chevronRight, size: 18, color: trailingColor),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openMoreSheet() async {
    FocusScope.of(context).unfocus();
    await showM3Sheet<void>(
      context: context,
      isScrollControlled: true,
      initialValue: M3EBottomSheetValue.fullScreen,
      builder: (sheetContext) {
        void closeAnd(VoidCallback action) {
          Navigator.of(sheetContext).pop();
          action();
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _sheetTitle(sheetContext, AppStrings.more),
                _sheetSectionHeader(sheetContext, AppStrings.libraryTitle),
                _sheetCard(
                  sheetContext,
                  icon: AppIcons.library,
                  label: AppStrings.libraryTitle,
                  selected: _tabIndex == 0,
                  first: true,
                  onTap: () => closeAnd(() => _selectTab(0)),
                ),
                const SizedBox(height: 8),
                _sheetCard(
                  sheetContext,
                  icon: AppIcons.search,
                  label: AppStrings.searchTab,
                  selected: _tabIndex == 1,
                  onTap: () => closeAnd(() => _selectTab(1)),
                ),
                const SizedBox(height: 8),
                _sheetCard(
                  sheetContext,
                  icon: AppIcons.graph,
                  label: AppStrings.statistics,
                  selected: _tabIndex == 2,
                  last: true,
                  onTap: () => closeAnd(() => _selectTab(2)),
                ),
                _sheetSectionHeader(sheetContext, AppStrings.manageSection),
                _sheetCard(
                  sheetContext,
                  icon: AppIcons.authors,
                  label: AppStrings.manageAuthors,
                  first: true,
                  onTap: () => closeAnd(_manageAuthors),
                ),
                const SizedBox(height: 8),
                _sheetCard(
                  sheetContext,
                  icon: AppIcons.tags,
                  label: AppStrings.manageTags,
                  onTap: () => closeAnd(_manageTags),
                ),
                const SizedBox(height: 8),
                _sheetCard(
                  sheetContext,
                  icon: AppIcons.collections,
                  label: AppStrings.manageCollections,
                  onTap: () => closeAnd(_manageCollections),
                ),
                const SizedBox(height: 8),
                _sheetCard(
                  sheetContext,
                  icon: AppIcons.storage,
                  label: AppStrings.libraryStorageSection,
                  last: true,
                  onTap: () => closeAnd(_openStorageSettings),
                ),
                _sheetSectionHeader(sheetContext, AppStrings.appSection),
                _sheetCard(
                  sheetContext,
                  icon: AppIcons.settings,
                  label: AppStrings.settings,
                  first: true,
                  onTap: () => closeAnd(_openSettings),
                ),
                const SizedBox(height: 8),
                _sheetCard(
                  sheetContext,
                  icon: AppIcons.info,
                  label: AppStrings.about,
                  last: true,
                  onTap: () => closeAnd(_openAbout),
                ),
              ],
            ),
          ),
        );
      },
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
          M3EButton.text(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          M3EButton.filled(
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
                      child: M3ETextField(
                        controller: newName,
                        label: AppStrings.newCollection,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            M3EButton.text(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(AppStrings.cancel),
            ),
            M3EButton.filled(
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
                        M3EChip(
                          label: tag,
                          type: M3EChipType.input,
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
                      child: M3ETextField(
                        controller: input,
                        label: AppStrings.tagHint,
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
                    M3EButton.filled(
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
            M3EButton.text(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(AppStrings.cancel),
            ),
            M3EButton.filled(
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
                        M3EChip(
                          label: author,
                          type: M3EChipType.input,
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
                      child: M3ETextField(
                        controller: input,
                        label: AppStrings.newAuthor,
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
                    M3EButton.filled(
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
            M3EButton.text(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(AppStrings.cancel),
            ),
            M3EButton.filled(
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

  void _selectScope({String? status, BookFormat? format}) {
    setState(() {
      _statusFilter = status;
      _formatFilter = format;
    });
  }

  void _clearScope() => _selectScope();

  void _selectLibraryTab(int index) {
    setState(() => _libraryTabIndex = index);
  }

  /// Opens the books tab narrowed to one tag, collection, series, or author.
  void _openBrowseScope({
    ({String id, String name})? collection,
    String? tag,
    String? author,
    String? series,
  }) {
    setState(() {
      _collectionScope = collection;
      _tagScope = tag;
      _authorScope = author;
      _seriesScope = series;
      _libraryTabIndex = 0;
    });
  }

  bool get _hasScope =>
      _statusFilter != null ||
      _formatFilter != null ||
      _collectionScope != null ||
      _tagScope != null ||
      _authorScope != null ||
      _seriesScope != null;

  String? _scopeLabel() {
    final labels = <String>[
      if (_statusFilter != null)
        _statusOptions
            .firstWhere(
              (option) => option.$1 == _statusFilter,
              orElse: () => _statusOptions.first,
            )
            .$2,
      if (_formatFilter != null) _formatFilter!.label,
      if (_collectionScope != null)
        AppStrings.collectionScope(_collectionScope!.name),
      if (_tagScope != null) AppStrings.tagScope(_tagScope!),
      if (_authorScope != null) AppStrings.authorScope(_authorScope!),
      if (_seriesScope != null) AppStrings.seriesScope(_seriesScope!),
    ];
    if (labels.isEmpty) return null;
    return labels.join(' · ');
  }

  /// Width the book grid actually lays out in: the window minus the
  /// navigation rail when it is shown.
  double _gridContentWidth(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    var available = width;
    if (width >= 600) {
      available -= width >= 1200 ? 220 : 96;
    }
    return available;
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
                  M3ESlider(
                    value: isGrid ? gridValue : listValue,
                    min: isGrid ? 1 : 48,
                    max: isGrid ? maxColumns.toDouble() : 140,
                    divisions: isGrid
                        ? (maxColumns > 1 ? maxColumns - 1 : null)
                        : 23,
                    label: isGrid
                        ? '${gridValue.round()}'
                        : '${prefs.listSize.round()}',
                    size: M3ESliderSize.s,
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
                    M3SwitchTile(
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
              M3EButton.text(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text(AppStrings.close),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openLibraryOptionsSheet() async {
    FocusScope.of(context).unfocus();
    await showM3Sheet<void>(
      context: context,
      isScrollControlled: true,
      initialValue: M3EBottomSheetValue.fullScreen,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final prefs = widget.settings.libraryPrefs;
            final isGrid = prefs.viewMode == 'grid';
            final allBooks = _store?.books ?? const <BookRecord>[];
            final statusCounts = <String, int>{};
            final formatCounts = <BookFormat, int>{};
            for (final book in allBooks) {
              statusCounts.update(book.status, (v) => v + 1, ifAbsent: () => 1);
              formatCounts.update(book.format, (v) => v + 1, ifAbsent: () => 1);
            }
            void select(VoidCallback change) {
              change();
              setSheetState(() {});
            }

            return SafeArea(
              child: DefaultTabController(
                length: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: _sheetTitle(
                              context,
                              AppStrings.filterAndSort,
                            ),
                          ),
                          if (_hasScope)
                            M3EButton.text(
                              onPressed: () => select(_clearScope),
                              child: const Text(AppStrings.clear),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    TabBar(
                      tabs: const [
                        Tab(text: AppStrings.filterTab),
                        Tab(text: AppStrings.sortTab),
                        Tab(text: AppStrings.displayTab),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _sheetSectionHeader(
                                  context,
                                  AppStrings.statusFilter,
                                ),
                                for (
                                  var i = 0;
                                  i < _statusOptions.length;
                                  i++
                                ) ...[
                                  if (i > 0) const SizedBox(height: 8),
                                  _sheetCard(
                                    context,
                                    icon: _statusOptions[i].$3,
                                    label: _statusOptions[i].$2,
                                    count:
                                        statusCounts[_statusOptions[i].$1] ?? 0,
                                    selected:
                                        _statusFilter == _statusOptions[i].$1,
                                    first: i == 0,
                                    last: i == _statusOptions.length - 1,
                                    radio: true,
                                    onTap: () => select(
                                      () => _selectScope(
                                        status: _statusOptions[i].$1,
                                      ),
                                    ),
                                  ),
                                ],
                                _sheetSectionHeader(
                                  context,
                                  AppStrings.formatFilter,
                                ),
                                for (
                                  var i = 0;
                                  i < BookFormat.values.length;
                                  i++
                                ) ...[
                                  if (i > 0) const SizedBox(height: 8),
                                  _sheetCard(
                                    context,
                                    icon: switch (BookFormat.values[i]) {
                                      BookFormat.epub => AppIcons.formatEpub,
                                      BookFormat.pdf => AppIcons.formatPdf,
                                      BookFormat.text => AppIcons.formatText,
                                    },
                                    label: BookFormat.values[i].label,
                                    count:
                                        formatCounts[BookFormat.values[i]] ?? 0,
                                    selected:
                                        _formatFilter == BookFormat.values[i],
                                    first: i == 0,
                                    last: i == BookFormat.values.length - 1,
                                    radio: true,
                                    onTap: () => select(
                                      () => _selectScope(
                                        format: BookFormat.values[i],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _sheetSectionHeader(context, AppStrings.sortBy),
                                for (
                                  var i = 0;
                                  i < _sortOptions.length;
                                  i++
                                ) ...[
                                  if (i > 0) const SizedBox(height: 8),
                                  _sheetCard(
                                    context,
                                    icon: AppIcons.sort,
                                    label: _sortOptions[i].$2,
                                    selected: prefs.sort == _sortOptions[i].$1,
                                    first: i == 0,
                                    last: i == _sortOptions.length - 1,
                                    radio: true,
                                    onTap: () {
                                      widget.settings.setLibrarySort(
                                        _sortOptions[i].$1,
                                      );
                                      setSheetState(() {});
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                          SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _sheetCard(
                                  context,
                                  icon: isGrid
                                      ? AppIcons.viewList
                                      : AppIcons.viewGrid,
                                  label: isGrid
                                      ? AppStrings.listView
                                      : AppStrings.gridView,
                                  first: true,
                                  onTap: () {
                                    _toggleViewMode();
                                    setSheetState(() {});
                                  },
                                ),
                                const SizedBox(height: 8),
                                _sheetCard(
                                  context,
                                  icon: AppIcons.viewSize,
                                  label: AppStrings.viewSize,
                                  last: true,
                                  onTap: () {
                                    Navigator.of(sheetContext).pop();
                                    _openSizeDialog();
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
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
    return M3EIconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      variant: M3EIconButtonVariant.tonal,
      size: M3EIconButtonSize.md,
      icon: Icon(icon, size: 24),
    );
  }

  PreferredSizeWidget _appBar(
    BuildContext context, {
    required bool hasLibrary,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final title = switch (_tabIndex) {
      0 => AppStrings.libraryTitle,
      1 => AppStrings.searchTab,
      _ => AppStrings.statistics,
    };
    final isLibraryTab = _tabIndex == 0 && !_selectionMode;
    final actions = <Widget>[
      if (_importing && _tabIndex == 0)
        const SizedBox(
          width: 36,
          height: 36,
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: M3EProgressIndicator.circular(strokeWidth: 2),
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
          tooltip: AppStrings.filterAndSort,
          icon: AppIcons.tune,
          onPressed: () {
            _closeMoreMenu();
            _openLibraryOptionsSheet();
          },
        ),
    ];
    return M3EAppBar.top(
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
          : null,
      backgroundColor: _tabIndex == 0
          ? scheme.surfaceContainerHigh
          : scheme.surface,
      title: Text(
        _selectionMode
            ? AppStrings.selectedBooksCount(_selectedBookIds.length)
            : title,
        style: isLibraryTab
            ? theme.textTheme.headlineLarge?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              )
            : null,
      ),
      actions: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          actions[i],
        ],
      ],
    );
  }

  static int? _badgeCount(List<Object?>? entries) =>
      entries == null || entries.isEmpty ? null : entries.length;

  Widget _libraryTabBar(BuildContext context) {
    final tabs = [
      (label: AppStrings.booksTab, count: null),
      (label: AppStrings.tagsTab, count: _badgeCount(_tagEntries)),
      (
        label: AppStrings.collectionsTab,
        count: _badgeCount(_collectionEntries),
      ),
      (label: AppStrings.seriesTab, count: _badgeCount(_seriesEntries)),
      (label: AppStrings.authorsTab, count: _badgeCount(_authorEntries)),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            M3EButton.filled(
              onPressed: () => _selectLibraryTab(i),
              isSelected: _libraryTabIndex == i,
              size: M3EButtonSize.sm,
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(tabs[i].label),
                  if (tabs[i].count != null) ...[
                    const SizedBox(width: 6),
                    Text(
                      '${tabs[i].count}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _libraryTab(BuildContext context) {
    final store = _store;
    final allBooks = store?.books ?? const <BookRecord>[];
    final scheme = Theme.of(context).colorScheme;
    _refreshHaystacks(allBooks);
    _refreshBrowseEntries(allBooks);

    return M3ETheme(
      data: M3ETheme.of(context).copyWith(
        tabTheme: M3ETheme.of(context).tabTheme.copyWith(labelMaxLines: 1),
      ),
      child: ColoredBox(
        color: scheme.surfaceContainerHigh,
        child: Column(
          children: [
            _libraryTabBar(context),
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                child: ColoredBox(
                  color: scheme.surface,
                  child: CustomScrollView(
                    controller: _libraryScrollController,
                    slivers: [
                      ...switch (_libraryTabIndex) {
                        0 => _booksSlivers(context, books: allBooks),
                        1 => _browseSlivers(
                          context,
                          icon: AppIcons.tags,
                          emptyText: AppStrings.noTags,
                          entries: [
                            for (final tag
                                in _tagEntries ??
                                    const <
                                      ({String id, String name, int count})
                                    >[])
                              (
                                label: tag.name,
                                count: tag.count,
                                onTap: () => _openBrowseScope(tag: tag.name),
                              ),
                          ],
                        ),
                        2 => _browseSlivers(
                          context,
                          icon: AppIcons.collections,
                          emptyText: AppStrings.noCollections,
                          entries: [
                            for (final collection
                                in _collectionEntries ??
                                    const <
                                      ({
                                        String id,
                                        String name,
                                        int position,
                                      })
                                    >[])
                              (
                                label: collection.name,
                                count: allBooks
                                    .where(
                                      (book) => book.collectionIds.contains(
                                        collection.id,
                                      ),
                                    )
                                    .length,
                                onTap: () => _openBrowseScope(
                                  collection: (
                                    id: collection.id,
                                    name: collection.name,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        3 => _browseSlivers(
                          context,
                          icon: AppIcons.series,
                          emptyText: AppStrings.noSeries,
                          entries: [
                            for (final series
                                in _seriesEntries ??
                                    const <({String name, int count})>[])
                              (
                                label: series.name,
                                count: series.count,
                                onTap: () => _openBrowseScope(
                                  series: series.name,
                                ),
                              ),
                          ],
                        ),
                        _ => _browseSlivers(
                          context,
                          icon: AppIcons.authors,
                          emptyText: AppStrings.noAuthors,
                          entries: [
                            for (final author
                                in _authorEntries ??
                                    const <
                                      ({
                                        String id,
                                        String name,
                                        String sortName,
                                        int count,
                                      })
                                    >[])
                              (
                                label: author.name,
                                count: author.count,
                                onTap: () => _openBrowseScope(
                                  author: author.name,
                                ),
                              ),
                          ],
                        ),
                      },
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _booksSlivers(
    BuildContext context, {
    required List<BookRecord> books,
  }) {
    final theme = Theme.of(context);
    final store = _store;
    final canImport = store != null && !_importing;
    final prefs = widget.settings.libraryPrefs;
    final visible = sortLibraryBooks(
      applyLibraryFilter(books, _filter, bookHaystacks: _bookHaystacks),
      librarySortFromName(prefs.sort),
    );
    final hasLibrary = books.isNotEmpty;
    final scopeLabel = _scopeLabel();
    final continueReading = _filter.activeCount == 0
        ? sortLibraryBooks(books, LibrarySort.recent)
              .where(
                (book) =>
                    book.status == 'reading' ||
                    (book.progress > 0 && book.progress < 1),
              )
              .take(3)
              .toList()
        : const <BookRecord>[];

    return [
      if (_importing)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                M3EProgressIndicator.linear(
                  value: _importTotal > 0 ? _importDone / _importTotal : null,
                  strokeWidth: 4,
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
                M3EButton.text(
                  onPressed: _clearScope,
                  child: const Text(AppStrings.clear),
                ),
              ],
            ),
          ),
        ),
      if (continueReading.isNotEmpty) ...[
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
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(top: 12),
            child: Divider(height: 0.6, thickness: 0.6),
          ),
        ),
      ],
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
    ];
  }

  List<Widget> _browseSlivers(
    BuildContext context, {
    required IconData icon,
    required String emptyText,
    required List<({String label, int count, VoidCallback onTap})> entries,
  }) {
    if (_loading) {
      return const [
        SliverFillRemaining(hasScrollBody: false, child: _LibraryLoading()),
      ];
    }
    if (entries.isEmpty) {
      final scheme = Theme.of(context).colorScheme;
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Text(
              emptyText,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) => Padding(
              padding: EdgeInsets.only(top: index > 0 ? 8 : 0),
              child: _sheetCard(
                context,
                icon: icon,
                label: entries[index].label,
                count: entries[index].count,
                first: index == 0,
                last: index == entries.length - 1,
                onTap: entries[index].onTap,
              ),
            ),
            childCount: entries.length,
          ),
        ),
      ),
    ];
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
          child: M3ESearchBar(
            controller: _searchController,
            focusNode: _searchFocusNode,
            hintText: AppStrings.searchLibraryHint,
            leading: const Icon(AppIcons.search, size: 20),
            trailing: _searchController.text.isEmpty
                ? null
                : [
                    M3EIconButton(
                      icon: const Icon(AppIcons.clear, size: 18),
                      tooltip: AppStrings.clearSearch,
                      variant: M3EIconButtonVariant.standard,
                      size: M3EIconButtonSize.xs,
                      onPressed: _clearSearch,
                    ),
                  ],
            textInputAction: TextInputAction.search,
            expandOnFocus: false,
            onTapOutside: (_) => _searchFocusNode.unfocus(),
            onChanged: (_) => setState(() {}),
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
      return const Center(child: M3EProgressIndicator.circular());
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
    final useRail = width >= 600;
    final railExpanded = width >= 1200;
    final showFab = _tabIndex == 0 && store != null;

    final tabContent = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        _searchFocusNode.unfocus();
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: switch (_tabIndex) {
              0 => _libraryTab(context),
              1 => _searchTab(context),
              _ => _statsTab(context),
            },
          ),
          if (showFab)
            Positioned(
              right: 16,
              bottom: 16,
              child: M3EFabMenu(
                expandIcon: const Icon(AppIcons.add),
                collapseIcon: const Icon(AppIcons.close),
                items: [
                  M3EFabMenuItem(
                    icon: const Icon(AppIcons.folder),
                    label: AppStrings.importFolder,
                    onPressed: canImport ? _addFolder : null,
                  ),
                  M3EFabMenuItem(
                    icon: const Icon(AppIcons.add),
                    label: AppStrings.addBooks,
                    onPressed: canImport ? _addBooks : null,
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    final mainRow = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (useRail)
          M3ENavigationRail(
            type: railExpanded
                ? M3ENavigationRailType.expanded
                : M3ENavigationRailType.collapsed,
            modality: M3ENavigationRailModality.standard,
            sections: const [
              M3ENavigationRailSection(
                destinations: [
                  M3ENavigationRailDestination(
                    icon: Icon(AppIcons.library),
                    label: AppStrings.libraryTitle,
                  ),
                  M3ENavigationRailDestination(
                    icon: Icon(AppIcons.search),
                    label: AppStrings.searchTab,
                  ),
                  M3ENavigationRailDestination(
                    icon: Icon(AppIcons.more),
                    label: AppStrings.more,
                  ),
                ],
              ),
            ],
            selectedIndex: _tabIndex,
            onDestinationSelected: (index) {
              if (index == 2) {
                _openMoreSheet();
              } else {
                _selectTab(index);
              }
            },
            showDivider: true,
          ),
        Expanded(child: tabContent),
      ],
    );

    return Scaffold(
      appBar: _appBar(context, hasLibrary: hasLibrary),
      body: Stack(
        fit: StackFit.expand,
        children: [
          mainRow,
          ValueListenableBuilder<bool>(
            valueListenable: ExternalImports.dragging,
            builder: (context, dragging, _) => dragging
                ? const Positioned.fill(child: _DropTargetOverlay())
                : const SizedBox.shrink(),
          ),
        ],
      ),
      bottomNavigationBar: useRail
          ? null
          : SafeArea(
              top: false,
              left: false,
              right: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: M3ETheme(
                  data: M3ETheme.of(context).copyWith(
                    navigationBarTheme: const _FloatingNavigationBarTheme(),
                  ),
                  child: M3ENavigationBar(
                    autoLayout: false,
                    layout: M3ENavBarLayout.compact,
                    size: M3ENavBarSize.small,
                    shapeFamily: M3ENavBarShapeFamily.round,
                    elevation: 3,
                    safeArea: false,
                    destinations: const [
                      M3ENavigationBarDestination(
                        icon: Icon(AppIcons.library),
                        label: AppStrings.libraryTitle,
                      ),
                      M3ENavigationBarDestination(
                        icon: Icon(AppIcons.search),
                        label: AppStrings.searchTab,
                      ),
                      M3ENavigationBarDestination(
                        icon: Icon(AppIcons.more),
                        label: AppStrings.more,
                      ),
                    ],
                    selectedIndex: _tabIndex,
                    onDestinationSelected: (index) {
                      if (index == 2) {
                        _openMoreSheet();
                      } else {
                        _selectTab(index);
                      }
                    },
                  ),
                ),
              ),
            ),
    );
  }

  BookSyncStatus _bookSyncStatus(BookRecord book) =>
      _sync?.bookStatus(book.id) ?? BookSyncStatus.notSelected;

  Future<void> _showBookMenu(BuildContext context, BookRecord book) async {
    final entries = _bookMenuEntries(
      synced: _sync?.isBookSelected(book.id) ?? false,
      cloudOnly: book.cloudOnly,
    );
    await showM3Sheet<void>(
      context: context,
      builder: (sheetContext) {
        void closeAnd(String action) {
          Navigator.of(sheetContext).pop();
          _runBookAction(action, book);
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _sheetTitle(sheetContext, AppStrings.bookMenuTooltip),
                for (var i = 0; i < entries.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _sheetCard(
                    sheetContext,
                    icon: entries[i].$2,
                    label: entries[i].$3,
                    first: i == 0,
                    last: i == entries.length - 1,
                    showChevron: false,
                    dangerous: entries[i].$4,
                    onTap: () => closeAnd(entries[i].$1),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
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
            child: M3Surface(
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
            M3EButton.filled(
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
  final Future<void> Function(BuildContext, BookRecord) onMenu;
  final BookSyncStatus Function(BookRecord) bookSyncStatus;
  final Set<String> selectedIds;
  final ValueChanged<BookRecord>? onToggleSelection;
  final ValueChanged<BookRecord>? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth =
            ((constraints.maxWidth -
                        _gridHorizontalPadding * 2 -
                        _gridSpacing * 2) /
                    3)
                .clamp(88.0, 140.0)
                .toDouble();
        final coverHeight = cardWidth * 1.45;
        final cardHeight =
            coverHeight +
            (coverOnly ? _cardCoverOnlyTextHeight : _cardTextHeight);
        final coverCacheHeight =
            (coverHeight * MediaQuery.devicePixelRatioOf(context)).ceil();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                _gridHorizontalPadding,
                12,
                _gridHorizontalPadding,
                10,
              ),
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
                padding: const EdgeInsets.symmetric(
                  horizontal: _gridHorizontalPadding,
                ),
                scrollDirection: Axis.horizontal,
                itemCount: books.length,
                separatorBuilder: (_, _) => const SizedBox(width: _gridSpacing),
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
            M3EButton.icon(
              style: M3EButtonStyle.filled,
              onPressed: onAdd,
              icon: importing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: M3EProgressIndicator.circular(strokeWidth: 2),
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
const double _cardCoverRadius = 14;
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
  final Future<void> Function(BuildContext, BookRecord) onMenu;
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
    final coverHeight = actualWidth * 1.45;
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
  final Future<void> Function(BuildContext, BookRecord) onMenu;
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
            onSecondaryTapDown: (_) => onMenu(context, book),
            child: Semantics(
              button: true,
              child: M3ECard(
                variant: M3ECardVariant.filled,
                borderRadius: BorderRadius.circular(16),
                color: selected
                    ? theme.colorScheme.surfaceContainerHighest
                    : null,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                onPressed: () => selectionMode
                    ? onToggleSelection?.call(book)
                    : onOpen(book),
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
                            M3EProgressIndicator.linear(
                              value: book.progress.clamp(0.0, 1.0),
                              strokeWidth: 3,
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
                      M3ETooltip(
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
                      builder: (buttonContext) => M3EIconButton(
                        tooltip: AppStrings.bookMenuTooltip,
                        icon: const Icon(AppIcons.more, size: 20),
                        variant: M3EIconButtonVariant.standard,
                        size: M3EIconButtonSize.xs,
                        onPressed: () => onMenu(buttonContext, book),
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

List<(String, IconData, String, bool)> _bookMenuEntries({
  required bool synced,
  bool cloudOnly = false,
}) => [
  ('details', AppIcons.info, AppStrings.details, false),
  if (cloudOnly)
    ('download', AppIcons.download, AppStrings.googleDriveDownload, false),
  ('edit', AppIcons.edit, AppStrings.editMetadata, false),
  ('status', AppIcons.checkCircle, AppStrings.changeStatus, false),
  ('collection', AppIcons.collections, AppStrings.addToCollection, false),
  ('tag', AppIcons.tags, AppStrings.addTagAction, false),
  ('author', AppIcons.authors, AppStrings.addAuthorAction, false),
  (
    'sync',
    synced ? AppIcons.checkCircle : AppIcons.cloud,
    synced
        ? AppStrings.googleDriveSyncBookActionOff
        : AppStrings.googleDriveSyncBookActionOn,
    false,
  ),
  ('remove', AppIcons.delete, AppStrings.removeBook, true),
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
  final Future<void> Function(BuildContext, BookRecord) onMenu;
  final int? coverCacheHeight;
  final bool selected;
  final bool selectionMode;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          onMenu(context, book);
        }
      },
      onSecondaryTapDown: (details) => onMenu(context, book),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: M3ECard(
                    variant: M3ECardVariant.filled,
                    borderRadius: BorderRadius.circular(_cardCoverRadius),
                    padding: EdgeInsets.zero,
                    onPressed: onTap,
                    border: selected
                        ? BorderSide(color: theme.colorScheme.primary, width: 2)
                        : null,
                    child: coverPath != null && File(coverPath).existsSync()
                        ? Image.file(
                            File(coverPath),
                            cacheHeight: coverCacheHeight,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                            alignment: Alignment.center,
                            errorBuilder: (_, _, _) =>
                                const _CoverPlaceholder(),
                          )
                        : const _CoverPlaceholder(),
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
                    builder: (buttonContext) => M3EIconButton(
                      tooltip: AppStrings.bookMenuTooltip,
                      icon: const Icon(AppIcons.more, size: 18),
                      variant: M3EIconButtonVariant.tonal,
                      size: M3EIconButtonSize.xs,
                      onPressed: () => onMenu(buttonContext, book),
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
              child: M3EProgressIndicator.linear(
                value: progress,
                strokeWidth: 3,
                color: progressColor,
                trackColor: theme.colorScheme.surfaceContainerHighest,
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
      return M3ETooltip(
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
    return M3ETooltip(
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
        borderRadius: BorderRadius.circular(8),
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

class _FloatingNavigationBarTheme extends M3ENavigationBarTheme {
  const _FloatingNavigationBarTheme();

  @override
  ShapeBorder containerShape(M3ENavBarShapeFamily family) {
    return const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(8),
        bottom: Radius.circular(24),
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
                child: M3EProgressIndicator.linear(strokeWidth: 4),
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
