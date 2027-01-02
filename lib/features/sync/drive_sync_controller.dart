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
import 'sync_background.dart';
import 'sync_local_store.dart';
import 'sync_network.dart';
import 'sync_transfer_progress.dart';
import 'sync_transfer_slots.dart';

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
    SyncConnectivity? connectivity,
    SyncBackgroundScheduler? backgroundScheduler,
    this.changeCheckInterval = const Duration(minutes: 1),
    this.changeDebounce = const Duration(seconds: 3),
  }) : auth = auth ?? GoogleDriveAuth(),
       _connectivity = connectivity ?? PlatformSyncConnectivity(),
       _background = backgroundScheduler ?? SyncBackgroundScheduler();

  final LibraryStore store;
  final AppSettingsController settings;
  final GoogleDriveAuth auth;
  final DriveApi Function(GoogleDriveAuth auth)? apiFactory;
  final SyncConnectivity _connectivity;
  final SyncBackgroundScheduler _background;
  final Duration changeCheckInterval;
  final Duration changeDebounce;

  DriveSyncConfig config = DriveSyncConfig();
  bool connected = false;
  bool connecting = false;
  bool syncing = false;
  bool offline = false;
  bool storageRefreshing = false;
  SyncNetworkType network = SyncNetworkType.other;
  String progress = '';
  SyncOverallProgress? overallProgress;
  String? lastError;
  String? connectError;
  DriveSyncResult? lastResult;
  Set<String> selectedHashes = <String>{};

  final Map<String, String> _hashByBookId = {};
  final Map<String, String> _bookProgress = {};
  final Map<String, SyncTransferProgress> _bookTransfers = {};
  final Map<String, SyncTransferProgress> _downloadTransfers = {};
  final Set<String> _dirtyHashes = <String>{};
  final Set<String> _failedHashes = <String>{};
  final Set<String> _downloadingBookIds = <String>{};
  final SyncTransferSlots _uploadSlots = SyncTransferSlots(
    limit: DriveSyncConfig.defaultConcurrency,
  );
  final SyncTransferSlots _downloadSlots = SyncTransferSlots(
    limit: DriveSyncConfig.defaultConcurrency,
  );
  Timer? _debounceTimer;
  Timer? _periodicTimer;
  StreamSubscription<SyncNetworkType>? _networkSubscription;
  GoogleDriveSyncService? _activeService;
  bool _pendingSync = false;
  bool _disposed = false;
  bool _initialized = false;

  bool get hasSelection => selectedHashes.isNotEmpty;

  bool get paused => config.paused;

  DriveStorageQuota? get quota => config.quota;

  bool get backgroundSupported => SyncBackgroundScheduler.supported;

  /// True when the Wi-Fi-only rule holds the next pass back.
  bool get waitingForWifi =>
      config.wifiOnly && network == SyncNetworkType.mobile;

  /// True when a manual pass could start now: connected, selected books,
  /// not paused, and the current network is allowed.
  bool get canSyncNow =>
      connected &&
      hasSelection &&
      !syncing &&
      !paused &&
      networkAllowsSync(network, wifiOnly: config.wifiOnly);

  /// True when automatic passes may run: background sync is on, not paused,
  /// and the current network is allowed. A previous offline failure does not
  /// block retries while a network interface is still up.
  bool get _autoSyncAllowed =>
      config.backgroundSync &&
      !paused &&
      network != SyncNetworkType.none &&
      networkAllowsSync(network, wifiOnly: config.wifiOnly);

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
    if (_dirtyHashes.contains(hash) || syncedAt == null || offline || paused) {
      return BookSyncStatus.waiting;
    }
    return BookSyncStatus.synced;
  }

  /// Current progress message for one book during a sync pass.
  String? bookProgress(String bookId) => _bookProgress[bookId];

  /// Byte progress for one book during a sync pass or on-demand download.
  SyncTransferProgress? bookTransfer(String bookId) =>
      _bookTransfers[bookId] ?? _downloadTransfers[bookId];

  /// Transfers that are still running, for per-book progress lists.
  List<SyncTransferProgress> get activeTransfers {
    final combined = <String, SyncTransferProgress>{
      ..._bookTransfers,
      ..._downloadTransfers,
    };
    return [
      for (final transfer in combined.values)
        if (!transfer.complete) transfer,
    ];
  }

  /// Book title for a book id, used by transfer progress rows.
  String? bookTitle(String bookId) {
    for (final book in store.books) {
      if (book.id == bookId) return book.title;
    }
    return store.repository?.loadBookDetails(bookId)?.title;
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
    if (value && canSyncNow) {
      unawaited(syncNow());
    }
  }

  /// Sets how many book files upload at the same time.
  void setMaxUploads(int value) {
    final next = DriveSyncConfig.clampConcurrency(value);
    if (config.maxUploads == next) return;
    config.maxUploads = next;
    _uploadSlots.updateLimit(next);
    _saveConfig();
    _notify();
  }

  /// Sets how many book files download at the same time.
  void setMaxDownloads(int value) {
    final next = DriveSyncConfig.clampConcurrency(value);
    if (config.maxDownloads == next) return;
    config.maxDownloads = next;
    _downloadSlots.updateLimit(next);
    _saveConfig();
    _notify();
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
    await refreshNetwork();
    _networkSubscription = _connectivity.changes.listen(_onNetworkChanged);
    await _applyBackgroundSchedule();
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
    if (!_autoSyncAllowed) return;
    if (!_hasPendingChanges() && _dirtyHashes.isEmpty) return;
    _dirtyHashes.addAll(selectedHashes);
    _notify();
    unawaited(syncNow());
  }

  /// Re-reads the current network transport and clears the offline state when
  /// a network is available again.
  Future<void> refreshNetwork() async {
    _applyNetwork(await _connectivity.current());
  }

  void _onNetworkChanged(SyncNetworkType value) {
    if (_disposed) return;
    _applyNetwork(value);
  }

  void _applyNetwork(SyncNetworkType value) {
    final wasBlocked = !networkAllowsSync(network, wifiOnly: config.wifiOnly);
    network = value;
    offline = value == SyncNetworkType.none;
    final allowed = networkAllowsSync(network, wifiOnly: config.wifiOnly);
    if (wasBlocked && allowed && connected && hasSelection && !paused) {
      scheduleAutoSync(delay: const Duration(seconds: 1));
    }
    _notify();
  }

  Future<void> _loadState() async {
    final repository = store.repository;
    if (repository == null) return;
    config = DriveSyncConfig.load(repository);
    _uploadSlots.updateLimit(config.maxUploads);
    _downloadSlots.updateLimit(config.maxDownloads);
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
      _bookProgress.remove(bookId);
      _bookTransfers.remove(bookId);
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
      } else if (canSyncNow) {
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
    if (connected && hasSelection && _autoSyncAllowed) {
      scheduleAutoSync();
    }
  }

  void scheduleAutoSync({Duration? delay}) {
    if (!connected || !hasSelection || _disposed) return;
    if (!_autoSyncAllowed) return;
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
      config.paused = false;
      if (repository != null) config.save(repository);
      connected = true;
      lastError = null;
      connectError = null;
      _failedHashes.clear();
      await _applyBackgroundSchedule();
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
    _activeService?.abort();
    await auth.disconnect();
    final repository = store.repository;
    config.account = '';
    config.bookSyncedAt.clear();
    config.lastSyncAt = null;
    config.paused = false;
    config.quota = null;
    config.quotaCheckedAt = null;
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
    await _applyBackgroundSchedule();
    _notify();
  }

  /// Stops the current pass at the next checkpoint and keeps automatic sync
  /// off until [resumeSync].
  Future<void> pauseSync() async {
    if (config.paused) return;
    config.paused = true;
    _saveConfig();
    _debounceTimer?.cancel();
    _pendingSync = false;
    _activeService?.abort();
    _notify();
    await _applyBackgroundSchedule();
  }

  /// Clears the pause and starts a pass when the network allows it.
  Future<void> resumeSync() async {
    if (!config.paused) return;
    config.paused = false;
    _saveConfig();
    _notify();
    await _applyBackgroundSchedule();
    if (connected && hasSelection) {
      unawaited(syncNow());
    }
  }

  Future<void> setBackgroundSync(bool value) async {
    if (config.backgroundSync == value) return;
    config.backgroundSync = value;
    _saveConfig();
    await _applyBackgroundSchedule();
    _notify();
    if (value) scheduleAutoSync();
  }

  Future<void> setWifiOnly(bool value) async {
    if (config.wifiOnly == value) return;
    config.wifiOnly = value;
    _saveConfig();
    await _applyBackgroundSchedule();
    _notify();
    if (!value) scheduleAutoSync();
  }

  /// Reads the connected account's Drive storage figures.
  Future<void> refreshStorageQuota() async {
    if (!connected || _disposed || storageRefreshing) return;
    final repository = store.repository;
    if (repository == null) return;
    if (network == SyncNetworkType.none) {
      offline = true;
      _notify();
      return;
    }
    storageRefreshing = true;
    _notify();
    try {
      final service = GoogleDriveSyncService(
        rootDirectory: store.rootDirectory,
        repository: repository,
        settings: settings,
        auth: auth,
        apiFactory: apiFactory,
      );
      config.quota = await service.storageQuota();
      config.quotaCheckedAt = DateTime.now().toUtc().millisecondsSinceEpoch;
      offline = false;
      _saveConfig();
    } on Object catch (error) {
      if (isOfflineError(error)) offline = true;
    } finally {
      storageRefreshing = false;
      _notify();
    }
  }

  Future<void> _applyBackgroundSchedule() async {
    if (!SyncBackgroundScheduler.supported) return;
    try {
      await _background.apply(
        enabled: connected && config.backgroundSync && !config.paused,
        wifiOnly: config.wifiOnly,
      );
    } on Object {
      // Background scheduling is best effort; the app still syncs in-process.
    }
  }

  void _saveConfig() {
    final repository = store.repository;
    if (repository != null) config.save(repository);
  }

  Future<DriveSyncResult?> syncNow() async {
    if (_disposed) return null;
    if (syncing) {
      _pendingSync = true;
      return null;
    }
    if (config.paused) return null;
    final repository = store.repository;
    if (!connected || repository == null) {
      lastError = AppStrings.googleDriveNotConnected;
      _notify();
      return null;
    }
    if (network == SyncNetworkType.none) {
      offline = true;
      lastError = null;
      _notify();
      return null;
    }
    if (!networkAllowsSync(network, wifiOnly: config.wifiOnly)) {
      lastError = null;
      _notify();
      return null;
    }
    syncing = true;
    lastError = null;
    _bookProgress.clear();
    _bookTransfers.clear();
    overallProgress = null;
    _failedHashes.clear();
    progress = AppStrings.googleDriveSyncing;
    _notify();
    final passSelection = {...config.selectedHashes};
    if (passSelection.isEmpty) passSelection.addAll(selectedHashes);
    final passConfig = DriveSyncConfig(
      account: config.account,
      lastSyncAt: config.lastSyncAt,
      autoDownload: config.autoDownload,
      backgroundSync: config.backgroundSync,
      wifiOnly: config.wifiOnly,
      paused: config.paused,
      maxUploads: config.maxUploads,
      maxDownloads: config.maxDownloads,
      quota: config.quota,
      selectedHashes: passSelection,
      bookSyncedAt: {...config.bookSyncedAt},
    );
    final service = GoogleDriveSyncService(
      rootDirectory: store.rootDirectory,
      repository: repository,
      settings: settings,
      auth: auth,
      apiFactory: apiFactory,
      uploadSlots: _uploadSlots,
      downloadSlots: _downloadSlots,
    );
    _activeService = service;
    try {
      final result = await service.sync(
        config: passConfig,
        isCancelled: () => config.paused || _disposed,
        onProgress: (update) {
          progress = update.message;
          final transfer = update.transfer;
          final overall = update.overall;
          if (overall != null) {
            if (overallProgress?.direction != overall.direction) {
              _bookTransfers.clear();
            }
            overallProgress = overall;
          } else if (transfer == null) {
            overallProgress = null;
            _bookTransfers.clear();
          }
          if (transfer != null) {
            _bookTransfers[transfer.bookId] = transfer;
          }
          final bookId = update.bookHash;
          if (bookId != null) _bookProgress[bookId] = update.message;
          _notify();
        },
      );
      lastResult = result;
      offline = false;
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
      }
      if (result.pulledBooks > 0 ||
          result.restoredEvents > 0 ||
          result.downloadedBooks > 0 ||
          service.selectionChanged) {
        store.reload();
        await refreshHashes();
      }
      config.lastSyncAt = passConfig.lastSyncAt ?? now;
      _saveConfig();
      unawaited(refreshStorageQuota());
      _notify();
      return result;
    } on SyncCancelledException {
      lastError = null;
      offline = false;
      _notify();
      return null;
    } on Object catch (error) {
      if (isOfflineError(error)) {
        // Losing the connection is not a sync failure; retry when it returns.
        offline = true;
        lastError = null;
      } else {
        lastError = '$error';
        _failedHashes.addAll(selectedHashes);
      }
      _notify();
      return null;
    } finally {
      _activeService = null;
      syncing = false;
      progress = '';
      overallProgress = null;
      _bookProgress.clear();
      _bookTransfers.clear();
      _notify();
      if (_pendingSync && !_disposed && !config.paused) {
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
    if (!await _downloadSlots.acquire()) {
      _downloadingBookIds.remove(bookId);
      _notify();
      return false;
    }
    try {
      final service = GoogleDriveSyncService(
        rootDirectory: store.rootDirectory,
        repository: repository,
        settings: settings,
        auth: auth,
        apiFactory: apiFactory,
      );
      await service.downloadBook(
        bookId: bookId,
        onProgress: (update) {
          final transfer = update.transfer;
          if (transfer != null) _downloadTransfers[bookId] = transfer;
          _notify();
        },
      );
      store.reload();
      await refreshHashes();
      _notify();
      return true;
    } on Object catch (error) {
      lastError = '$error';
      _notify();
      return false;
    } finally {
      _downloadSlots.release();
      _downloadTransfers.remove(bookId);
      _downloadingBookIds.remove(bookId);
      _notify();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    if (state == AppLifecycleState.resumed) {
      unawaited(refreshNetwork());
      if (connected && hasSelection) {
        unawaited(_checkLocalChange());
      }
    } else if (state == AppLifecycleState.paused) {
      if (connected &&
          hasSelection &&
          !syncing &&
          _autoSyncAllowed &&
          _hasPendingChanges()) {
        unawaited(syncNow());
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _uploadSlots.dispose();
    _downloadSlots.dispose();
    _activeService?.abort();
    _debounceTimer?.cancel();
    _periodicTimer?.cancel();
    _networkSubscription?.cancel();
    unawaited(_connectivity.close());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
