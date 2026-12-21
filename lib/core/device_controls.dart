import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _powerChannel = MethodChannel('ascbook/power');

Future<void> applyReadingOrientation(String orientation) async {
  if (kIsWeb) return;
  if (!Platform.isAndroid && !Platform.isIOS) return;
  final values = switch (orientation) {
    'portrait' => const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ],
    'landscape' => const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ],
    _ => const <DeviceOrientation>[],
  };
  try {
    await SystemChrome.setPreferredOrientations(values);
  } on Object {
    // Orientation changes are unsupported on some desktop and test targets.
  }
}

Future<void> setReaderFullscreen(bool enabled) async {
  if (kIsWeb) return;
  if (Platform.isAndroid) {
    try {
      await _powerChannel.invokeMethod<void>('setReaderFullscreen', enabled);
    } on MissingPluginException {
      // Tests and unsupported platforms have no native handler.
    } on Object {
      // Fullscreen is best-effort and must never break reading.
    }
    return;
  }
  if (!Platform.isIOS) return;
  try {
    await SystemChrome.setEnabledSystemUIMode(
      enabled ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  } on Object {
    // System UI modes are unsupported on some desktop and test targets.
  }
}

Future<void> setKeepAwake(bool enabled) async {
  if (kIsWeb) return;
  if (!Platform.isAndroid && !Platform.isIOS && !Platform.isWindows) return;
  try {
    await _powerChannel.invokeMethod<void>('setKeepAwake', enabled);
  } on MissingPluginException {
    // Tests and unsupported platforms have no native handler.
  } on Object {
    // Keep-awake is best-effort and must never break reading.
  }
}
