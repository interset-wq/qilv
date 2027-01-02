part of 'player_controller.dart';

String _recoveryTrackKey(LocalTrack track) => track.isRemote
    ? 'remote:${track.remoteSource}:${track.remoteId}'
    : 'local:${track.path}';

extension _PlayerControllerRecovery on PlayerController {
  void _requestRecovery() {
    if (_disposed || current == null) return;
    _previewSwitchGeneration++;
    _previewSwitchPending = false;
    _cancelCrossfade();
    playing = false;
    if (_recovering) {
      _recoveryPending = true;
      return;
    }
    error = null;
    _notify();
    unawaited(_runRecovery());
  }

  Future<void> _runRecovery() async {
    if (_recovering || _disposed) return;
    _recovering = true;
    try {
      await _recoverOrSkip();
    } finally {
      _recovering = false;
      if (_recoveryPending && !_disposed) {
        _recoveryPending = false;
        unawaited(_runRecovery());
      } else {
        _notify();
        if (!_disposed) _maybeRequestPreviewSwitch();
      }
    }
  }

  /// Recovers the current track in place: refresh a remote stream URL, then
  /// try multiple alternate providers, and only skip forward after they are
  /// exhausted. This keeps playback moving instead of stopping on a single
  /// unplayable track or a bad alternate candidate.
  Future<void> _recoverOrSkip() async {
    final failedIndices = <int>{};
    var sameSourceTried = false;
    var sourceSwitchAttempts = 0;
    var excludedSources = <String>{};
    while (!_disposed && queue.isNotEmpty) {
      final track = current;
      final currentIndex = index;
      if (track == null || currentIndex < 0) return;
      final resumeAt = position > const Duration(seconds: 2) ? position : null;
      if (!sameSourceTried && track.isRemote && remoteResolver != null) {
        final now = DateTime.now();
        final trackKey = _recoveryTrackKey(track);
        _recentRecoveryRetries.removeWhere(
          (_, attemptedAt) =>
              now.difference(attemptedAt) >= const Duration(seconds: 8),
        );
        final recentlyRetried = _recentRecoveryRetries.containsKey(trackKey);
        if (!recentlyRetried) {
          sameSourceTried = true;
          _recentRecoveryRetries[trackKey] = now;
          resolvedQuality = '';
          resolvedFormat = '';
          final opened = await _openCurrent(
            autoPlay: true,
            seekTo: resumeAt,
            refreshRemote: true,
            recordPlay: false,
            allowRecovery: false,
            exposeError: false,
            allowPreviewSwitch: false,
          );
          if (opened) {
            await _saveSnapshot();
            return;
          }
        }
      }
      if (sourceSwitchAttempts < _maxSourceSwitchAttempts &&
          track.isRemote &&
          sourceSwitchResolver != null) {
        if (excludedSources.isEmpty) {
          excludedSources.add(track.remoteSource);
        }
        while (!_disposed &&
            index == currentIndex &&
            sourceSwitchAttempts < _maxSourceSwitchAttempts) {
          LocalTrack? replacement;
          try {
            replacement = await sourceSwitchResolver!(
              track,
              excludedSources: Set<String>.unmodifiable(excludedSources),
            );
          } catch (_) {
            replacement = null;
          }
          if (_disposed || index != currentIndex || replacement == null) break;
          final replacementSource = replacement.remoteSource.trim();
          if (replacementSource.isNotEmpty) {
            excludedSources.add(replacementSource);
          }
          sourceSwitchAttempts++;
          final updated = List<LocalTrack>.from(queue);
          updated[currentIndex] = replacement;
          queue = List.unmodifiable(updated);
          _queueMeta = _queueMeta?.copyWith(
            tracks: queue,
            trackCount: queue.length,
            loaded: true,
          );
          resolvedQuality = '';
          resolvedFormat = '';
          _notify();
          final opened = await _openCurrent(
            autoPlay: true,
            seekTo: resumeAt,
            refreshRemote: true,
            recordPlay: false,
            allowRecovery: false,
            exposeError: false,
            allowPreviewSwitch: false,
          );
          if (opened) {
            await _saveSnapshot();
            return;
          }
          if (!_disposed && index == currentIndex) {
            final restored = List<LocalTrack>.from(queue);
            restored[currentIndex] = track;
            queue = List.unmodifiable(restored);
            _queueMeta = _queueMeta?.copyWith(
              tracks: queue,
              trackCount: queue.length,
            );
            _notify();
          }
        }
      }
      failedIndices.add(currentIndex);
      final nextIndex = _nextRecoveryIndex(failedIndices);
      if (nextIndex == null) {
        await _player.pause();
        playing = false;
        _hasMedia = false;
        position = Duration.zero;
        error = '暂时没有可播放的曲目，请稍后重试。';
        _notify();
        await _saveSnapshot();
        return;
      }
      index = nextIndex;
      sameSourceTried = false;
      sourceSwitchAttempts = 0;
      excludedSources = <String>{};
      position = Duration.zero;
      error = null;
      resolvedQuality = '';
      resolvedFormat = '';
      _notify();
      final opened = await _openCurrent(
        autoPlay: true,
        recordPlay: true,
        allowRecovery: false,
        exposeError: false,
        allowPreviewSwitch: false,
      );
      if (opened) {
        await _saveSnapshot();
        return;
      }
    }
  }

  int? _nextRecoveryIndex(Set<int> failed) {
    if (queue.isEmpty || queue.length == 1) return null;
    final count = queue.length;
    if (shuffle) {
      for (var attempt = 0; attempt < count * 2; attempt++) {
        final candidate = _random.nextInt(count);
        if (!failed.contains(candidate)) return candidate;
      }
      for (var index = 0; index < count; index++) {
        if (!failed.contains(index)) return index;
      }
      return null;
    }
    var candidate = index + 1;
    if (candidate >= count) {
      if (repeat == PlaybackRepeat.off) return null;
      candidate = 0;
    }
    for (var step = 0; step < count; step++) {
      if (!failed.contains(candidate)) return candidate;
      candidate++;
      if (candidate >= count) {
        if (repeat == PlaybackRepeat.off) return null;
        candidate = 0;
      }
    }
    return null;
  }
}

extension _PlayerControllerPreviewSwitch on PlayerController {
  bool get _previewAutoSwitchEnabled =>
      previewAutoSwitchEnabled?.call() ?? true;

  void _maybeRequestPreviewSwitch() {
    if (_disposed || _recovering || current == null) return;
    if (!current!.isRemote) return;
    if (resolvedQuality.trim().toLowerCase() != 'preview') return;
    if (!_previewAutoSwitchEnabled || sourceSwitchResolver == null) return;
    if (_previewSwitching) {
      _previewSwitchPending = true;
      return;
    }
    unawaited(_runPreviewSwitch());
  }

  Future<void> _runPreviewSwitch() async {
    if (_previewSwitching || _disposed) return;
    _previewSwitching = true;
    final generation = ++_previewSwitchGeneration;
    try {
      await _switchAwayFromPreview(generation);
    } finally {
      _previewSwitching = false;
      if (_previewSwitchPending && !_disposed) {
        _previewSwitchPending = false;
        _maybeRequestPreviewSwitch();
      }
    }
  }

  /// Tries full-version candidates from other providers using the same retry
  /// budget as playback-failure recovery. If none works, restores and keeps
  /// playing the original preview instead of skipping the queue item.
  Future<void> _switchAwayFromPreview(int generation) async {
    if (_disposed || _recovering) return;
    final original = current;
    final originalIndex = index;
    if (original == null || originalIndex < 0 || !original.isRemote) return;
    if (resolvedQuality.trim().toLowerCase() != 'preview') return;
    if (!_previewAutoSwitchEnabled || sourceSwitchResolver == null) return;
    final resumeAt = position > const Duration(seconds: 2) ? position : null;
    final excludedSources = <String>{original.remoteSource};
    var attempts = 0;
    var attemptedPlayback = false;
    bool stillCurrent() =>
        !_disposed &&
        generation == _previewSwitchGeneration &&
        !_recovering &&
        index == originalIndex &&
        current != null &&
        _sameTrack(current!, original);
    while (stillCurrent() && attempts < _maxSourceSwitchAttempts) {
      LocalTrack? replacement;
      try {
        replacement = await sourceSwitchResolver!(
          original,
          excludedSources: Set<String>.unmodifiable(excludedSources),
        );
      } catch (_) {
        replacement = null;
      }
      if (!stillCurrent() || replacement == null) break;
      final replacementSource = replacement.remoteSource.trim();
      if (replacementSource.isNotEmpty) {
        excludedSources.add(replacementSource);
      }
      attempts++;
      attemptedPlayback = true;
      final updated = List<LocalTrack>.from(queue);
      updated[originalIndex] = replacement;
      queue = List.unmodifiable(updated);
      _queueMeta = _queueMeta?.copyWith(
        tracks: queue,
        trackCount: queue.length,
        loaded: true,
      );
      resolvedQuality = '';
      resolvedFormat = '';
      _notify();
      final opened = await _openCurrent(
        autoPlay: true,
        seekTo: resumeAt,
        refreshRemote: true,
        recordPlay: false,
        allowRecovery: false,
        exposeError: false,
        allowPreviewSwitch: false,
      );
      if (opened && resolvedQuality.trim().toLowerCase() != 'preview') {
        await _saveSnapshot();
        return;
      }
      if (_disposed ||
          generation != _previewSwitchGeneration ||
          _recovering ||
          index != originalIndex) {
        return;
      }
      final restored = List<LocalTrack>.from(queue);
      restored[originalIndex] = original;
      queue = List.unmodifiable(restored);
      _queueMeta = _queueMeta?.copyWith(
        tracks: queue,
        trackCount: queue.length,
      );
      resolvedQuality = '';
      resolvedFormat = '';
      _notify();
    }
    if (!attemptedPlayback || !stillCurrent()) return;
    await _openCurrent(
      autoPlay: true,
      seekTo: resumeAt,
      recordPlay: false,
      allowRecovery: true,
      exposeError: false,
      allowPreviewSwitch: false,
    );
    if (!_disposed) await _saveSnapshot();
  }
}
