import 'dart:async';
import 'dart:math';

import 'api_client.dart';
import 'models.dart';
import 'player_controller.dart';

/// Observes playback and reports accumulated listening sessions to the local
/// core. Sessions are flushed periodically with a stable id so partial updates
/// never inflate play counts.
class ListeningRecorder {
  ListeningRecorder(this._api, this._player) {
    _player.addListener(_handlePlayerChange);
  }

  static const _flushInterval = Duration(seconds: 15);
  static const _maxPositionDelta = Duration(seconds: 5);

  final ApiClient _api;
  final PlayerController _player;
  final Random _random = Random();

  String? _sessionId;
  String? _trackKey;
  LocalTrack? _track;
  DateTime? _startedAt;
  int _listenedMs = 0;
  Duration _lastPosition = Duration.zero;
  DateTime? _lastFlushAt;
  bool _wasPlaying = false;
  bool _disposed = false;

  void _handlePlayerChange() {
    if (_disposed) return;
    final track = _player.current;
    final playing = _player.playing;
    if (track == null) {
      _finishSession();
      _wasPlaying = false;
      return;
    }
    final key = _trackKeyOf(track);
    if (key != _trackKey) {
      _finishSession();
      if (playing) _startSession(track, key);
    } else if (_sessionId == null && playing) {
      _startSession(track, key);
    }
    if (_sessionId != null) {
      if (playing) {
        final position = _player.position;
        final delta = position - _lastPosition;
        if (delta > Duration.zero && delta <= _maxPositionDelta) {
          _listenedMs += delta.inMilliseconds;
        }
        _lastPosition = position;
        _flushIfDue();
      } else {
        _lastPosition = _player.position;
        if (_wasPlaying) _flush();
      }
    }
    _wasPlaying = playing;
  }

  void _startSession(LocalTrack track, String key) {
    _track = track;
    _trackKey = key;
    _startedAt = DateTime.now();
    _lastFlushAt = DateTime.now();
    _listenedMs = 0;
    _lastPosition = _player.position;
    _sessionId =
        '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';
  }

  void _flushIfDue() {
    if (_sessionId == null || _listenedMs <= 0) return;
    final now = DateTime.now();
    if (_lastFlushAt != null &&
        now.difference(_lastFlushAt!) < _flushInterval) {
      return;
    }
    _flush();
  }

  void _flush() {
    final sessionId = _sessionId;
    final track = _track;
    final startedAt = _startedAt;
    if (sessionId == null ||
        track == null ||
        startedAt == null ||
        _listenedMs <= 0) {
      return;
    }
    _lastFlushAt = DateTime.now();
    unawaited(
      _api
          .recordListeningSession(
            sessionId: sessionId,
            track: track,
            playedAt: startedAt,
            listenedMs: _listenedMs,
          )
          .catchError((_) {}),
    );
  }

  void _finishSession() {
    _flush();
    _sessionId = null;
    _trackKey = null;
    _track = null;
    _startedAt = null;
    _listenedMs = 0;
    _lastFlushAt = null;
    _lastPosition = Duration.zero;
  }

  String _trackKeyOf(LocalTrack track) {
    final source = track.remoteSource.trim();
    final id = track.remoteId.trim();
    if (source.isNotEmpty && id.isNotEmpty) return 'remote:$source:$id';
    return 'local:${track.path}';
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _player.removeListener(_handlePlayerChange);
    _finishSession();
  }
}
