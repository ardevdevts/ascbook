import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:workmanager/workmanager.dart';

import '../library/library_location.dart';
import '../library/library_store.dart';
import '../settings/app_settings.dart';
import 'google_drive_auth.dart';
import 'google_drive_sync.dart';
import 'sync_local_store.dart';
import 'sync_network.dart';

/// Unique name of the periodic background sync task.
///
/// iOS registers this exact identifier in `BGTaskSchedulerPermittedIdentifiers`,
/// so it must stay in sync with `ios/Runner/Info.plist`.
const driveSyncTaskIdentifier = 'com.example.ascbook.drivesync';

/// Entry point the OS calls when the periodic sync task fires.
@pragma('vm:entry-point')
void driveSyncCallbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    DartPluginRegistrant.ensureInitialized();
    return runBackgroundSyncPass();
  });
}

/// Runs one sync pass outside the UI isolate.
///
/// Returns true when the pass either finished or had nothing to do; returning
/// false lets Android retry with backoff.
Future<bool> runBackgroundSyncPass() async {
  LibraryStore? store;
  try {
    final root = await LibraryLocation.resolveRoot();
    store = LibraryStore(root);
    await store.load();
    final repository = store.repository;
    if (repository == null) return true;
    final config = DriveSyncConfig.load(repository);
    if (config.selectedHashes.isEmpty) {
      final remoteSelection = SyncLocalStore(repository).localSelection();
      if (remoteSelection != null && remoteSelection.isNotEmpty) {
        config.selectedHashes.addAll(remoteSelection);
      }
    }
    if (!config.backgroundSync ||
        config.paused ||
        config.selectedHashes.isEmpty) {
      return true;
    }
    final auth = GoogleDriveAuth();
    if (await auth.loadTokens() == null) return true;
    final connectivity = PlatformSyncConnectivity();
    try {
      final network = await connectivity.current();
      if (!networkAllowsSync(network, wifiOnly: config.wifiOnly)) return true;
    } finally {
      await connectivity.close();
    }
    final settings = AppSettingsController();
    await settings.load(repository);
    final service = GoogleDriveSyncService(
      rootDirectory: store.rootDirectory,
      repository: repository,
      settings: settings,
      auth: auth,
    );
    await service.sync(config: config);
    return true;
  } on Object {
    return false;
  } finally {
    store?.close();
  }
}

/// Registers or cancels the OS background sync task.
class SyncBackgroundScheduler {
  static bool get supported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized || !supported) return;
    _initialized = true;
    await Workmanager().initialize(driveSyncCallbackDispatcher);
  }

  Future<void> apply({required bool enabled, required bool wifiOnly}) async {
    if (!supported) return;
    await initialize();
    if (!enabled) {
      await Workmanager().cancelByUniqueName(driveSyncTaskIdentifier);
      return;
    }
    await Workmanager().registerPeriodicTask(
      driveSyncTaskIdentifier,
      driveSyncTaskIdentifier,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(
        networkType: wifiOnly ? NetworkType.unmetered : NetworkType.connected,
      ),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    );
  }
}
