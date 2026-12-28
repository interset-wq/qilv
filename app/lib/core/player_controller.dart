import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'android_library_bridge.dart';
import 'audio_handler.dart';
import 'models.dart';

enum PlaybackRepeat { off, all, one }

class PlayerController extends ChangeNotifier {
  PlayerController({this.audioHandler}) : _player = Player() {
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
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final Random _random = Random();
  Timer? _saveTimer;
  List<LocalTrack> queue = const [];
  int index = -1;
  bool playing = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  Object? error;
  bool shuffle = false;
  PlaybackRepeat repeat = PlaybackRepeat.all;
  bool _opening = false;
  bool _hasMedia = false;
  bool _disposed = false;

  LocalTrack? get current =>
      index >= 0 && index < queue.length ? queue[index] : null;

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
      );
    await _restoreSnapshot();
  }

  Future<void> playTrack(LocalTrack track, {List<LocalTrack>? from}) async {
    final tracks = from ?? [track];
    final found = tracks.indexWhere((item) => item.path == track.path);
    queue = List.unmodifiable(tracks);
    index = found < 0 ? 0 : found;
    error = null;
    _notify();
    await _openCurrent();
    await _saveSnapshot();
  }

  Future<void> _openCurrent({bool autoPlay = true, Duration? seekTo}) async {
    final track = current;
    if (track == null) return;
    _opening = true;
    try {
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
      audioHandler?.setTrack(track);
    } catch (exception) {
      error = exception;
      playing = false;
      _hasMedia = false;
    } finally {
      _opening = false;
    }
    _notify();
  }

  Future<void> _handleCompleted() async {
    if (queue.isEmpty) return;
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
      await _openCurrent();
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
        }),
      );
    } catch (_) {
      // Persistence is best-effort; playback must keep working if storage fails.
    }
  }

  Future<void> _restoreSnapshot() async {
    try {
      final prefs = await SharedPreferences.getInstance();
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
      index = ((data['index'] as num?)?.toInt() ?? 0).clamp(
        0,
        queue.length - 1,
      );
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
    _saveTimer?.cancel();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    audioHandler?.detach();
    _player.dispose();
    super.dispose();
  }
}
