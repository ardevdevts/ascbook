import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';

import 'google_drive_auth.dart';
import 'google_drive_client.dart';

/// The transport the device is currently using, reduced to what sync needs.
enum SyncNetworkType {
  /// No network interface is up.
  none,

  /// Wi-Fi, ethernet, or another unmetered link.
  wifi,

  /// A mobile data connection.
  mobile,

  /// A link whose metering cannot be determined (VPN, other).
  other,
}

/// True when a sync pass may run on [type] under the Wi-Fi-only preference.
bool networkAllowsSync(SyncNetworkType type, {required bool wifiOnly}) {
  return switch (type) {
    SyncNetworkType.none => false,
    SyncNetworkType.wifi => true,
    SyncNetworkType.mobile => !wifiOnly,
    SyncNetworkType.other => true,
  };
}

/// True when [error] means the request never reached the network.
///
/// Connectivity plugins only report the transport; a link without internet
/// still fails at the socket, so both signals count as offline.
bool isOfflineError(Object error) {
  return error is DriveOfflineException ||
      error is GoogleDriveOfflineException ||
      error is SocketException ||
      error is HttpException ||
      error is HandshakeException ||
      error is TimeoutException;
}

/// Watches the device's current network transport.
abstract class SyncConnectivity {
  Future<SyncNetworkType> current();

  Stream<SyncNetworkType> get changes;

  Future<void> close() async {}
}

/// Reads the transport from `connectivity_plus`.
class PlatformSyncConnectivity implements SyncConnectivity {
  PlatformSyncConnectivity({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  static SyncNetworkType map(List<ConnectivityResult> results) {
    if (results.isEmpty || results.every((r) => r == ConnectivityResult.none)) {
      return SyncNetworkType.none;
    }
    if (results.contains(ConnectivityResult.wifi) ||
        results.contains(ConnectivityResult.ethernet)) {
      return SyncNetworkType.wifi;
    }
    if (results.contains(ConnectivityResult.mobile)) {
      return SyncNetworkType.mobile;
    }
    return SyncNetworkType.other;
  }

  @override
  Future<SyncNetworkType> current() async {
    try {
      return map(await _connectivity.checkConnectivity());
    } on Object {
      return SyncNetworkType.other;
    }
  }

  @override
  Stream<SyncNetworkType> get changes =>
      _connectivity.onConnectivityChanged.map(map).distinct();

  @override
  Future<void> close() async {}
}
