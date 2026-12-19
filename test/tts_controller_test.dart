import 'dart:async';

import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/features/tts/speech_engine.dart';
import 'package:ascbook/features/tts/tts_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeEngine implements SpeechEngine {
  FakeEngine({List<SpeechVoice>? voices})
    : voiceList =
          voices ??
          const [
            SpeechVoice(id: 'v-en', name: 'English', locale: 'en-US'),
            SpeechVoice(id: 'v-es', name: 'Spanish', locale: 'es-ES'),
          ];

  final List<SpeechVoice> voiceList;
  final List<String> spoken = [];
  final List<String> selectedVoices = [];
  final List<double> rates = [];
  int stops = 0;
  bool hold = false;
  String? failOnText;
  String? failOnInit;
  Completer<void>? _active;

  @override
  Future<void> init() async {
    if (failOnInit != null) {
      throw SpeechException(SpeechExceptionKind.unavailable, failOnInit);
    }
  }

  @override
  Future<List<SpeechVoice>> voices() async => voiceList;

  @override
  Future<void> configure({
    required double rate,
    required double pitch,
    required double volume,
  }) async {
    rates.add(rate);
  }

  @override
  Future<bool> setVoice(SpeechVoice? voice, {String? language}) async {
    selectedVoices.add(voice?.id ?? 'default:$language');
    return true;
  }

  @override
  Future<void> speak(String text) async {
    if (text == failOnText) {
      failOnText = null;
      throw const SpeechException(SpeechExceptionKind.failed, 'boom');
    }
    spoken.add(text);
    if (!hold) return;
    final completer = Completer<void>();
    _active = completer;
    await completer.future;
  }

  @override
  Future<void> stop() async {
    stops++;
    final active = _active;
    _active = null;
    if (active != null && !active.isCompleted) active.complete();
  }

  void release() {
    final active = _active;
    _active = null;
    if (active != null && !active.isCompleted) active.complete();
  }
}

class FakeSource implements TtsSource {
  FakeSource(this.utterances, {this.onNext});

  final List<TtsUtterance> utterances;
  final Future<TtsUtterance?> Function(int index)? onNext;
  int index = 0;
  bool disposed = false;
  final List<String?> shown = [];
  final List<bool> follows = [];

  @override
  Future<TtsUtterance?> next() async {
    final custom = onNext;
    if (custom != null) return custom(index);
    if (index >= utterances.length) return null;
    return utterances[index++];
  }

  @override
  Future<void> show(
    TtsUtterance? utterance, {
    required bool follow,
    bool highlight = true,
  }) async {
    shown.add(utterance?.text);
    follows.add(follow);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

void main() {
  test('plays through utterances and ends the book', () async {
    final engine = FakeEngine();
    final source = FakeSource(const [
      TtsUtterance(text: 'One.', language: 'en-US', chapter: 0),
      TtsUtterance(text: 'Two.', language: 'en-US', chapter: 0),
    ]);
    TtsEndReason? ended;
    final controller = TtsController(
      engine: engine,
      onEnded: (reason) => ended = reason,
    );
    addTearDown(controller.dispose);

    await controller.start(
      settings: const TtsSettings(rate: 1.25, volume: 0.5),
      sourceFactory: (_, _) async => source,
      bookLanguage: 'en-US',
    );
    await pumpEventQueue();

    expect(engine.spoken, ['One.', 'Two.']);
    expect(engine.rates, [1.25, 1.25]);
    expect(engine.selectedVoices.first, 'v-en');
    expect(source.shown, ['One.', 'Two.', null]);
    expect(source.disposed, isTrue);
    expect(controller.state, TtsPlaybackState.idle);
    expect(ended, TtsEndReason.endOfBook);
  });

  test('empty source ends with no speakable text', () async {
    final engine = FakeEngine();
    TtsEndReason? ended;
    final controller = TtsController(
      engine: engine,
      onEnded: (reason) => ended = reason,
    );
    addTearDown(controller.dispose);

    await controller.start(
      settings: const TtsSettings(),
      sourceFactory: (_, _) async => FakeSource(const []),
    );
    await pumpEventQueue();

    expect(engine.spoken, isEmpty);
    expect(controller.state, TtsPlaybackState.idle);
    expect(ended, TtsEndReason.noSpeakableText);
  });

  test('pause keeps the sentence and resume repeats it', () async {
    final engine = FakeEngine()..hold = true;
    final source = FakeSource(const [
      TtsUtterance(text: 'One.', chapter: 0),
      TtsUtterance(text: 'Two.', chapter: 0),
    ]);
    final controller = TtsController(engine: engine);
    addTearDown(controller.dispose);

    await controller.start(
      settings: const TtsSettings(),
      sourceFactory: (_, _) async => source,
    );
    await pumpEventQueue();
    expect(controller.isPlaying, isTrue);
    expect(controller.currentText, 'One.');
    expect(engine.spoken, ['One.']);

    await controller.pause();
    expect(controller.state, TtsPlaybackState.paused);
    expect(controller.currentText, 'One.');
    expect(engine.stops, greaterThanOrEqualTo(1));

    engine.hold = false;
    await controller.resume();
    await pumpEventQueue();
    expect(engine.spoken, ['One.', 'One.', 'Two.']);
    expect(controller.state, TtsPlaybackState.idle);
  });

  test('stop releases the source and ignores stale callbacks', () async {
    final engine = FakeEngine()..hold = true;
    final source = FakeSource(const [
      TtsUtterance(text: 'One.'),
      TtsUtterance(text: 'Two.'),
    ]);
    final controller = TtsController(engine: engine);
    addTearDown(controller.dispose);

    await controller.start(
      settings: const TtsSettings(),
      sourceFactory: (_, _) async => source,
    );
    await pumpEventQueue();
    expect(engine.spoken, ['One.']);

    await controller.stop();
    await pumpEventQueue();
    expect(controller.state, TtsPlaybackState.idle);
    expect(controller.currentText, '');
    expect(source.disposed, isTrue);
    expect(source.shown.last, isNull);
    expect(engine.spoken, ['One.']);
  });

  test('missing saved voice falls back and notifies once', () async {
    final engine = FakeEngine();
    final notices = <TtsNotice>[];
    final controller = TtsController(engine: engine, onNotice: notices.add);
    addTearDown(controller.dispose);

    await controller.start(
      settings: const TtsSettings(
        voiceId: 'gone',
        voiceName: 'Gone voice',
        voiceLocale: 'en-US',
      ),
      sourceFactory: (_, _) async =>
          FakeSource(const [TtsUtterance(text: 'Hi.')]),
    );
    await pumpEventQueue();

    expect(notices, [TtsNotice.voiceUnavailable]);
    expect(engine.spoken, ['Hi.']);
  });

  test('voice change restarts the current sentence', () async {
    final engine = FakeEngine()..hold = true;
    final controller = TtsController(engine: engine);
    addTearDown(controller.dispose);

    await controller.start(
      settings: const TtsSettings(),
      sourceFactory: (_, _) async => FakeSource(const [
        TtsUtterance(text: 'One.'),
        TtsUtterance(text: 'Two.'),
      ]),
    );
    await pumpEventQueue();
    expect(engine.spoken, ['One.']);

    engine.hold = false;
    await controller.applySettings(
      const TtsSettings(
        voiceId: 'v-es',
        voiceName: 'Spanish',
        voiceLocale: 'es-ES',
      ),
    );
    await pumpEventQueue();

    expect(engine.spoken, ['One.', 'One.', 'Two.']);
    expect(engine.selectedVoices.last, 'v-es');
    expect(controller.state, TtsPlaybackState.idle);
  });

  test('engine error pauses with an error and retry continues', () async {
    final engine = FakeEngine()..failOnText = 'One.';
    final controller = TtsController(engine: engine);
    addTearDown(controller.dispose);

    await controller.start(
      settings: const TtsSettings(),
      sourceFactory: (_, _) async => FakeSource(const [
        TtsUtterance(text: 'One.'),
        TtsUtterance(text: 'Two.'),
      ]),
    );
    await pumpEventQueue();
    expect(controller.state, TtsPlaybackState.paused);
    expect(controller.error, isNotNull);
    expect(engine.spoken, isEmpty);

    await controller.retry();
    await pumpEventQueue();
    expect(controller.error, isNull);
    expect(engine.spoken, ['One.', 'Two.']);
    expect(controller.state, TtsPlaybackState.idle);
  });

  test('sleep timer pauses playback', () async {
    final engine = FakeEngine()..hold = true;
    final controller = TtsController(engine: engine);
    addTearDown(controller.dispose);

    await controller.start(
      settings: const TtsSettings(),
      sourceFactory: (_, _) async =>
          FakeSource(const [TtsUtterance(text: 'One.')]),
    );
    await pumpEventQueue();
    controller.setSleepTimer(const Duration(milliseconds: 20));
    expect(controller.sleepEndsAt, isNotNull);

    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(controller.state, TtsPlaybackState.paused);
    expect(controller.isActive, isTrue);
  });

  test('end-of-chapter sleep timer pauses at the next chapter', () async {
    final engine = FakeEngine()..hold = true;
    final controller = TtsController(engine: engine);
    addTearDown(controller.dispose);

    await controller.start(
      settings: const TtsSettings(),
      sourceFactory: (_, _) async => FakeSource(const [
        TtsUtterance(text: 'C0 a', chapter: 0),
        TtsUtterance(text: 'C0 b', chapter: 0),
        TtsUtterance(text: 'C1 a', chapter: 1),
      ]),
    );
    await pumpEventQueue();
    controller.setSleepTimer(null, endOfChapter: true);
    expect(controller.sleepAtChapterEnd, isTrue);

    engine.hold = false;
    engine.release();
    await pumpEventQueue();
    expect(engine.spoken, ['C0 a', 'C0 b']);
    expect(controller.state, TtsPlaybackState.paused);
    expect(controller.currentText, 'C1 a');
  });

  test('jumpToVisible reopens the source at the visible position', () async {
    final engine = FakeEngine()..hold = true;
    final factoryCalls = <TtsUtterance?>[];
    final controller = TtsController(engine: engine);
    addTearDown(controller.dispose);

    await controller.start(
      settings: const TtsSettings(followSpeech: false),
      sourceFactory: (settings, from) async {
        factoryCalls.add(from);
        return FakeSource(const [
          TtsUtterance(text: 'One.'),
          TtsUtterance(text: 'Two.'),
        ]);
      },
    );
    await pumpEventQueue();
    expect(engine.spoken, ['One.']);

    engine.hold = false;
    await controller.jumpToVisible();
    await pumpEventQueue();
    expect(factoryCalls.length, 2);
    expect(factoryCalls.last, isNull);
    expect(controller.state, TtsPlaybackState.idle);
  });
}
