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

/// Whether the device exposes native screen-brightness control while reading.
bool get deviceScreenBrightnessSupported =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Whether the device exposes native media-volume control while reading.
bool get deviceVolumeSupported =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Reads the current screen brightness in `[0, 1]`, or `null` if unavailable.
Future<double?> getDeviceScreenBrightness() async {
  if (!deviceScreenBrightnessSupported) return null;
  try {
    final value = await _powerChannel.invokeMethod<double>(
      'getScreenBrightness',
    );
    return value != null && value.isFinite ? value.clamp(0.0, 1.0) : null;
  } on MissingPluginException {
    return null;
  } on Object {
    return null;
  }
}

/// Applies an app-window brightness override in `[0, 1]`.
///
/// Passing `null` releases the override and returns to system brightness.
Future<void> setDeviceScreenBrightness(double? value) async {
  if (!deviceScreenBrightnessSupported) return;
  try {
    await _powerChannel.invokeMethod<void>(
      'setScreenBrightness',
      value?.clamp(0.0, 1.0).toDouble(),
    );
  } on MissingPluginException {
    // Tests and unsupported platforms have no native handler.
  } on Object {
    // Screen brightness is best-effort and must never break reading.
  }
}

/// Reads the current media volume in `[0, 1]`, or `null` if unavailable.
Future<double?> getDeviceVolume() async {
  if (!deviceVolumeSupported) return null;
  try {
    final value = await _powerChannel.invokeMethod<double>('getMediaVolume');
    return value != null && value.isFinite ? value.clamp(0.0, 1.0) : null;
  } on MissingPluginException {
    return null;
  } on Object {
    return null;
  }
}

/// Sets the media volume to [value] in `[0, 1]`.
Future<void> setDeviceVolume(double value) async {
  if (!deviceVolumeSupported) return;
  try {
    await _powerChannel.invokeMethod<void>(
      'setMediaVolume',
      value.clamp(0.0, 1.0).toDouble(),
    );
  } on MissingPluginException {
    // Tests and unsupported platforms have no native handler.
  } on Object {
    // Volume control is best-effort and must never break reading.
  }
}
