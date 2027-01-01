import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/animation.dart';

/// Thin playback boundary so cue timing can be tested without audio hardware.
abstract interface class SoundtrackAudio {
  /// Starts looping the bundled asset at [assetPath] (relative to `assets/`),
  /// fading in to [volume] over [fadeIn]. Replaces any current track.
  Future<void> playAsset(
    String assetPath, {
    required double volume,
    Duration fadeIn = Duration.zero,
  });

  /// Starts looping the local audio file at [filePath], fading in to [volume]
  /// over [fadeIn]. Replaces any current track.
  Future<void> playFile(
    String filePath, {
    required double volume,
    Duration fadeIn = Duration.zero,
  });

  /// Changes the volume of the current track immediately.
  Future<void> setVolume(double volume);

  /// Stops playback, optionally fading out first.
  Future<void> stop({Duration fadeOut = Duration.zero});

  /// Releases the underlying player.
  Future<void> dispose();
}

/// [SoundtrackAudio] backed by `audioplayers`.
class AudioPlayersSoundtrackAudio implements SoundtrackAudio {
  AudioPlayersSoundtrackAudio() : _player = AudioPlayer() {
    unawaited(_player.setReleaseMode(ReleaseMode.loop).catchError((_) {}));
    unawaited(
      _player
          .setAudioContext(
            AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers)
                .build(),
          )
          .catchError((_) {}),
    );
  }

  final AudioPlayer _player;
  int _generation = 0;
  double _volume = 0;
  bool _disposed = false;

  @override
  Future<void> playAsset(
    String assetPath, {
    required double volume,
    Duration fadeIn = Duration.zero,
  }) => _playSource(AssetSource(assetPath), volume: volume, fadeIn: fadeIn);

  @override
  Future<void> playFile(
    String filePath, {
    required double volume,
    Duration fadeIn = Duration.zero,
  }) => _playSource(DeviceFileSource(filePath), volume: volume, fadeIn: fadeIn);

  Future<void> _playSource(
    Source source, {
    required double volume,
    Duration fadeIn = Duration.zero,
  }) async {
    if (_disposed) return;
    final generation = ++_generation;
    _volume = volume.clamp(0.0, 1.0);
    await _player.stop();
    if (generation != _generation || _disposed) return;
    await _player.setReleaseMode(ReleaseMode.loop);
    final startVolume = fadeIn > Duration.zero ? 0.0 : _volume;
    await _player.play(source, volume: startVolume);
    if (generation != _generation || _disposed) return;
    if (fadeIn > Duration.zero) {
      unawaited(_fadeIn(fadeIn, generation));
    }
  }

  Future<void> _fadeIn(Duration duration, int generation) async {
    const steps = 12;
    final interval = duration ~/ steps;
    for (var step = 1; step <= steps; step++) {
      await Future<void>.delayed(interval);
      if (generation != _generation || _disposed) return;
      final eased = Curves.easeOutCubic.transform(step / steps);
      await _player.setVolume(_volume * eased);
    }
  }

  @override
  Future<void> setVolume(double volume) async {
    if (_disposed) return;
    _volume = volume.clamp(0.0, 1.0);
    // An in-flight fade-in reads [_volume], so storing it is enough to retarget
    // the fade; otherwise apply it immediately.
    await _player.setVolume(_volume);
  }

  @override
  Future<void> stop({Duration fadeOut = Duration.zero}) async {
    if (_disposed) return;
    final generation = ++_generation;
    if (fadeOut <= Duration.zero) {
      await _player.stop();
      return;
    }
    const steps = 8;
    final interval = fadeOut ~/ steps;
    final from = _volume;
    for (var step = 1; step <= steps; step++) {
      await Future<void>.delayed(interval);
      if (generation != _generation || _disposed) return;
      final eased = 1 - Curves.easeInCubic.transform(step / steps);
      await _player.setVolume(from * eased);
    }
    if (generation != _generation || _disposed) return;
    await _player.stop();
    await _player.setVolume(_volume);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    await _player.dispose();
  }
}
