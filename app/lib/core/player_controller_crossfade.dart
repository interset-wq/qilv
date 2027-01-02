part of 'player_controller.dart';

extension _PlayerControllerCrossfade on PlayerController {
  bool _crossfadeAvailable() {
    if (_disposed || _opening || _recovering || _previewSwitching || !playing) {
      return false;
    }
    if (crossfadeEnabled?.call() != true) return false;
    if (crossfadeDuration <= Duration.zero) return false;
    if (queue.length <= 1 || repeat == PlaybackRepeat.one) return false;
    if (_sleepTimerExpired || sleepTracksRemaining > 0) return false;
    final total = duration > Duration.zero
        ? duration
        : Duration(seconds: current?.duration ?? 0);
    return total > crossfadeDuration * 2;
  }

  void _maybeStartCrossfade() {
    if (_crossfadeActive || _preparingCrossfade) return;
    if (!_crossfadeAvailable()) return;
    final total = duration > Duration.zero
        ? duration
        : Duration(seconds: current?.duration ?? 0);
    final remaining = total - position;
    if (remaining > crossfadeDuration ||
        remaining < const Duration(milliseconds: 250)) {
      return;
    }
    final nextIndex = _nextIndex(automatic: true);
    if (nextIndex < 0 || nextIndex == index) return;
    unawaited(_startCrossfade(nextIndex));
  }

  Future<void> _startCrossfade(int nextIndex) async {
    if (_disposed || _crossfadeActive || _preparingCrossfade) return;
    final generation = ++_crossfadeGeneration;
    _preparingCrossfade = true;
    _crossfadeTargetIndex = nextIndex;
    _crossfadeElapsedMs = 0;
    _crossfadeIncomingVolume = 100;
    _crossfadeResolvedTrack = null;
    _crossfadeQuality = '';
    _crossfadeFormat = '';
    Player? incoming;
    try {
      final target = queue[nextIndex];
      final resolved = await _resolvePlayableTrack(target);
      if (_disposed || generation != _crossfadeGeneration) return;
      final path = resolved.track.path.startsWith('content://')
          ? await const AndroidLibraryBridge().materializeTrack(
              resolved.track.path,
            )
          : resolved.track.path;
      if (path.trim().isEmpty) {
        throw const ApiException('曲目没有可用的播放地址。');
      }
      final incomingVolume = await _resolveNormalizedVolume(
        resolved.track,
        path,
        resolved.headers,
      );
      if (_disposed || generation != _crossfadeGeneration) return;
      _crossfadeIncomingVolume = incomingVolume;
      incoming = _standbyPlayer ??= Player();
      await _configurePlayerVolume(incoming);
      await incoming.pause();
      await incoming.setVolume(0);
      await incoming.open(
        Media(
          path,
          httpHeaders: resolved.headers.isEmpty ? null : resolved.headers,
        ),
        play: false,
      );
      await _applyPlaybackRateTo(incoming);
      if (_disposed || generation != _crossfadeGeneration) {
        if (identical(incoming, _standbyPlayer)) {
          unawaited(incoming.pause().catchError((_) {}));
          unawaited(incoming.setVolume(100).catchError((_) {}));
        }
        return;
      }
      await incoming.seek(Duration.zero);
      await incoming.play();
      if (_disposed || generation != _crossfadeGeneration) {
        if (identical(incoming, _standbyPlayer)) {
          unawaited(incoming.pause().catchError((_) {}));
          unawaited(incoming.setVolume(100).catchError((_) {}));
        }
        return;
      }
      _crossfadeResolvedTrack = resolved.track;
      _crossfadeQuality = resolved.quality;
      _crossfadeFormat = resolved.format;
      _preparingCrossfade = false;
      _crossfadeActive = true;
      _crossfadeElapsedMs = 0;
      _crossfadeTimer?.cancel();
      _crossfadeTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
        _tickCrossfade();
      });
    } catch (_) {
      if (generation != _crossfadeGeneration) return;
      _preparingCrossfade = false;
      _crossfadeActive = false;
      _crossfadeTargetIndex = null;
      _crossfadeResolvedTrack = null;
      _crossfadeQuality = '';
      _crossfadeFormat = '';
      _crossfadeElapsedMs = 0;
      final standby = _standbyPlayer;
      if (standby != null) {
        unawaited(standby.pause().catchError((_) {}));
        unawaited(standby.setVolume(100).catchError((_) {}));
      }
      unawaited(_player.setVolume(_outputVolume).catchError((_) {}));
    }
  }

  void _tickCrossfade() {
    if (!_crossfadeActive) {
      _crossfadeTimer?.cancel();
      _crossfadeTimer = null;
      return;
    }
    final incoming = _standbyPlayer;
    if (incoming == null) {
      _cancelCrossfade();
      return;
    }
    _crossfadeElapsedMs += 50;
    final totalMs = crossfadeDuration.inMilliseconds;
    final progress = totalMs <= 0
        ? 1.0
        : (_crossfadeElapsedMs / totalMs).clamp(0.0, 1.0).toDouble();
    unawaited(
      _player.setVolume(_outputVolume * (1 - progress)).catchError((_) {}),
    );
    unawaited(
      incoming
          .setVolume(_crossfadeIncomingVolume * progress)
          .catchError((_) {}),
    );
    if (progress >= 1) _finishCrossfade();
  }

  void _finishCrossfade() {
    _crossfadeTimer?.cancel();
    _crossfadeTimer = null;
    final incoming = _standbyPlayer;
    final nextIndex = _crossfadeTargetIndex;
    if (incoming == null ||
        nextIndex == null ||
        nextIndex < 0 ||
        nextIndex >= queue.length) {
      _cancelCrossfade();
      return;
    }
    final oldPlayer = _player;
    final resolvedTrack = _crossfadeResolvedTrack;
    final quality = _crossfadeQuality;
    final format = _crossfadeFormat;
    final incomingVolume = _crossfadeIncomingVolume;
    _crossfadeActive = false;
    _preparingCrossfade = false;
    _crossfadeTargetIndex = null;
    _crossfadeResolvedTrack = null;
    _crossfadeQuality = '';
    _crossfadeFormat = '';
    _crossfadeElapsedMs = 0;
    _crossfadeIncomingVolume = 100;
    _crossfadeGeneration++;
    _outputVolume = incomingVolume;
    unawaited(_applyPlaybackRateTo(incoming).catchError((_) {}));
    unawaited(incoming.setVolume(incomingVolume).catchError((_) {}));
    unawaited(oldPlayer.setVolume(100).catchError((_) {}));
    unawaited(oldPlayer.pause().catchError((_) {}));
    if (resolvedTrack != null) {
      final updated = List<LocalTrack>.from(queue);
      updated[nextIndex] = resolvedTrack;
      queue = List.unmodifiable(updated);
    }
    _player = incoming;
    _standbyPlayer = oldPlayer;
    index = nextIndex;
    resolvedQuality = quality;
    resolvedFormat = format;
    error = null;
    _hasMedia = true;
    final incomingPosition = incoming.state.position;
    final incomingDuration = incoming.state.duration;
    position = incomingPosition > Duration.zero
        ? incomingPosition
        : Duration.zero;
    final fallbackDuration = Duration(seconds: current?.duration ?? 0);
    duration = incomingDuration > Duration.zero
        ? incomingDuration
        : fallbackDuration;
    playing = incoming.state.playing;
    _listenToActivePlayer();
    audioHandler?.attach(
      _player,
      onPlay: resume,
      onPause: pause,
      onNext: next,
      onPrevious: previous,
      onStop: stopPlayback,
    );
    final track = current;
    if (track != null) {
      audioHandler?.setTrack(track);
      onPlayed?.call(track);
    }
    _notify();
    _maybeRequestPreviewSwitch();
    unawaited(_prefetchNextVolume());
    unawaited(_saveSnapshot());
  }

  void _cancelCrossfade() {
    _crossfadeGeneration++;
    _crossfadeTimer?.cancel();
    _crossfadeTimer = null;
    final wasActive = _crossfadeActive;
    final wasPreparing = _preparingCrossfade;
    _preparingCrossfade = false;
    _crossfadeActive = false;
    _crossfadeTargetIndex = null;
    _crossfadeResolvedTrack = null;
    _crossfadeQuality = '';
    _crossfadeFormat = '';
    _crossfadeElapsedMs = 0;
    _crossfadeIncomingVolume = 100;
    if (!wasActive && !wasPreparing) return;
    if (wasActive) {
      unawaited(_player.setVolume(_outputVolume).catchError((_) {}));
      final standby = _standbyPlayer;
      if (standby != null) {
        unawaited(standby.pause().catchError((_) {}));
        unawaited(standby.setVolume(100).catchError((_) {}));
      }
      return;
    }
    final standby = _standbyPlayer;
    _standbyPlayer = null;
    if (standby != null) {
      unawaited(standby.dispose().catchError((_) {}));
    }
  }
}
