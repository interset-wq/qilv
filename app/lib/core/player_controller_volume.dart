part of 'player_controller.dart';

extension PlayerControllerVolume on PlayerController {
  bool get _volumeNormalizationActive =>
      volumeNormalizationEnabled?.call() ?? false;

  Future<void> _configurePlayerVolume(Player player) async {
    final platform = player.platform;
    if (platform is! NativePlayer) return;
    try {
      await platform.setProperty('volume-max', '200');
      if (_volumeNormalizationActive &&
          !kIsWeb &&
          defaultTargetPlatform != TargetPlatform.android) {
        await platform.setProperty('replaygain', 'track');
      } else {
        await platform.setProperty('replaygain', 'no');
      }
    } catch (_) {
      // Volume normalization must not prevent the player from starting.
    }
  }

  Future<double> _resolveNormalizedVolume(
    LocalTrack track,
    String path,
    Map<String, String> headers,
  ) async {
    final enabled = _volumeNormalizationActive;
    _lastNormalizationEnabled = enabled;
    final resolver = normalizedVolumeResolver;
    if (!enabled || resolver == null) return 100;
    try {
      final volume = await resolver(
        track,
        path: path,
        headers: headers,
      ).timeout(const Duration(seconds: 7), onTimeout: () => 100);
      if (!volume.isFinite) return 100;
      return volume.clamp(5.0, 200.0).toDouble();
    } catch (_) {
      return 100;
    }
  }

  Future<void> _prefetchNextVolume() async {
    if (_disposed ||
        !_volumeNormalizationActive ||
        normalizedVolumeResolver == null ||
        repeat == PlaybackRepeat.one ||
        queue.length <= 1) {
      return;
    }
    final nextIndex = _nextIndex(automatic: true);
    if (nextIndex < 0 || nextIndex == index || nextIndex >= queue.length) {
      return;
    }
    final target = queue[nextIndex];
    try {
      var path = target.path;
      var headers = const <String, String>{};
      if (target.isRemote && remoteResolver != null) {
        final resolved = await _resolvePlayableTrack(
          target,
          refreshRemote: true,
        );
        path = resolved.track.path;
        headers = resolved.headers;
      }
      if (path.trim().isEmpty) return;
      await normalizedVolumeResolver!(target, path: path, headers: headers);
    } catch (_) {
      // Prefetch is best-effort; actual playback measures the track if needed.
    }
  }

  /// Re-applies the current track's loudness gain when the setting changes.
  Future<void> refreshVolumeNormalization() async {
    final enabled = _volumeNormalizationActive;
    if (_lastNormalizationEnabled == enabled) return;
    _lastNormalizationEnabled = enabled;
    final track = current;
    if (track == null || _opening || _crossfadeActive || _preparingCrossfade) {
      return;
    }
    final generation = ++_volumeRefreshGeneration;
    if (!enabled) {
      _outputVolume = 100;
      try {
        await _configurePlayerVolume(_player);
        await _player.setVolume(100);
      } catch (_) {
        // Keep playback running if the platform player is not ready.
      }
      return;
    }
    if (_currentPlaybackPath.trim().isEmpty) return;
    final volume = await _resolveNormalizedVolume(
      track,
      _currentPlaybackPath,
      _currentPlaybackHeaders,
    );
    if (_disposed ||
        generation != _volumeRefreshGeneration ||
        _opening ||
        _crossfadeActive ||
        !identical(current, track)) {
      return;
    }
    _outputVolume = volume;
    try {
      await _configurePlayerVolume(_player);
      await _player.setVolume(volume);
    } catch (_) {
      // Keep playback running if the platform player is not ready.
    }
  }
}
