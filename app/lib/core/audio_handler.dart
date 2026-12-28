import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:media_kit/media_kit.dart';

import 'models.dart';

/// Bridges the media_kit player to Android/iOS media sessions so playback keeps
/// running in the background with notification and lock-screen controls.
class QilvAudioHandler extends BaseAudioHandler with SeekHandler {
  Player? _player;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  bool _playing = false;
  bool _completed = false;
  bool _buffering = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  Future<void> Function()? _onPlay;
  Future<void> Function()? _onPause;
  Future<void> Function()? _onNext;
  Future<void> Function()? _onPrevious;
  Future<void> Function()? _onStop;

  void attach(
    Player player, {
    required Future<void> Function() onPlay,
    required Future<void> Function() onPause,
    required Future<void> Function() onNext,
    required Future<void> Function() onPrevious,
    required Future<void> Function() onStop,
  }) {
    detach();
    _player = player;
    _onPlay = onPlay;
    _onPause = onPause;
    _onNext = onNext;
    _onPrevious = onPrevious;
    _onStop = onStop;
    _subscriptions.addAll([
      player.stream.playing.listen((value) {
        _playing = value;
        _broadcast();
      }),
      player.stream.completed.listen((value) {
        _completed = value;
        _broadcast();
      }),
      player.stream.buffering.listen((value) {
        _buffering = value;
        _broadcast();
      }),
      player.stream.position.listen((value) {
        _position = value;
        _broadcast();
      }),
      player.stream.duration.listen((value) {
        _duration = value;
        final item = mediaItem.value;
        if (item != null && value > Duration.zero && item.duration != value) {
          mediaItem.add(item.copyWith(duration: value));
        }
        _broadcast();
      }),
    ]);
    _broadcast();
  }

  void detach() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
    _player = null;
  }

  void setTrack(LocalTrack? track) {
    if (track == null) {
      mediaItem.add(null);
    } else {
      mediaItem.add(
        MediaItem(
          id: track.path,
          title: track.title,
          artist: track.artist.isEmpty ? null : track.artist,
          album: track.album.isEmpty ? null : track.album,
          duration: track.duration > 0
              ? Duration(seconds: track.duration)
              : null,
        ),
      );
    }
    _broadcast();
  }

  void _broadcast() {
    final processingState = _player == null
        ? AudioProcessingState.idle
        : _completed
        ? AudioProcessingState.completed
        : _buffering
        ? AudioProcessingState.buffering
        : AudioProcessingState.ready;
    final isPlaying =
        _playing &&
        processingState != AudioProcessingState.idle &&
        processingState != AudioProcessingState.completed;
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          isPlaying ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: processingState,
        playing: isPlaying,
        updatePosition: _position,
        bufferedPosition: _duration,
        speed: 1.0,
      ),
    );
  }

  @override
  Future<void> play() async => _onPlay?.call();

  @override
  Future<void> pause() async => _onPause?.call();

  @override
  Future<void> skipToNext() async => _onNext?.call();

  @override
  Future<void> skipToPrevious() async => _onPrevious?.call();

  @override
  Future<void> seek(Duration position) async => _player?.seek(position);

  @override
  Future<void> stop() async {
    await _onStop?.call();
    mediaItem.add(null);
    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.idle,
        playing: false,
        controls: const [],
      ),
    );
  }
}
