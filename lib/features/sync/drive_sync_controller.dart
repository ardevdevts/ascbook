import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../../l10n/strings.dart';
import '../backup/readest_hash.dart';
import '../library/library_store.dart';
import '../settings/app_settings.dart';
import 'google_drive_auth.dart';
import 'google_drive_client.dart';
import 'google_drive_sync.dart';
import 'sync_local_store.dart';

/// Sync state of one book, shown on the book detail screen.
enum BookSyncStatus {
  /// The user did not select this book for sync.
  notSelected,

  /// The book is selected, but Google Drive is not connected.
  notConnected,

  /// The book is selected and waits for the next sync pass.
  waiting,

  /// A sync pass is running and includes this book.
  syncing,

  /// The book finished its last sync pass.
  synced,

  /// The last sync pass that included this book failed.
  failed,
}

/// Holds the Google Drive connection and runs automatic syncs for the books
/// the user selected.
///
/// Local writes are captured in the repository's sync trigger tables. A pass
/// materializes them into clocked operations, pushes them to this device's
/// Drive stream, then merges other devices' operations.
class DriveSyncController extends ChangeNotifier with WidgetsBindingObserver {
  DriveSyncController({
    required this.store,
    required this.settings,
    GoogleDriveAuth? auth,
    this.apiFactory,
    this.changeCheckInterval = const Duration(minutes: 1),
    this.changeDebounce = const Duration(seconds: 3),
  }) : auth = auth ?? GoogleDriveAuth();

  final LibraryStore store;
  final AppSettingsController settings;
  final GoogleDriveAuth auth;
  final DriveApi Function(GoogleDriveAuth auth)? apiFactory;
  final Duration changeCheckInterval;
  final Duration changeDebounce;

  DriveSyncConfig config = DriveSyncConfig();
  bool connected = false;
  bool connecting = false;
  bool syncing = false;
  String progress = '';
  String? lastError;
  String? connectError;
  DriveSyncResult? lastResult;
  Set<String> selectedHashes = <String>{};

  final Map<String, String> _hashByBookId = {};
  final Map<String, String> _bookProgress = {};
  final Set<String> _dirtyHashes = <String>{};
  final Set<String> _failedHashes = <String>{};
  final Set<String> _downloadingBookIds = <String>{};
  Timer? _debounceTimer;
  Timer? _periodicTimer;
  bool _pendingSync = false;
  bool _disposed = false;
  bool _initialized = false;

  bool get hasSelection => selectedHashes.isNotEmpty;

  bool isBookSelected(String bookId) {
    final hash = _hashByBookId[bookId];
    return hash != null && selectedHashes.contains(hash);
  }

  /// Computes the book hash if it is not cached yet and notifies listeners.
  Future<void> prepareBook(String bookId) async {
    if (_hashByBookId.containsKey(bookId)) return;
    await _ensureHash(bookId);
    _notify();
  }

  BookSyncStatus bookStatus(String bookId) {
    final hash = _hashByBookId[bookId];
    if (hash == null || !selectedHashes.contains(hash)) {
      return BookSyncStatus.notSelected;
    }
    if (syncing) return BookSyncStatus.syncing;
    if (_failedHashes.contains(hash)) return BookSyncStatus.failed;
    if (!connected) return BookSyncStatus.notConnected;
    final syncedAt = config.bookSyncedAt[hash];
    if (_dirtyHashes.contains(hash) || syncedAt == null) {
      return BookSyncStatus.waiting;
    }
    return BookSyncStatus.synced;
  }

  /// Current progress message for one book during a sync pass.
  String? bookProgress(String bookId) {
    final hash = _hashByBookId[bookId];
    if (hash == null) return null;
    return _bookProgress[hash];
  }

  /// True while an on-demand download of this book is running.
  bool isDownloadingBook(String bookId) => _downloadingBookIds.contains(bookId);

  /// Turns automatic book-file downloads on or off and saves the choice.
  void setAutoDownload(bool value) {
    if (config.autoDownload == value) return;
    config.autoDownload = value;
    final repository = store.repository;
    if (repository != null) config.save(repository);
    _notify();
    if (value && connected && hasSelection && !syncing) {
      unawaited(syncNow());
    }
  }

  /// Last successful sync time of one book, or null if it never finished.
  int? bookLastSyncedAt(String bookId) {
    final hash = _hashByBookId[bookId];
    if (hash == null) return null;
    return config.bookSyncedAt[hash];
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
    await _loadState();
    _periodicTimer = Timer.periodic(changeCheckInterval, (_) {
      _syncIfChanged();
    });
    if (connected && hasSelection && _hasPendingChanges()) {
      scheduleAutoSync(delay: const Duration(seconds: 2));
    } else if (connected && !hasSelection) {
      unawaited(syncNow());
    }
  }

  bool _hasPendingChanges() {
    if (selectedHashes.isEmpty) return false;
    final repository = store.repository;
    if (repository == null) return false;
    return repository.hasPendingSyncChanges();
  }

  void _syncIfChanged() {
    if (!connected || !hasSelection || syncing || _disposed) return;
    if (!_hasPendingChanges() && _dirtyHashes.isEmpty) return;
    _dirtyHashes.addAll(selectedHashes);
    _notify();
    unawaited(syncNow());
  }

  Future<void> _loadState() async {
    final repository = store.repository;
    if (repository == null) return;
    config = DriveSyncConfig.load(repository);
    selectedHashes = {...config.selectedHashes};
    if (selectedHashes.isEmpty) {
      final remoteSelection = SyncLocalStore(repository).localSelection();
      if (remoteSelection != null && remoteSelection.isNotEmpty) {
        selectedHashes = {...remoteSelection};
        config.selectedHashes
          ..clear()
          ..addAll(remoteSelection);
      }
    }
    config.bookSyncedAt.removeWhere(
      (hash, _) => !selectedHashes.contains(hash),
    );
    connected = await auth.loadTokens() != null;
    await refreshHashes();
    _notify();
  }

  /// Reloads config and tokens after the library folder changed.
  Future<void> reloadAfterStoreChange() async {
    _hashByBookId.clear();
    await _loadState();
  }

  /// Computes and caches the Readest MD5 hash of every local book.
  Future<void> refreshHashes() async {
    final repository = store.repository;
    if (repository == null) return;
    var changed = false;
    for (final book in store.books) {
      if (_hashByBookId.containsKey(book.id)) continue;
      var value = repository.readestMd5ForBook(book.id);
      if (value == null || value.isEmpty) {
        final file = File(
          p.join(store.rootDirectory.path, book.fileRelativePath),
        );
        if (await file.exists()) {
          value = await readestPartialMd5(file);
        } else {
          value = readestFallbackMd5(book.sha256);
        }
        repository.setReadestMd5(book.id, value);
      }
      _hashByBookId[book.id] = value;
      changed = true;
    }
    final ids = {for (final book in store.books) book.id};
    final before = _hashByBookId.length;
    _hashByBookId.removeWhere((id, _) => !ids.contains(id));
    if (_hashByBookId.length != before) changed = true;
    if (changed) _notify();
  }

  Future<String?> _ensureHash(String bookId) async {
    final cached = _hashByBookId[bookId];
    if (cached != null) return cached;
    final repository = store.repository;
    if (repository == null) return null;
    final index = store.books.indexWhere((book) => book.id == bookId);
    if (index < 0) return null;
    final book = store.books[index];
    var value = repository.readestMd5ForBook(bookId);
    if (value == null || value.isEmpty) {
      final file = File(
        p.join(store.rootDirectory.path, book.fileRelativePath),
      );
      if (await file.exists()) {
        value = await readestPartialMd5(file);
      } else {
        value = readestFallbackMd5(book.sha256);
      }
      repository.setReadestMd5(bookId, value);
    }
    _hashByBookId[bookId] = value;
    return value;
  }

  /// Adds or removes one book from the sync selection.
  ///
  /// Returns true when the book was added, false when it was removed, and
  /// null when the book could not be prepared for sync.
  Future<bool?> toggleBook(String bookId) async {
    final hash = await _ensureHash(bookId);
    if (hash == null) return null;
    final added = selectedHashes.add(hash);
    if (!added) {
      selectedHashes.remove(hash);
      _dirtyHashes.remove(hash);
      _failedHashes.remove(hash);
      _bookProgress.remove(hash);
      config.bookSyncedAt.remove(hash);
    } else {
      _dirtyHashes.add(hash);
      _failedHashes.remove(hash);
      if (lastError != null) lastError = null;
      final repository = store.repository;
      if (repository != null &&
          SyncLocalStore(repository).clockFor('book', bookId) == null) {
        repository.markSyncPendingForBook(bookId);
      }
    }
    final repository = store.repository;
    if (repository != null) {
      SyncLocalStore(repository).enqueueSelection(selectedHashes);
      config.selectedHashes
        ..clear()
        ..addAll(selectedHashes);
      config.save(repository);
    }
    _notify();
    if (connected) {
      if (syncing) {
        _pendingSync = true;
      } else {
        unawaited(syncNow());
      }
    }
    return added;
  }

  /// Call after local reading or metadata changes so the selected books sync
  /// soon. The database triggers already recorded the exact changes.
  void onLocalChange() {
    if (!_initialized) return;
    unawaited(_checkLocalChange());
  }

  Future<void> _checkLocalChange() async {
    if (!_hasPendingChanges()) return;
    if (selectedHashes.isNotEmpty) {
      _dirtyHashes.addAll(selectedHashes);
      _notify();
    }
    if (connected && hasSelection) scheduleAutoSync();
  }

  void scheduleAutoSync({Duration? delay}) {
    if (!connected || !hasSelection || _disposed) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(delay ?? changeDebounce, _syncIfChanged);
  }

  /// True when this build has a Google OAuth client ID from dart-define.
  bool get hasClientId => auth.defaultClientId.trim().isNotEmpty;

  Future<String?> connect() async {
    if (connecting) return null;
    connecting = true;
    connectError = null;
    _notify();
    try {
      final label = await auth.connect(
        clientId: auth.defaultClientId,
        clientSecret: auth.defaultClientSecret,
      );
      final repository = store.repository;
      config.account = label ?? '';
      if (repository != null) config.save(repository);
      connected = true;
      lastError = null;
      connectError = null;
      _failedHashes.clear();
      unawaited(syncNow());
      return label;
    } on Object catch (error) {
      connected = false;
      connectError = '$error';
      rethrow;
    } finally {
      connecting = false;
      _notify();
    }
  }

  Future<void> disconnect() async {
    await auth.disconnect();
    final repository = store.repository;
    config.account = '';
    config.bookSyncedAt.clear();
    config.lastSyncAt = null;
    selectedHashes = <String>{};
    config.selectedHashes.clear();
    if (repository != null) {
      SyncLocalStore(repository).enqueueSelection(selectedHashes);
      config.save(repository);
    }
    connected = false;
    lastError = null;
    connectError = null;
    _failedHashes.clear();
    _dirtyHashes.clear();
    _debounceTimer?.cancel();
    _notify();
  }

  Future<DriveSyncResult?> syncNow() async {
    if (_disposed) return null;
    if (syncing) {
      _pendingSync = true;
      return null;
    }
    final repository = store.repository;
    if (!connected || repository == null) {
      lastError = AppStrings.googleDriveNotConnected;
      _notify();
      return null;
    }
    syncing = true;
    lastError = null;
    _bookProgress.clear();
    _failedHashes.clear();
    progress = AppStrings.googleDriveSyncing;
    _notify();
    final passSelection = {...config.selectedHashes};
    if (passSelection.isEmpty) passSelection.addAll(selectedHashes);
    final passConfig = DriveSyncConfig(
      account: config.account,
      lastSyncAt: config.lastSyncAt,
      autoDownload: config.autoDownload,
      selectedHashes: passSelection,
      bookSyncedAt: {...config.bookSyncedAt},
    );
    try {
      final service = GoogleDriveSyncService(
        rootDirectory: store.rootDirectory,
        repository: repository,
        settings: settings,
        auth: auth,
        apiFactory: apiFactory,
      );
      final result = await service.sync(
        config: passConfig,
        onProgress: (update) {
          progress = update.message;
          final hash = update.bookHash;
          if (hash != null) _bookProgress[hash] = update.message;
          _notify();
        },
      );
      lastResult = result;
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      if (service.selectionChanged && service.remoteSelection != null) {
        selectedHashes = {...service.remoteSelection!};
        config.selectedHashes
          ..clear()
          ..addAll(selectedHashes);
      }
      for (final hash in result.syncedHashes) {
        if (!selectedHashes.contains(hash)) continue;
        config.bookSyncedAt[hash] = now;
        _dirtyHashes.remove(hash);
        _failedHashes.remove(hash);
        _bookProgress.remove(hash);
      }
      if (result.pulledBooks > 0 ||
          result.restoredEvents > 0 ||
          result.downloadedBooks > 0 ||
          service.selectionChanged) {
        store.reload();
        await refreshHashes();
      }
      config.lastSyncAt = passConfig.lastSyncAt ?? now;
      config.save(repository);
      _notify();
      return result;
    } on Object catch (error) {
      lastError = '$error';
      _failedHashes.addAll(selectedHashes);
      _notify();
      return null;
    } finally {
      syncing = false;
      progress = '';
      _bookProgress.clear();
      _notify();
      if (_pendingSync && !_disposed) {
        _pendingSync = false;
        scheduleAutoSync(delay: const Duration(seconds: 1));
      }
    }
  }

  /// Downloads one cloud-only book file from Google Drive on demand.
  Future<bool> downloadBook(String bookId) async {
    if (_disposed) return false;
    if (!connected) {
      lastError = AppStrings.googleDriveNotConnected;
      _notify();
      return false;
    }
    if (_downloadingBookIds.contains(bookId)) return false;
    final repository = store.repository;
    if (repository == null) return false;
    _downloadingBookIds.add(bookId);
    _notify();
    try {
      final service = GoogleDriveSyncService(
        rootDirectory: store.rootDirectory,
        repository: repository,
        settings: settings,
        auth: auth,
        apiFactory: apiFactory,
      );
      await service.downloadBook(bookId: bookId);
      store.reload();
      await refreshHashes();
      _notify();
      return true;
    } on Object catch (error) {
      lastError = '$error';
      _notify();
      return false;
    } finally {
      _downloadingBookIds.remove(bookId);
      _notify();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && connected && hasSelection) {
      unawaited(_checkLocalChange());
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _periodicTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
