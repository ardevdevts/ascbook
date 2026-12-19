import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Files handed to the app by the operating system.
class ExternalImportRequest {
  const ExternalImportRequest(this.paths, {required this.openFirst});

  final List<String> paths;
  final bool openFirst;
}

/// Receives desktop drag-and-drop and mobile share/open-with files from the
/// native runners over the `ascbook/import` channel.
abstract final class ExternalImports {
  static const _channel = MethodChannel('ascbook/import');

  /// True while files are dragged over the window (desktop).
  static final ValueNotifier<bool> dragging = ValueNotifier(false);

  static final StreamController<ExternalImportRequest> _requests =
      StreamController<ExternalImportRequest>.broadcast();

  static Stream<ExternalImportRequest> get requests => _requests.stream;

  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    _channel.setMethodCallHandler(_handle);
    try {
      final pending = await _channel.invokeMethod<List<Object?>>(
        'takePendingFiles',
      );
      _emit(pending, openFirst: true);
    } on MissingPluginException {
      // No native file handling on this platform.
    } on PlatformException {
      // Native file handling is unavailable.
    }
  }

  static List<String> _strings(Object? value) => switch (value) {
    List<Object?>() => [
      for (final entry in value)
        if (entry is String && entry.isNotEmpty) entry,
    ],
    _ => const [],
  };

  static Future<Object?> _handle(MethodCall call) async {
    switch (call.method) {
      case 'dragEnter':
        dragging.value = true;
      case 'dragLeave':
        dragging.value = false;
      case 'filesDropped':
        dragging.value = false;
        _emit(call.arguments, openFirst: false);
      case 'openFiles':
        dragging.value = false;
        _emit(call.arguments, openFirst: true);
    }
    return null;
  }

  static void _emit(Object? value, {required bool openFirst}) {
    final paths = _strings(value);
    if (paths.isNotEmpty) {
      _requests.add(ExternalImportRequest(paths, openFirst: openFirst));
    }
  }
}
