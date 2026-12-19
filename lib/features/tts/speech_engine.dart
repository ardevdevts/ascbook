import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Why speech could not play.
enum SpeechExceptionKind { unavailable, noVoices, noText, failed }

/// A speech failure with a kind the UI can turn into a message.
class SpeechException implements Exception {
  const SpeechException(this.kind, [this.message]);

  final SpeechExceptionKind kind;
  final String? message;

  @override
  String toString() => 'SpeechException($kind, $message)';
}

/// One voice installed on the device.
class SpeechVoice {
  const SpeechVoice({
    required this.id,
    required this.name,
    required this.locale,
    this.quality,
    this.payload = const {},
  });

  final String id;
  final String name;
  final String locale;
  final int? quality;

  /// Raw voice map passed to the platform speech engine.
  final Map<String, String> payload;

  String get displayName => name.trim().isEmpty ? locale : name.trim();

  /// Lowercase language part of [locale], for example `en` from `en-US`.
  String get languagePrefix {
    final clean = locale.trim().toLowerCase().replaceAll('_', '-');
    final dash = clean.indexOf('-');
    return dash < 0 ? clean : clean.substring(0, dash);
  }

  bool matchesLanguage(String? language) {
    final wanted = (language ?? '').trim().toLowerCase().replaceAll('_', '-');
    if (wanted.isEmpty) return false;
    final wantedPrefix = wanted.contains('-')
        ? wanted.substring(0, wanted.indexOf('-'))
        : wanted;
    final prefix = languagePrefix;
    if (prefix.isEmpty) return false;
    return prefix == wantedPrefix;
  }

  String get stableKey => '$id|${locale.trim().toLowerCase()}';
}

/// Whether [voice] is the voice saved in speech settings.
bool speechVoiceMatches(SpeechVoice? voice, {String? id, String? locale}) {
  if (voice == null) return false;
  String norm(String? value) =>
      (value ?? '').trim().toLowerCase().replaceAll('_', '-');
  final wantedId = norm(id);
  final wantedLocale = norm(locale);
  if (wantedId.isEmpty || norm(voice.id) != wantedId) return false;
  return wantedLocale.isEmpty || norm(voice.locale) == wantedLocale;
}

/// Picks the installed voice that best matches saved speech settings.
///
/// Tries the saved id with its locale, then the id alone, then the voice name,
/// then the saved locale, and finally any voice for [language]. Returns `null`
/// when nothing matches, so the caller can fall back to the device default.
SpeechVoice? resolveSpeechVoice(
  List<SpeechVoice> voices, {
  String? id,
  String? locale,
  String? language,
}) {
  if (voices.isEmpty) return null;
  String norm(String? value) =>
      (value ?? '').trim().toLowerCase().replaceAll('_', '-');
  final wantedId = norm(id);
  final wantedLocale = norm(locale);
  if (wantedId.isNotEmpty) {
    for (final voice in voices) {
      if (norm(voice.id) == wantedId &&
          (wantedLocale.isEmpty || norm(voice.locale) == wantedLocale)) {
        return voice;
      }
    }
    for (final voice in voices) {
      if (norm(voice.id) == wantedId) return voice;
    }
    for (final voice in voices) {
      if (norm(voice.name) == wantedId) return voice;
    }
  }
  if (wantedLocale.isNotEmpty) {
    for (final voice in voices) {
      if (norm(voice.locale) == wantedLocale) return voice;
    }
  }
  if ((language ?? '').trim().isNotEmpty) {
    for (final voice in voices) {
      if (voice.matchesLanguage(language)) return voice;
    }
  }
  return null;
}

/// Whether this platform has a system speech engine we can use.
bool get ttsPlatformSupported {
  if (kIsWeb) return false;
  return Platform.isAndroid ||
      Platform.isIOS ||
      Platform.isWindows ||
      Platform.isMacOS;
}

/// The app's speech engine: speaks text with the device's installed voices.
///
/// The app owns one shared instance through [sharedSpeechEngine].
abstract class SpeechEngine {
  Future<void> init();

  Future<List<SpeechVoice>> voices();

  /// Applies volume, rate, and pitch. Rate is the reader's multiplier
  /// (1.0 is normal speed).
  Future<void> configure({
    required double rate,
    required double pitch,
    required double volume,
  });

  /// Selects [voice], or the device default when null. Sets [language] when no
  /// voice is selected. Returns false when the requested language is not
  /// available and the engine fell back to its default.
  Future<bool> setVoice(SpeechVoice? voice, {String? language});

  /// Speaks [text] and completes when the utterance ends. Throws
  /// [SpeechException] on engine failure.
  Future<void> speak(String text);

  Future<void> stop();
}

SpeechEngine? _sharedEngine;

/// Shared app-wide speech engine, created on first use.
SpeechEngine sharedSpeechEngine() => _sharedEngine ??= FlutterTtsEngine();

@visibleForTesting
void setSharedSpeechEngineForTesting(SpeechEngine? engine) {
  _sharedEngine = engine;
}

/// Loads the voices installed on this device.
Future<List<SpeechVoice>> loadSpeechVoices() async {
  if (!ttsPlatformSupported) {
    throw const SpeechException(SpeechExceptionKind.unavailable);
  }
  final engine = sharedSpeechEngine();
  try {
    await engine.init();
    final voices = await engine.voices();
    if (voices.isEmpty) {
      throw const SpeechException(SpeechExceptionKind.noVoices);
    }
    return voices;
  } on SpeechException {
    rethrow;
  } on Object catch (error) {
    throw SpeechException(SpeechExceptionKind.failed, '$error');
  }
}

/// Implementation backed by `flutter_tts` and the system speech service.
class FlutterTtsEngine implements SpeechEngine {
  FlutterTts? _tts;
  final Map<String, SpeechVoice> _voiceByKey = {};
  Completer<void>? _speakCompleter;

  Future<FlutterTts> _ensure() async {
    final existing = _tts;
    if (existing != null) return existing;
    final tts = FlutterTts();
    tts.setCompletionHandler(_completeSpeak);
    tts.setCancelHandler(_completeSpeak);
    tts.setErrorHandler((message) {
      _completeSpeakError(
        SpeechException(SpeechExceptionKind.failed, '$message'),
      );
    });
    if (!kIsWeb && Platform.isIOS) {
      try {
        await tts.setSharedInstance(true);
        await tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          const [
            IosTextToSpeechAudioCategoryOptions.allowBluetooth,
            IosTextToSpeechAudioCategoryOptions.allowBluetoothA2DP,
            IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
          ],
          IosTextToSpeechAudioMode.defaultMode,
        );
      } on Object {
        // Keep the default audio session when the category call fails.
      }
    }
    _tts = tts;
    return tts;
  }

  void _completeSpeak() {
    final completer = _speakCompleter;
    _speakCompleter = null;
    if (completer != null && !completer.isCompleted) completer.complete();
  }

  void _completeSpeakError(SpeechException error) {
    final completer = _speakCompleter;
    _speakCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.completeError(error);
    }
  }

  @override
  Future<void> init() async {
    if (!ttsPlatformSupported) {
      throw const SpeechException(SpeechExceptionKind.unavailable);
    }
    try {
      await _ensure();
    } on SpeechException {
      rethrow;
    } on Object catch (error) {
      throw SpeechException(SpeechExceptionKind.unavailable, '$error');
    }
  }

  @override
  Future<List<SpeechVoice>> voices() async {
    final FlutterTts tts;
    try {
      tts = await _ensure();
    } on Object {
      throw const SpeechException(SpeechExceptionKind.unavailable);
    }
    Object? raw;
    try {
      raw = await tts.getVoices;
    } on Object catch (error) {
      throw SpeechException(SpeechExceptionKind.failed, '$error');
    }
    if (raw is! List) return const [];
    final result = <SpeechVoice>[];
    final seen = <String>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final map = <String, String>{};
      for (final entry in item.entries) {
        final key = entry.key;
        final value = entry.value;
        if (key == null || value == null) continue;
        final text = '$value';
        if (text.isEmpty) continue;
        map['$key'] = text;
      }
      final id = map['identifier'] ?? map['name'] ?? '';
      if (id.isEmpty) continue;
      final locale = map['locale'] ?? '';
      final payload = <String, String>{
        if (map['name'] != null) 'name': map['name']!,
        if (map['locale'] != null) 'locale': map['locale']!,
        if (map['identifier'] != null) 'identifier': map['identifier']!,
      };
      final qualityValue = item['quality'];
      final quality = qualityValue is num
          ? qualityValue.toInt()
          : int.tryParse('$qualityValue');
      final voice = SpeechVoice(
        id: id,
        name: map['name'] ?? id,
        locale: locale,
        quality: quality,
        payload: payload,
      );
      if (!seen.add(voice.stableKey)) continue;
      _voiceByKey[voice.stableKey] = voice;
      result.add(voice);
    }
    return result;
  }

  @override
  Future<void> configure({
    required double rate,
    required double pitch,
    required double volume,
  }) async {
    final tts = await _ensure();
    try {
      // flutter_tts uses 0.5 as normal speed; the reader shows 1.0 as normal.
      await tts.setSpeechRate((rate * 0.5).clamp(0.1, 1.0).toDouble());
      await tts.setPitch(pitch.clamp(0.5, 2.0).toDouble());
      await tts.setVolume(volume.clamp(0.0, 1.0).toDouble());
    } on Object catch (error) {
      throw SpeechException(SpeechExceptionKind.failed, '$error');
    }
  }

  @override
  Future<bool> setVoice(SpeechVoice? voice, {String? language}) async {
    final tts = await _ensure();
    if (voice != null) {
      try {
        if (voice.payload.isNotEmpty) {
          await tts.setVoice(Map<String, String>.from(voice.payload));
        }
        if (voice.locale.trim().isNotEmpty) {
          await tts.setLanguage(voice.locale);
        }
        return true;
      } on Object {
        // Fall through to the default voice.
        return false;
      }
    }
    try {
      await tts.clearVoice();
    } on Object {
      // clearVoice is not available on every platform.
    }
    final tag = (language ?? '').trim();
    if (tag.isEmpty) return true;
    bool? available;
    try {
      available = (await tts.isLanguageAvailable(tag)) == true;
    } on Object {
      available = null;
    }
    if (available == true) {
      try {
        await tts.setLanguage(tag);
      } on Object {
        return false;
      }
      return true;
    }
    return available != false;
  }

  @override
  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    final tts = await _ensure();
    _completeSpeak();
    final completer = Completer<void>();
    _speakCompleter = completer;
    try {
      if (!kIsWeb && Platform.isAndroid) {
        await tts.speak(text, focus: true);
      } else {
        await tts.speak(text);
      }
    } on Object catch (error) {
      if (identical(_speakCompleter, completer)) _speakCompleter = null;
      if (!completer.isCompleted) {
        completer.completeError(
          SpeechException(SpeechExceptionKind.failed, '$error'),
        );
      }
    }
    await completer.future;
  }

  @override
  Future<void> stop() async {
    _completeSpeak();
    final tts = _tts;
    if (tts == null) return;
    try {
      await tts.stop();
    } on Object {
      // Stopping when nothing is speaking is safe to ignore.
    }
  }
}
