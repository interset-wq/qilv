import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'android_library_bridge.dart';
import 'api_client.dart';
import 'audio_handler.dart';
import 'models.dart';
import 'music_playlist.dart';
import 'settings_controller.dart';

part 'player_controller_snapshot.dart';
part 'player_controller_crossfade.dart';

enum PlaybackRepeat { off, all, one }

/// Resolved remote audio stream and the provider quality that produced it.
class RemoteStream {
  const RemoteStream({required this.url, this.quality = '', this.format = ''});

  final String url;
  final String quality;
  final String format;
}

class PlayerController extends ChangeNotifier {
  PlayerController({
    this.audioHandler,
    this.remoteResolver,
    this.sourceSwitchResolver,
    this.onPlayed,
    this.crossfadeEnabled,
    this.crossfadeDuration = const Duration(seconds: 4),
  }) : _player = Player() {
    audioHandler?.attach(
      _player,
      onPlay: resume,
      onPause: pause,
      onNext: next,
      onPrevious: previous,
      onStop: stopPlayback,
    );
  }

  static const _snapshotKey = 'player.session.v1';

  Player _player;
  final QilvAudioHandler? audioHandler;

  /// Optional switch/provider for the crossfade setting, plus the fade length.
  final bool Function()? crossfadeEnabled;
  final Duration crossfadeDuration;
  Player? _standbyPlayer;
  Timer? _crossfadeTimer;
  bool _preparingCrossfade = false;
  bool _crossfadeActive = false;
  int? _crossfadeTargetIndex;
  int _crossfadeGeneration = 0;
  int _crossfadeElapsedMs = 0;
  LocalTrack? _crossfadeResolvedTrack;
  String _crossfadeQuality = '';
  String _crossfadeFormat = '';

  /// Resolves a fresh stream URL for a remote queue item. Used on first open
  /// and whenever a provider stream URL expires or playback reports an error.
  final Future<RemoteStream> Function(LocalTrack track)? remoteResolver;

  /// Resolves a replacement from another provider when the current remote
  /// track cannot be played. The player retries with failed providers excluded
  /// before finally skipping to the next queue item.
  final Future<LocalTrack?> Function(
    LocalTrack track, {
    required Set<String> excludedSources,
  })?
  sourceSwitchResolver;

  /// Called after a track starts playing so the app can persist play history.
  final void Function(LocalTrack track)? onPlayed;
  bool _recovering = false;
  bool _recoveryPending = false;
  String? _pendingStreamError;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final Random _random = Random();
  Timer? _saveTimer;
  List<LocalTrack> queue = const [];
  MusicPlaylist? _queueMeta;
  int index = -1;
  bool playing = false;
  String resolvedQuality = '';
  String resolvedFormat = '';
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  Object? error;
  bool shuffle = false;
  PlaybackRepeat repeat = PlaybackRepeat.all;
  Timer? _sleepTimer;
  DateTime? sleepAt;
  Duration? sleepDuration;
  bool sleepFinishCurrent = false;
  int sleepTracksRemaining = 0;
  bool _sleepTimerExpired = false;
  bool _opening = false;
  bool _hasMedia = false;
  bool _disposed = false;

  LocalTrack? get current =>
      index >= 0 && index < queue.length ? queue[index] : null;

  /// The current playback queue exposed as a playlist aggregate.
  MusicPlaylist get queuePlaylist {
    final meta = _queueMeta ?? MusicPlaylist.queue(queue);
    return meta.copyWith(tracks: queue, trackCount: queue.length, loaded: true);
  }

  bool get sleepActive =>
      sleepAt != null || _sleepTimerExpired || sleepTracksRemaining > 0;

  bool get sleepAfterCurrent => sleepTracksRemaining == 1;

  /// True after a countdown expired with "finish current track" enabled.
  bool get sleepWaitingForTrack => _sleepTimerExpired;

  Duration? get sleepRemaining {
    final at = sleepAt;
    if (at == null) return null;
    final remaining = at.difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  Future<void> initialize() async {
    _listenToActivePlayer();
    await _restoreSnapshot();
  }

  void _listenToActivePlayer() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
    _subscriptions.addAll([
      _player.stream.playing.listen((value) {
        if (_crossfadeActive && !value) return;
        playing = value;
        _notify();
        if (!value) _scheduleSave();
      }),
      _player.stream.position.listen((value) {
        position = value;
        _maybeStartCrossfade();
        _notify();
        _scheduleSave();
      }),
      _player.stream.duration.listen((value) {
        duration = value;
        _notify();
      }),
      _player.stream.completed.listen((completed) {
        if (completed && !_opening && !_recovering) {
          unawaited(_handleCompleted());
        }
      }),
      _player.stream.error.listen((message) {
        final trimmed = message.trim();
        if (trimmed.isEmpty) return;
        if (_opening) {
          _pendingStreamError = trimmed;
          return;
        }
        _requestRecovery();
      }),
    ]);
  }

  Future<void> playTrack(LocalTrack track, {List<LocalTrack>? from}) async {
    final tracks = from ?? [track];
    final found = tracks.indexWhere(
      (item) => _sameTrack(item, track) || item.path == track.path,
    );
    await _startQueue(
      tracks,
      startIndex: found < 0 ? 0 : found,
      meta: MusicPlaylist.queue(tracks),
    );
  }

  /// Starts playback from any playlist-like collection and keeps its metadata
  /// as the active queue source.
  Future<void> playPlaylist(
    MusicPlaylist playlist, {
    int startIndex = 0,
    bool? shuffle,
  }) async {
    if (playlist.tracks.isEmpty) return;
    if (shuffle != null && this.shuffle != shuffle) {
      this.shuffle = shuffle;
      _notify();
    }
    final clamped = startIndex.clamp(0, playlist.tracks.length - 1);
    await _startQueue(playlist.tracks, startIndex: clamped, meta: playlist);
  }

  Future<void> _startQueue(
    List<LocalTrack> tracks, {
    required int startIndex,
    required MusicPlaylist meta,
  }) async {
    _cancelCrossfade();
    queue = List.unmodifiable(tracks);
    index = startIndex;
    _queueMeta = meta.copyWith(
      tracks: queue,
      trackCount: queue.length,
      loaded: true,
    );
    position = Duration.zero;
    error = null;
    _notify();
    await _openCurrent();
    await _saveSnapshot();
  }

  /// Appends a playlist's tracks to the current playback queue.
  Future<void> enqueuePlaylist(MusicPlaylist playlist) async {
    await addToQueue(playlist.tracks);
  }

  /// Appends remote or local tracks to the current playback queue. When the
  /// queue is empty the first appended track starts playing.
  Future<void> addToQueue(List<LocalTrack> tracks) async {
    if (tracks.isEmpty) return;
    if (queue.isEmpty || current == null) {
      await playPlaylist(MusicPlaylist.queue(tracks));
      return;
    }
    queue = List.unmodifiable([...queue, ...tracks]);
    _queueMeta = _queueMeta?.copyWith(tracks: queue, trackCount: queue.length);
    _notify();
    await _saveSnapshot();
  }

  /// Moves or inserts [track] directly after the current track.
  Future<void> playNext(LocalTrack track) async {
    _cancelCrossfade();
    if (queue.isEmpty || current == null) {
      await playTrack(track);
      return;
    }
    if (_sameTrack(track, current!)) return;
    final list = List<LocalTrack>.from(queue);
    final existing = list.indexWhere((item) => _sameTrack(item, track));
    if (existing >= 0) {
      list.removeAt(existing);
      if (existing <= index) index--;
    }
    final insertAt = (index + 1).clamp(0, list.length);
    list.insert(insertAt, track);
    queue = List.unmodifiable(list);
    _notify();
    await _saveSnapshot();
  }

  /// Replaces the current queue entry while preserving the playback position
  /// and paused/playing state. Returns an error message and restores the
  /// previous track when the replacement cannot be opened.
  Future<String?> replaceCurrent(LocalTrack replacement) async {
    _cancelCrossfade();
    final previous = current;
    if (previous == null || index < 0 || index >= queue.length) {
      await playTrack(replacement);
      return null;
    }
    final previousQueue = queue;
    final previousIndex = index;
    final previousResolvedFormat = resolvedFormat;
    final previousResolvedQuality = resolvedQuality;
    final shouldPlay = playing || error != null;
    final resumeAt = position;
    final updated = List<LocalTrack>.from(queue);
    updated[index] = replacement;
    queue = List.unmodifiable(updated);
    error = null;
    _notify();
    await _openCurrent(
      autoPlay: shouldPlay,
      seekTo: resumeAt > const Duration(milliseconds: 500) ? resumeAt : null,
      refreshRemote: replacement.isRemote,
      allowRecovery: false,
    );
    final failure = error;
    if (failure != null) {
      queue = previousQueue;
      index = previousIndex;
      resolvedFormat = previousResolvedFormat;
      resolvedQuality = previousResolvedQuality;
      error = null;
      _notify();
      await _openCurrent(
        autoPlay: shouldPlay,
        seekTo: resumeAt > const Duration(milliseconds: 500) ? resumeAt : null,
        recordPlay: false,
        allowRecovery: false,
      );
      if (error == null) {
        resolvedFormat = previousResolvedFormat;
        resolvedQuality = previousResolvedQuality;
        _notify();
      }
      return failure is ApiException
          ? failure.friendlyMessage
          : failure.toString();
    }
    await _saveSnapshot();
    return null;
  }

  /// Applies edited local metadata or a newly cached cover to every matching
  /// queue entry without restarting or interrupting playback.
  Future<void> updateTrackMetadata(LocalTrack updated) async {
    if (updated.isRemote || updated.path.isEmpty) return;
    var changed = false;
    final list = List<LocalTrack>.from(queue);
    for (var i = 0; i < list.length; i++) {
      final item = list[i];
      if (!item.isRemote && item.path == updated.path) {
        list[i] = updated;
        changed = true;
      }
    }
    if (!changed) return;
    queue = List.unmodifiable(list);
    _queueMeta = _queueMeta?.copyWith(tracks: queue, trackCount: queue.length);
    final currentTrack = current;
    if (currentTrack != null &&
        !currentTrack.isRemote &&
        currentTrack.path == updated.path) {
      audioHandler?.refreshTrack(updated);
    }
    _notify();
    await _saveSnapshot();
  }

  /// Re-resolves the current remote track at [quality] from the current
  /// position, restoring the previous quality if the provider rejects it.
  Future<String?> changeRemoteQuality(String quality) async {
    final track = current;
    if (track == null || !track.isRemote) {
      return '当前曲目不是在线曲目，无法切换音质。';
    }
    if (track.remoteQuality == quality) return null;
    return replaceCurrent(track.withRemoteQuality(quality));
  }

  bool _sameTrack(LocalTrack a, LocalTrack b) =>
      a.isRemote == b.isRemote &&
      (a.isRemote
          ? a.remoteSource == b.remoteSource && a.remoteId == b.remoteId
          : a.path == b.path);

  /// Sets a countdown that pauses playback when it reaches zero. Passing null
  /// cancels the countdown. When [finishCurrent] is true, the countdown waits
  /// for the current track to finish before pausing.
  void setSleepTimer(Duration? duration, {bool finishCurrent = false}) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerExpired = false;
    sleepTracksRemaining = 0;
    if (duration == null) {
      sleepAt = null;
      sleepDuration = null;
      sleepFinishCurrent = false;
      _notify();
      return;
    }
    sleepFinishCurrent = finishCurrent;
    sleepDuration = duration;
    sleepAt = DateTime.now().add(duration);
    _sleepTimer = Timer(duration, () async {
      _sleepTimer = null;
      sleepAt = null;
      sleepDuration = null;
      if (sleepFinishCurrent && playing && current != null) {
        _sleepTimerExpired = true;
        _notify();
        return;
      }
      sleepFinishCurrent = false;
      _sleepTimerExpired = false;
      await pause();
      _notify();
    });
    _notify();
  }

  /// Pauses after the current track and [count] total tracks have finished.
  /// Selecting any sleep mode cancels the previously active mode.
  void setSleepAfterTracks(int count) {
    final next = count < 0 ? 0 : count;
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerExpired = false;
    sleepAt = null;
    sleepDuration = null;
    sleepFinishCurrent = false;
    sleepTracksRemaining = next;
    _notify();
  }

  void clearSleepTimer() {
    _resetSleepState();
    _notify();
  }

  void _resetSleepState() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerExpired = false;
    sleepAt = null;
    sleepDuration = null;
    sleepFinishCurrent = false;
    sleepTracksRemaining = 0;
  }

  Future<void> _stopForSleep() async {
    _cancelCrossfade();
    _resetSleepState();
    await _player.pause();
    position = duration;
    playing = false;
    _notify();
    await _saveSnapshot();
  }

  Future<({LocalTrack track, String quality, String format})>
  _resolvePlayableTrack(LocalTrack track, {bool refreshRemote = false}) async {
    var resolved = track;
    var quality = '';
    var format = '';
    if (resolved.isRemote &&
        remoteResolver != null &&
        (refreshRemote || resolved.path.trim().isEmpty)) {
      final stream = await remoteResolver!(resolved);
      final url = stream.url.trim();
      if (url.isEmpty) {
        throw const ApiException('音源未返回可用的播放地址。');
      }
      quality = stream.quality;
      format = stream.format;
      resolved = resolved.withPath(url);
    }
    return (track: resolved, quality: quality, format: format);
  }

  Future<bool> _openCurrent({
    bool autoPlay = true,
    Duration? seekTo,
    bool refreshRemote = false,
    bool recordPlay = true,
    bool allowRecovery = true,
    bool exposeError = true,
  }) async {
    var track = current;
    if (track == null) return false;
    _cancelCrossfade();
    _opening = true;
    _pendingStreamError = null;
    resolvedQuality = '';
    resolvedFormat = '';
    var shouldRecover = false;
    var succeeded = false;
    try {
      final needsResolve =
          track.isRemote &&
          remoteResolver != null &&
          (refreshRemote || track.path.trim().isEmpty);
      final resolved = await _resolvePlayableTrack(
        track,
        refreshRemote: refreshRemote,
      );
      resolvedQuality = resolved.quality;
      resolvedFormat = resolved.format;
      track = resolved.track;
      if (needsResolve) {
        final updated = List<LocalTrack>.from(queue);
        updated[index] = track;
        queue = List.unmodifiable(updated);
      }
      final path = track.path.startsWith('content://')
          ? await const AndroidLibraryBridge().materializeTrack(track.path)
          : track.path;
      if (path.trim().isEmpty) {
        throw const ApiException('曲目没有可用的播放地址。');
      }
      await _player.setVolume(100);
      await _player.open(Media(path), play: false);
      _hasMedia = true;
      _throwPendingStreamError();
      if (seekTo != null && seekTo > Duration.zero) {
        await _player.seek(seekTo);
        position = seekTo;
      } else {
        position = Duration.zero;
      }
      if (autoPlay) {
        await _player.play();
        _throwPendingStreamError();
      }
      error = null;
      audioHandler?.setTrack(track);
      if (autoPlay && !refreshRemote && recordPlay) onPlayed?.call(track);
      succeeded = true;
    } catch (exception) {
      _pendingStreamError = null;
      playing = false;
      _hasMedia = false;
      if (allowRecovery) {
        error = null;
        shouldRecover = true;
      } else {
        error = exposeError ? exception : null;
      }
    } finally {
      _opening = false;
    }
    if (succeeded) {
      final lateError = _pendingStreamError?.trim() ?? '';
      _pendingStreamError = null;
      if (lateError.isNotEmpty) {
        succeeded = false;
        playing = false;
        _hasMedia = false;
        if (allowRecovery) {
          error = null;
          shouldRecover = true;
        } else {
          error = exposeError ? StateError(lateError) : null;
        }
      }
    }
    if (succeeded) {
      _notify();
      return true;
    }
    if (shouldRecover) {
      _requestRecovery();
    } else {
      _notify();
    }
    return false;
  }

  void _throwPendingStreamError() {
    final message = _pendingStreamError?.trim() ?? '';
    _pendingStreamError = null;
    if (message.isNotEmpty) throw StateError(message);
  }

  void _requestRecovery() {
    if (_disposed || current == null) return;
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
      }
    }
  }

  /// Number of alternate provider attempts allowed for one queue item before
  /// it is skipped. Each attempt excludes providers that already failed.
  static const int _maxSourceSwitchAttempts = 4;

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
        sameSourceTried = true;
        resolvedQuality = '';
        resolvedFormat = '';
        final opened = await _openCurrent(
          autoPlay: true,
          seekTo: resumeAt,
          refreshRemote: true,
          recordPlay: false,
          allowRecovery: false,
          exposeError: false,
        );
        if (opened) {
          await _saveSnapshot();
          return;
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

  /// Explicit retry/re-resolution entry point for expired remote URLs.
  Future<void> retry() async {
    if (current == null) return;
    if (_recovering) {
      _recoveryPending = true;
      return;
    }
    error = null;
    _notify();
    await _runRecovery();
  }

  Future<void> _handleCompleted() async {
    if (_crossfadeActive) return;
    _cancelCrossfade();
    if (queue.isEmpty) return;
    if (_sleepTimerExpired) {
      await _stopForSleep();
      return;
    }
    if (sleepTracksRemaining > 0) {
      sleepTracksRemaining -= 1;
      if (sleepTracksRemaining <= 0) {
        await _stopForSleep();
        return;
      }
    }
    if (repeat == PlaybackRepeat.one) {
      await _openCurrent(seekTo: Duration.zero);
      return;
    }
    final nextIndex = _nextIndex(automatic: true);
    if (nextIndex < 0) {
      _resetSleepState();
      await _player.pause();
      position = duration;
      playing = false;
      _notify();
      await _saveSnapshot();
      return;
    }
    index = nextIndex;
    position = Duration.zero;
    error = null;
    _notify();
    await _openCurrent();
    await _saveSnapshot();
  }

  int _nextIndex({required bool automatic}) {
    if (queue.isEmpty) return -1;
    if (queue.length == 1) {
      if (automatic && repeat == PlaybackRepeat.off) return -1;
      return index;
    }
    if (shuffle) {
      int nextIndex;
      do {
        nextIndex = _random.nextInt(queue.length);
      } while (nextIndex == index);
      return nextIndex;
    }
    if (index + 1 < queue.length) return index + 1;
    if (automatic && repeat == PlaybackRepeat.off) return -1;
    return 0;
  }

  Future<void> resume() async {
    if (current == null) return;
    if (!_hasMedia || error != null) {
      if (current!.isRemote && remoteResolver != null) {
        _requestRecovery();
      } else {
        await _openCurrent();
      }
      return;
    }
    try {
      await _player.play();
      error = null;
    } catch (exception) {
      error = exception;
    }
    _notify();
  }

  Future<void> pause() async {
    if (current == null) return;
    _cancelCrossfade();
    await _player.pause();
    await _saveSnapshot();
  }

  Future<void> toggle() async {
    if (current == null) return;
    if (playing) {
      await pause();
    } else {
      await resume();
    }
  }

  Future<void> stopPlayback() async {
    _cancelCrossfade();
    await _player.pause();
    await _player.seek(Duration.zero);
    position = Duration.zero;
    playing = false;
    audioHandler?.setTrack(null);
    _notify();
    await _saveSnapshot();
  }

  Future<void> next() async {
    if (queue.isEmpty) return;
    _cancelCrossfade();
    final nextIndex = _nextIndex(automatic: false);
    if (nextIndex < 0) return;
    index = nextIndex;
    position = Duration.zero;
    error = null;
    _notify();
    await _openCurrent();
    await _saveSnapshot();
  }

  Future<void> previous() async {
    if (queue.isEmpty) return;
    _cancelCrossfade();
    if (position > const Duration(seconds: 3)) {
      await _player.seek(Duration.zero);
      return;
    }
    index = (index - 1 + queue.length) % queue.length;
    position = Duration.zero;
    error = null;
    _notify();
    await _openCurrent();
    await _saveSnapshot();
  }

  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= queue.length) return;
    _cancelCrossfade();
    if (newIndex < 0) return;
    if (newIndex >= queue.length) newIndex = queue.length - 1;
    if (newIndex == oldIndex) return;
    final currentTrack = current;
    final list = List<LocalTrack>.from(queue);
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
    queue = List.unmodifiable(list);
    if (currentTrack != null) {
      final movedIndex = list.indexWhere(
        (track) => identical(track, currentTrack),
      );
      if (movedIndex >= 0) index = movedIndex;
    }
    _notify();
    await _saveSnapshot();
  }

  Future<void> jumpTo(int queueIndex) async {
    if (queueIndex < 0 || queueIndex >= queue.length) return;
    _cancelCrossfade();
    index = queueIndex;
    position = Duration.zero;
    error = null;
    _notify();
    await _openCurrent();
    await _saveSnapshot();
  }

  Future<void> seek(Duration value) async {
    _cancelCrossfade();
    await _player.setVolume(100);
    await _player.seek(value);
  }

  void toggleShuffle() {
    shuffle = !shuffle;
    _notify();
    unawaited(_saveSnapshot());
  }

  void cycleRepeat() {
    repeat = switch (repeat) {
      PlaybackRepeat.all => PlaybackRepeat.one,
      PlaybackRepeat.one => PlaybackRepeat.off,
      PlaybackRepeat.off => PlaybackRepeat.all,
    };
    _notify();
    unawaited(_saveSnapshot());
  }

  void clearError() {
    error = null;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), () {
      unawaited(_saveSnapshot());
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelCrossfade();
    _sleepTimer?.cancel();
    _saveTimer?.cancel();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    audioHandler?.detach();
    _standbyPlayer?.dispose();
    _player.dispose();
    super.dispose();
  }
}
