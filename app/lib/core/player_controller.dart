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

enum PlaybackRepeat { off, all, one }

/// Resolved remote audio stream and the provider quality that produced it.
class RemoteStream {
  const RemoteStream({required this.url, this.quality = '', this.format = ''});

  final String url;
  final String quality;
  final String format;
}

class PlayerController extends ChangeNotifier {
  PlayerController({this.audioHandler, this.remoteResolver, this.onPlayed})
    : _player = Player() {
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

  final Player _player;
  final QilvAudioHandler? audioHandler;

  /// Resolves a fresh stream URL for a remote queue item. Used on first open
  /// and whenever a provider stream URL expires or playback reports an error.
  final Future<RemoteStream> Function(LocalTrack track)? remoteResolver;

  /// Called after a track starts playing so the app can persist play history.
  final void Function(LocalTrack track)? onPlayed;
  int _recoverAttempts = 0;
  bool _recovering = false;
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
  bool sleepAfterCurrent = false;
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

  bool get sleepActive => sleepAt != null || sleepAfterCurrent;

  Duration? get sleepRemaining {
    final at = sleepAt;
    if (at == null) return null;
    final remaining = at.difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  Future<void> initialize() async {
    _subscriptions
      ..add(
        _player.stream.playing.listen((value) {
          playing = value;
          _notify();
          if (!value) _scheduleSave();
        }),
      )
      ..add(
        _player.stream.position.listen((value) {
          position = value;
          _notify();
          _scheduleSave();
        }),
      )
      ..add(
        _player.stream.duration.listen((value) {
          duration = value;
          _notify();
        }),
      )
      ..add(
        _player.stream.completed.listen((completed) {
          if (completed && !_opening) {
            unawaited(_handleCompleted());
          }
        }),
      )
      ..add(
        _player.stream.error.listen((message) {
          if (message.trim().isNotEmpty) {
            unawaited(_recoverRemote(errorMessage: message));
          }
        }),
      );
    await _restoreSnapshot();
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
    queue = List.unmodifiable(tracks);
    index = startIndex;
    _queueMeta = meta.copyWith(
      tracks: queue,
      trackCount: queue.length,
      loaded: true,
    );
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
  /// cancels the countdown.
  void setSleepTimer(Duration? duration) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    if (duration == null) {
      sleepAt = null;
      sleepDuration = null;
      _notify();
      return;
    }
    sleepAfterCurrent = false;
    sleepDuration = duration;
    sleepAt = DateTime.now().add(duration);
    _sleepTimer = Timer(duration, () async {
      _sleepTimer = null;
      sleepAt = null;
      sleepDuration = null;
      sleepAfterCurrent = false;
      await pause();
      _notify();
    });
    _notify();
  }

  /// Pauses after the current track finishes. Enabling this cancels any
  /// countdown timer so only one sleep mode is active at a time.
  void setSleepAfterCurrent(bool enabled) {
    if (enabled) {
      _sleepTimer?.cancel();
      _sleepTimer = null;
      sleepAt = null;
      sleepDuration = null;
    }
    sleepAfterCurrent = enabled;
    _notify();
  }

  void clearSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    sleepAt = null;
    sleepDuration = null;
    sleepAfterCurrent = false;
    _notify();
  }

  Future<void> _openCurrent({
    bool autoPlay = true,
    Duration? seekTo,
    bool refreshRemote = false,
    bool recordPlay = true,
  }) async {
    var track = current;
    if (track == null) return;
    _opening = true;
    resolvedQuality = '';
    resolvedFormat = '';
    var shouldRecover = false;
    try {
      if (track.isRemote &&
          remoteResolver != null &&
          (refreshRemote || track.path.trim().isEmpty)) {
        final stream = await remoteResolver!(track);
        final url = stream.url.trim();
        if (url.isNotEmpty) {
          resolvedQuality = stream.quality;
          resolvedFormat = stream.format;
          track = track.withPath(url);
          final updated = List<LocalTrack>.from(queue);
          updated[index] = track;
          queue = List.unmodifiable(updated);
        }
      }
      final path = track.path.startsWith('content://')
          ? await const AndroidLibraryBridge().materializeTrack(track.path)
          : track.path;
      await _player.open(Media(path), play: false);
      _hasMedia = true;
      if (seekTo != null && seekTo > Duration.zero) {
        await _player.seek(seekTo);
        position = seekTo;
      } else {
        position = Duration.zero;
      }
      if (autoPlay) {
        await _player.play();
      }
      error = null;
      _recoverAttempts = 0;
      audioHandler?.setTrack(track);
      if (autoPlay && !refreshRemote && recordPlay) onPlayed?.call(track);
    } catch (exception) {
      error = exception;
      playing = false;
      _hasMedia = false;
      shouldRecover =
          track?.isRemote == true &&
          remoteResolver != null &&
          !refreshRemote &&
          !_recovering;
    } finally {
      _opening = false;
    }
    if (shouldRecover) {
      unawaited(_recoverRemote());
      return;
    }
    _notify();
  }

  Future<void> _recoverRemote({String? errorMessage}) async {
    final track = current;
    if (_recovering ||
        _opening ||
        remoteResolver == null ||
        track == null ||
        !track.isRemote) {
      return;
    }
    if (_recoverAttempts >= 2) {
      error = errorMessage ?? Error();
      playing = false;
      _notify();
      return;
    }
    _recovering = true;
    _recoverAttempts++;
    final resumeAt = position;
    final shouldPlay = playing || error != null;
    try {
      await _openCurrent(
        autoPlay: shouldPlay,
        seekTo: resumeAt > const Duration(seconds: 2) ? resumeAt : null,
        refreshRemote: true,
      );
    } catch (exception) {
      error = exception;
      playing = false;
    } finally {
      _recovering = false;
      _notify();
    }
  }

  /// Explicit retry/re-resolution entry point for expired remote URLs.
  Future<void> retry() async {
    final track = current;
    if (track == null) return;
    if (!track.isRemote) {
      await _openCurrent(seekTo: position);
      return;
    }
    _recoverAttempts = 0;
    await _recoverRemote();
  }

  Future<void> _handleCompleted() async {
    if (queue.isEmpty) return;
    if (sleepAfterCurrent) {
      sleepAfterCurrent = false;
      _sleepTimer?.cancel();
      _sleepTimer = null;
      sleepAt = null;
      sleepDuration = null;
      await _player.pause();
      position = duration;
      playing = false;
      _notify();
      await _saveSnapshot();
      return;
    }
    if (repeat == PlaybackRepeat.one) {
      await _openCurrent(seekTo: Duration.zero);
      return;
    }
    final nextIndex = _nextIndex(automatic: true);
    if (nextIndex < 0) {
      await _player.pause();
      position = duration;
      playing = false;
      _notify();
      await _saveSnapshot();
      return;
    }
    index = nextIndex;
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
        _recoverAttempts = 0;
        await _recoverRemote();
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
    final nextIndex = _nextIndex(automatic: false);
    if (nextIndex < 0) return;
    index = nextIndex;
    _notify();
    await _openCurrent();
    await _saveSnapshot();
  }

  Future<void> previous() async {
    if (queue.isEmpty) return;
    if (position > const Duration(seconds: 3)) {
      await _player.seek(Duration.zero);
      return;
    }
    index = (index - 1 + queue.length) % queue.length;
    _notify();
    await _openCurrent();
    await _saveSnapshot();
  }

  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= queue.length) return;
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
    index = queueIndex;
    _notify();
    await _openCurrent();
    await _saveSnapshot();
  }

  Future<void> seek(Duration value) => _player.seek(value);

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

  Future<void> _saveSnapshot() async {
    if (_disposed) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (queue.isEmpty) {
        await prefs.remove(_snapshotKey);
        return;
      }
      await prefs.setString(
        _snapshotKey,
        jsonEncode({
          'queue': queue.map((track) => track.toJson()).toList(),
          'index': index,
          'positionMs': position.inMilliseconds,
          'shuffle': shuffle,
          'repeat': repeat.name,
          if (_queueMeta != null)
            'playlist': {
              'id': _queueMeta!.id,
              'title': _queueMeta!.title,
              'kind': _queueMeta!.kind.name,
              'description': _queueMeta!.description,
              'sourceId': _queueMeta!.sourceId,
              'coverUrl': _queueMeta!.coverUrl,
            },
        }),
      );
    } catch (_) {
      // Persistence is best-effort; playback must keep working if storage fails.
    }
  }

  Future<void> _restoreSnapshot() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!(prefs.getBool(settingsRestoreQueueKey) ?? true)) return;
      final raw = prefs.getString(_snapshotKey);
      if (raw == null || raw.isEmpty) return;
      final data = jsonDecode(raw);
      if (data is! Map) return;
      final rawQueue = data['queue'];
      if (rawQueue is! List) return;
      final restored = rawQueue
          .whereType<Map>()
          .map((item) => LocalTrack.fromJson(Map<String, dynamic>.from(item)))
          .where((track) => track.path.isNotEmpty)
          .toList();
      if (restored.isEmpty) return;
      queue = List.unmodifiable(restored);
      final rawPlaylist = data['playlist'];
      if (rawPlaylist is Map) {
        final playlist = Map<String, dynamic>.from(rawPlaylist);
        final kind = PlaylistKind.values
            .where((value) => value.name == playlist['kind'])
            .firstOrNull;
        _queueMeta = MusicPlaylist(
          id: '${playlist['id'] ?? 'queue'}',
          title: '${playlist['title'] ?? '播放队列'}',
          kind: kind ?? PlaylistKind.queue,
          description: '${playlist['description'] ?? ''}',
          sourceId: '${playlist['sourceId'] ?? ''}',
          coverUrl: '${playlist['coverUrl'] ?? ''}',
          tracks: queue,
          trackCount: queue.length,
          loaded: true,
        );
      } else {
        _queueMeta = MusicPlaylist.queue(queue);
      }
      index = ((data['index'] as num?)?.toInt() ?? 0).clamp(
        0,
        queue.length - 1,
      );
      resolvedQuality = '';
      resolvedFormat = '';
      shuffle = data['shuffle'] == true;
      repeat =
          PlaybackRepeat.values
              .where((mode) => mode.name == data['repeat'])
              .firstOrNull ??
          PlaybackRepeat.all;
      final savedPosition = Duration(
        milliseconds: (data['positionMs'] as num?)?.toInt() ?? 0,
      );
      _notify();
      final track = current!;
      final path = track.path.startsWith('content://')
          ? await const AndroidLibraryBridge().materializeTrack(track.path)
          : track.path;
      await _player.open(Media(path), play: false);
      _hasMedia = true;
      position = savedPosition;
      if (savedPosition > Duration.zero) {
        await _player.seek(savedPosition);
      }
      audioHandler?.setTrack(track);
      _notify();
    } catch (_) {
      // A revoked content URI or a corrupt snapshot should not block startup.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _sleepTimer?.cancel();
    _saveTimer?.cancel();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    audioHandler?.detach();
    _player.dispose();
    super.dispose();
  }
}
