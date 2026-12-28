import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import 'android_library_bridge.dart';
import 'models.dart';

class PlayerController extends ChangeNotifier {
  PlayerController() : _player = Player();

  final Player _player;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  List<LocalTrack> queue = const [];
  int index = -1;
  bool playing = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  Object? error;

  LocalTrack? get current =>
      index >= 0 && index < queue.length ? queue[index] : null;

  void initialize() {
    _subscriptions
      ..add(
        _player.stream.playing.listen((value) {
          playing = value;
          notifyListeners();
        }),
      )
      ..add(
        _player.stream.position.listen((value) {
          position = value;
          notifyListeners();
        }),
      )
      ..add(
        _player.stream.duration.listen((value) {
          duration = value;
          notifyListeners();
        }),
      )
      ..add(
        _player.stream.completed.listen((completed) {
          if (completed) next();
        }),
      );
  }

  Future<void> playTrack(LocalTrack track, {List<LocalTrack>? from}) async {
    final tracks = from ?? [track];
    final found = tracks.indexWhere((item) => item.path == track.path);
    queue = List.unmodifiable(tracks);
    index = found < 0 ? 0 : found;
    error = null;
    notifyListeners();
    await _openCurrent();
  }

  Future<void> _openCurrent() async {
    final track = current;
    if (track == null) return;
    try {
      final path = track.path.startsWith('content://')
          ? await const AndroidLibraryBridge().materializeTrack(track.path)
          : track.path;
      await _player.open(Media(path));
      await _player.play();
      error = null;
    } catch (exception) {
      error = exception;
    }
    notifyListeners();
  }

  Future<void> toggle() async {
    if (current == null) return;
    if (playing) {
      await _player.pause();
    } else {
      await _player.play();
    }
  }

  Future<void> next() async {
    if (queue.isEmpty) return;
    index = (index + 1) % queue.length;
    await _openCurrent();
  }

  Future<void> previous() async {
    if (queue.isEmpty) return;
    if (position > const Duration(seconds: 3)) {
      await _player.seek(Duration.zero);
      return;
    }
    index = (index - 1 + queue.length) % queue.length;
    await _openCurrent();
  }

  Future<void> seek(Duration value) => _player.seek(value);

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _player.dispose();
    super.dispose();
  }
}
