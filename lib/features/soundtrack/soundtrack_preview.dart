import 'dart:async';

import 'package:flutter/foundation.dart';

import 'soundtrack_audio.dart';
import 'soundtrack_models.dart';

/// Preview player shared by soundtrack settings and the music library.
///
/// The audio player is created lazily so opening a screen does not touch
/// platform audio until the reader previews a track.
class SoundtrackPreviewController extends ChangeNotifier {
  SoundtrackPreviewController(
    this._audioFactory, {
    required this.onError,
    this.autoStop = const Duration(seconds: 24),
  });

  final SoundtrackAudio Function() _audioFactory;
  final VoidCallback onError;
  final Duration autoStop;

  SoundtrackAudio? _audio;
  String? _playingId;
  Timer? _autoStop;
  int _generation = 0;
  bool _disposed = false;

  SoundtrackAudio get _player => _audio ??= _audioFactory();
  String? get playingId => _playingId;

  Future<void> toggle(SoundtrackTrack track, double volume) async {
    if (_playingId == track.id) {
      await _stop(notify: true);
      return;
    }
    await _stop(notify: false);
    if (_disposed) return;
    final generation = ++_generation;
    _playingId = track.id;
    notifyListeners();
    try {
      if (track.isBundled && track.assetPath.isNotEmpty) {
        await _player.playAsset(
          track.assetPath,
          volume: clampSoundtrackVolume(volume),
          fadeIn: const Duration(milliseconds: 250),
        );
      } else if (track.localPath != null && track.localPath!.isNotEmpty) {
        await _player.playFile(
          track.localPath!,
          volume: clampSoundtrackVolume(volume),
          fadeIn: const Duration(milliseconds: 250),
        );
      } else {
        throw StateError('The track has no audio source.');
      }
    } on Object {
      if (_disposed || generation != _generation) return;
      _playingId = null;
      notifyListeners();
      onError();
      return;
    }
    if (_disposed || generation != _generation) {
      unawaited(_player.stop());
      return;
    }
    _autoStop = Timer(autoStop, () {
      unawaited(_stop(notify: true));
    });
  }

  Future<void> stop({bool notify = true}) => _stop(notify: notify);

  Future<void> _stop({required bool notify}) async {
    _autoStop?.cancel();
    _autoStop = null;
    _generation++;
    final wasPlaying = _playingId != null;
    _playingId = null;
    if (notify && wasPlaying) notifyListeners();
    if (wasPlaying) {
      await _player.stop(fadeOut: const Duration(milliseconds: 300));
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _autoStop?.cancel();
    _generation++;
    _playingId = null;
    final audio = _audio;
    _audio = null;
    if (audio != null) {
      unawaited(audio.stop());
      unawaited(audio.dispose());
    }
    super.dispose();
  }
}
