import 'package:ascbook/features/soundtrack/soundtrack_audio.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePlayer implements SoundtrackAudioPlayer {
  final List<String> calls = [];
  final List<double> volumeHistory = [];
  String? source;
  double? currentVolume;
  bool playing = false;
  bool disposed = false;

  @override
  Future<void> setReleaseMode(ReleaseMode mode) async {
    calls.add('releaseMode');
  }

  @override
  Future<void> setAudioContext(AudioContext context) async {
    calls.add('audioContext');
  }

  @override
  Future<void> play(Source source, {double? volume}) async {
    calls.add('play');
    this.source = switch (source) {
      AssetSource(:final path) => path,
      DeviceFileSource(:final path) => path,
      _ => source.toString(),
    };
    playing = true;
    if (volume != null) {
      currentVolume = volume;
      volumeHistory.add(volume);
    }
  }

  @override
  Future<void> setVolume(double volume) async {
    calls.add('setVolume');
    currentVolume = volume;
    volumeHistory.add(volume);
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    playing = false;
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    playing = false;
    disposed = true;
  }
}

({AudioPlayersSoundtrackAudio audio, List<_FakePlayer> players}) _audio() {
  final players = <_FakePlayer>[];
  final audio = AudioPlayersSoundtrackAudio(
    playerFactory: () {
      final player = _FakePlayer();
      players.add(player);
      return player;
    },
  );
  return (audio: audio, players: players);
}

void main() {
  test('crossfades overlap two players and stop the outgoing track', () async {
    final setup = _audio();
    final audio = setup.audio;
    final players = setup.players;
    addTearDown(audio.dispose);

    await audio.playAsset('first.mp3', volume: 0.8);
    final first = players.singleWhere((player) => player.playing);
    expect(first.source, 'first.mp3');
    expect(first.currentVolume, closeTo(0.8, 1e-9));

    await audio.playAsset(
      'second.mp3',
      volume: 0.6,
      fadeIn: const Duration(milliseconds: 20),
      crossfade: const Duration(milliseconds: 100),
    );
    final second = players.singleWhere(
      (player) => player != first && player.playing,
    );
    expect(second.source, 'second.mp3');
    expect(first.playing, isTrue);
    expect(second.currentVolume, 0.0);

    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(first.playing, isTrue);
    expect(second.playing, isTrue);
    expect(second.currentVolume!, greaterThan(0.0));
    expect(second.currentVolume!, lessThan(0.6));
    expect(first.currentVolume!, lessThan(0.8));

    await Future<void>.delayed(const Duration(milliseconds: 140));
    expect(first.playing, isFalse);
    expect(second.playing, isTrue);
    expect(second.currentVolume, closeTo(0.6, 1e-9));

    await audio.setVolume(0.35);
    expect(second.currentVolume, closeTo(0.35, 1e-9));
    await audio.setVolume(5);
    expect(second.currentVolume, 1.0);
    await audio.setVolume(-1);
    expect(second.currentVolume, 0.0);
  });

  test('a new track during a crossfade leaves only the newest playing', () async {
    final setup = _audio();
    final audio = setup.audio;
    final players = setup.players;
    addTearDown(audio.dispose);

    await audio.playAsset('first.mp3', volume: 0.5);
    await audio.playFile(
      '/tmp/second.mp3',
      volume: 0.5,
      crossfade: const Duration(milliseconds: 120),
    );
    await Future<void>.delayed(const Duration(milliseconds: 25));
    await audio.playAsset(
      'third.mp3',
      volume: 0.4,
      crossfade: const Duration(milliseconds: 60),
    );
    await Future<void>.delayed(const Duration(milliseconds: 140));

    final playing = players.where((player) => player.playing).toList();
    expect(playing, hasLength(1));
    expect(playing.single.source, 'third.mp3');
    expect(playing.single.currentVolume, closeTo(0.4, 1e-9));
  });

  test('stop fades out and stops both players; dispose releases both', () async {
    final setup = _audio();
    final audio = setup.audio;
    final players = setup.players;

    await audio.playAsset('first.mp3', volume: 0.7);
    await audio.playAsset(
      'second.mp3',
      volume: 0.5,
      crossfade: const Duration(milliseconds: 80),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await audio.stop(fadeOut: const Duration(milliseconds: 60));
    await Future<void>.delayed(const Duration(milliseconds: 120));

    expect(players.any((player) => player.playing), isFalse);
    expect(players.every((player) => !player.playing), isTrue);
    expect(players.every((player) => player.calls.contains('stop')), isTrue);

    await audio.dispose();
    expect(players.every((player) => player.disposed), isTrue);
  });

  test('without a crossfade the outgoing track stops before the next starts', () async {
    final setup = _audio();
    final audio = setup.audio;
    final players = setup.players;
    addTearDown(audio.dispose);

    await audio.playAsset('first.mp3', volume: 0.7);
    await audio.playAsset('second.mp3', volume: 0.4);

    final playing = players.where((player) => player.playing).toList();
    expect(playing, hasLength(1));
    expect(playing.single.source, 'second.mp3');
    expect(playing.single.currentVolume, closeTo(0.4, 1e-9));
  });
}
