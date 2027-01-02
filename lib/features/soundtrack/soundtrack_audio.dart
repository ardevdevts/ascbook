import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/animation.dart';

/// Thin playback boundary so cue timing can be tested without audio hardware.
abstract interface class SoundtrackAudio {
  /// Starts looping the asset at [assetPath] (relative to `assets/`),
  /// fading in to [volume] over [fadeIn]. When a track is already playing and
  /// [crossfade] is positive, fades that track out while this one fades in
  /// over [crossfade] instead of stopping it first.
  Future<void> playAsset(
    String assetPath, {
    required double volume,
    Duration fadeIn = Duration.zero,
    Duration crossfade = Duration.zero,
  });

  /// Starts looping the local audio file at [filePath], fading in to [volume]
  /// over [fadeIn]. When a track is already playing and [crossfade] is
  /// positive, fades that track out while this one fades in over [crossfade]
  /// instead of stopping it first.
  Future<void> playFile(
    String filePath, {
    required double volume,
    Duration fadeIn = Duration.zero,
    Duration crossfade = Duration.zero,
  });

  /// Changes the volume of the current track.
  Future<void> setVolume(double volume);

  /// Stops playback, optionally fading out first.
  Future<void> stop({Duration fadeOut = Duration.zero});

  /// Releases the underlying players.
  Future<void> dispose();
}

/// Minimal audio-player surface used by [AudioPlayersSoundtrackAudio].
///
/// Injectable so overlapping crossfades can be tested without audio hardware.
abstract interface class SoundtrackAudioPlayer {
  Future<void> setReleaseMode(ReleaseMode mode);
  Future<void> setAudioContext(AudioContext context);
  Future<void> play(Source source, {double? volume});
  Future<void> setVolume(double volume);
  Future<void> stop();
  Future<void> dispose();
}

class _AudioplayersPlayer implements SoundtrackAudioPlayer {
  _AudioplayersPlayer(this._player);

  final AudioPlayer _player;

  @override
  Future<void> setReleaseMode(ReleaseMode mode) => _player.setReleaseMode(mode);

  @override
  Future<void> setAudioContext(AudioContext context) =>
      _player.setAudioContext(context);

  @override
  Future<void> play(Source source, {double? volume}) =>
      _player.play(source, volume: volume);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}

/// [SoundtrackAudio] backed by two `audioplayers` players so consecutive
/// tracks can overlap during a real crossfade.
class AudioPlayersSoundtrackAudio implements SoundtrackAudio {
  AudioPlayersSoundtrackAudio({SoundtrackAudioPlayer Function()? playerFactory}) {
    final create = playerFactory ?? _defaultPlayer;
    _players = [create(), create()];
    final context = AudioContextConfig(
      focus: AudioContextConfigFocus.mixWithOthers,
    ).build();
    for (final player in _players) {
      unawaited(player.setReleaseMode(ReleaseMode.loop).catchError((_) {}));
      unawaited(player.setAudioContext(context).catchError((_) {}));
    }
  }

  static SoundtrackAudioPlayer _defaultPlayer() =>
      _AudioplayersPlayer(AudioPlayer());

  late final List<SoundtrackAudioPlayer> _players;
  Future<void> _tail = Future.value();
  int _generation = 0;
  double _volume = 0;
  bool _disposed = false;
  int _activeIndex = -1;
  double _activeLevel = 0;
  bool _fading = false;

  int _otherIndex(int index) => index == 0 ? 1 : 0;

  Future<void> _enqueue(Future<void> Function() action) {
    final next = _tail.then((_) async {
      if (_disposed) return;
      await action();
    });
    _tail = next.catchError((Object _) {});
    return next;
  }

  @override
  Future<void> playAsset(
    String assetPath, {
    required double volume,
    Duration fadeIn = Duration.zero,
    Duration crossfade = Duration.zero,
  }) => _enqueue(
    () => _playSource(
      AssetSource(assetPath),
      volume: volume,
      fadeIn: fadeIn,
      crossfade: crossfade,
    ),
  );

  @override
  Future<void> playFile(
    String filePath, {
    required double volume,
    Duration fadeIn = Duration.zero,
    Duration crossfade = Duration.zero,
  }) => _enqueue(
    () => _playSource(
      DeviceFileSource(filePath),
      volume: volume,
      fadeIn: fadeIn,
      crossfade: crossfade,
    ),
  );

  Future<void> _playSource(
    Source source, {
    required double volume,
    Duration fadeIn = Duration.zero,
    Duration crossfade = Duration.zero,
  }) async {
    if (_disposed) return;
    final generation = ++_generation;
    _fading = false;
    final targetVolume = volume.clamp(0.0, 1.0);
    _volume = targetVolume;
    final hasActive = _activeIndex >= 0;
    final outgoingIndex = _activeIndex;
    final incomingIndex = hasActive ? _otherIndex(outgoingIndex) : 0;
    final incoming = _players[incomingIndex];
    final outgoing = hasActive ? _players[outgoingIndex] : null;
    final outgoingLevel = _activeLevel;
    final shouldCrossfade = outgoing != null && crossfade > Duration.zero;

    try {
      if (!hasActive) {
        await Future.wait([for (final player in _players) player.stop()]);
        if (generation != _generation || _disposed) return;
      } else {
        await incoming.stop();
        if (generation != _generation || _disposed) return;
        if (!shouldCrossfade) {
          await outgoing!.stop();
          if (generation != _generation || _disposed) return;
        }
      }
      await incoming.setReleaseMode(ReleaseMode.loop);
      if (generation != _generation || _disposed) return;
      final fadeDuration = shouldCrossfade ? crossfade : fadeIn;
      final startVolume = fadeDuration > Duration.zero ? 0.0 : targetVolume;
      await incoming.play(source, volume: startVolume);
      if (generation != _generation || _disposed) {
        unawaited(incoming.stop());
        return;
      }
      _activeIndex = incomingIndex;
      _activeLevel = startVolume;
      if (shouldCrossfade) {
        _fading = true;
        unawaited(
          _crossfade(
            outgoing,
            incoming,
            generation,
            crossfade,
            outgoingLevel,
          ),
        );
      } else if (fadeIn > Duration.zero) {
        _fading = true;
        unawaited(_fadeIn(incoming, generation, fadeIn));
      } else {
        _activeLevel = targetVolume;
      }
    } on Object {
      if (generation != _generation || _disposed) return;
      rethrow;
    }
  }

  Duration _stepInterval(Duration total, int steps) {
    final micros = total.inMicroseconds ~/ steps;
    return Duration(microseconds: micros < 1 ? 1 : micros);
  }

  Future<void> _fadeIn(
    SoundtrackAudioPlayer player,
    int generation,
    Duration duration,
  ) async {
    const steps = 12;
    final interval = _stepInterval(duration, steps);
    for (var step = 1; step <= steps; step++) {
      await Future<void>.delayed(interval);
      if (generation != _generation || _disposed) return;
      final eased = Curves.easeOutCubic.transform(step / steps);
      final value = _volume * eased;
      await player.setVolume(value);
      if (generation != _generation || _disposed) return;
      _activeLevel = value;
    }
    if (generation != _generation || _disposed) return;
    _fading = false;
    await player.setVolume(_volume);
    if (generation != _generation || _disposed) return;
    _activeLevel = _volume;
  }

  Future<void> _crossfade(
    SoundtrackAudioPlayer outgoing,
    SoundtrackAudioPlayer incoming,
    int generation,
    Duration duration,
    double outgoingLevel,
  ) async {
    const steps = 20;
    final interval = _stepInterval(duration, steps);
    for (var step = 1; step <= steps; step++) {
      await Future<void>.delayed(interval);
      if (generation != _generation || _disposed) return;
      final progress = Curves.easeInOutCubic.transform(step / steps);
      final incomingVolume = _volume * progress;
      final outgoingVolume = outgoingLevel * (1 - progress);
      await incoming.setVolume(incomingVolume);
      if (generation != _generation || _disposed) return;
      _activeLevel = incomingVolume;
      await outgoing.setVolume(outgoingVolume);
      if (generation != _generation || _disposed) return;
    }
    if (generation != _generation || _disposed) return;
    _fading = false;
    await outgoing.stop();
    if (generation != _generation || _disposed) return;
    await outgoing.setVolume(0);
    if (generation != _generation || _disposed) return;
    await incoming.setVolume(_volume);
    if (generation != _generation || _disposed) return;
    _activeLevel = _volume;
  }

  @override
  Future<void> setVolume(double volume) async {
    if (_disposed) return;
    _volume = volume.clamp(0.0, 1.0);
    if (_fading) return;
    final index = _activeIndex;
    if (index < 0) return;
    await _players[index].setVolume(_volume);
    if (_disposed || _activeIndex != index) return;
    _activeLevel = _volume;
  }

  @override
  Future<void> stop({Duration fadeOut = Duration.zero}) => _enqueue(() async {
    if (_disposed) return;
    final generation = ++_generation;
    _fading = false;
    final activeIndex = _activeIndex;
    final level = _activeLevel;
    _activeIndex = -1;
    _activeLevel = 0;
    if (activeIndex < 0) {
      await Future.wait([for (final player in _players) player.stop()]);
      return;
    }
    final active = _players[activeIndex];
    final other = _players[_otherIndex(activeIndex)];
    if (fadeOut <= Duration.zero) {
      await active.stop();
      await other.stop();
      return;
    }
    _fading = true;
    unawaited(_fadeOutAndStop(active, other, generation, level, fadeOut));
  });

  Future<void> _fadeOutAndStop(
    SoundtrackAudioPlayer active,
    SoundtrackAudioPlayer other,
    int generation,
    double from,
    Duration duration,
  ) async {
    const steps = 12;
    final interval = _stepInterval(duration, steps);
    for (var step = 1; step <= steps; step++) {
      await Future<void>.delayed(interval);
      if (generation != _generation || _disposed) return;
      final eased = 1 - Curves.easeInCubic.transform(step / steps);
      await active.setVolume(from * eased);
      if (generation != _generation || _disposed) return;
    }
    if (generation != _generation || _disposed) return;
    _fading = false;
    await active.stop();
    if (generation != _generation || _disposed) return;
    await active.setVolume(_volume);
    if (generation != _generation || _disposed) return;
    await other.stop();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _fading = false;
    _activeIndex = -1;
    _activeLevel = 0;
    await _tail.catchError((Object _) {});
    await Future.wait([for (final player in _players) player.dispose()]);
  }
}
