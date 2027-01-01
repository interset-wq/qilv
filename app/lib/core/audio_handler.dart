import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'notification_artwork.dart';

/// Bridges the media_kit player to Android/iOS media sessions so playback keeps
/// running in the background with notification and lock-screen controls.
class QilvAudioHandler extends BaseAudioHandler with SeekHandler {
  static const _artworkTimeout = Duration(seconds: 8);
  static const _maxArtworkBytes = 5 * 1024 * 1024;

  Player? _player;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final Map<String, String> _artworkPaths = {};
  String _baseUrl = '';
  String _token = '';
  File? _logoFile;
  String? _currentTrackKey;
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

  /// Configures authenticated artwork fetching and prepares the bundled QILV
  /// logo used as the notification artwork placeholder.
  Future<void> configureArtwork({
    required String baseUrl,
    required String token,
  }) async {
    _baseUrl = baseUrl.trim().replaceAll(RegExp(r'/$'), '');
    _token = token.trim();
    await _ensureLogoFile();
  }

  Future<File?> _ensureLogoFile() async {
    final existing = _logoFile;
    if (existing != null && await existing.exists()) return existing;
    try {
      final directory = await getTemporaryDirectory();
      final file = File('${directory.path}/qilv_notification_logo.png');
      if (!await file.exists()) {
        final data = await rootBundle.load('assets/brand/qilv-icon.png');
        await file.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          flush: true,
        );
      }
      _logoFile = file;
      return file;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadArtwork(LocalTrack track, String key) async {
    String? filePath;
    final cover = notificationCoverUrl(track);
    final request = cover == null
        ? null
        : notificationArtworkRequest(
            cover: cover,
            baseUrl: _baseUrl,
            source: track.remoteSource,
          );
    if (request != null) {
      filePath = await _downloadArtwork(request, key);
    }
    filePath ??= (await _ensureLogoFile())?.path;
    if (filePath == null) return;
    _artworkPaths[key] = filePath;
    final item = mediaItem.value;
    if (_currentTrackKey != key || item == null || item.id != key) return;
    mediaItem.add(item.copyWith(artUri: Uri.file(filePath)));
  }

  Future<String?> _downloadArtwork(Uri request, String key) async {
    try {
      final response = await http
          .get(
            request,
            headers: _token.isEmpty
                ? const <String, String>{}
                : {'X-Qilv-Token': _token},
          )
          .timeout(_artworkTimeout);
      if (response.statusCode != 200) return null;
      final bytes = response.bodyBytes;
      if (bytes.isEmpty || bytes.length > _maxArtworkBytes) return null;
      final contentType = response.headers['content-type']?.toLowerCase() ?? '';
      if (contentType.isNotEmpty && !contentType.startsWith('image/')) {
        return null;
      }
      final directory = await getTemporaryDirectory();
      final extension = contentType.contains('png')
          ? 'png'
          : (contentType.contains('webp') ? 'webp' : 'jpg');
      final file = File(
        '${directory.path}/qilv_notification_art_${key.hashCode.abs()}.$extension',
      );
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  String _trackKey(LocalTrack track) => track.isRemote
      ? 'remote:${track.remoteSource}:${track.remoteId}'
      : 'local:${track.path}';

  MediaItem _mediaItemFor(
    LocalTrack track, {
    required String key,
    Uri? artUri,
  }) {
    final title = track.title.trim().isEmpty ? '未知曲目' : track.title.trim();
    final artist = track.artist.trim();
    final album = track.album.trim();
    final subtitle = [
      if (artist.isNotEmpty) artist,
      if (album.isNotEmpty) album,
    ].join(' · ');
    return MediaItem(
      id: key,
      title: title,
      artist: artist.isEmpty ? null : artist,
      album: album.isEmpty ? null : album,
      duration: track.duration > 0 ? Duration(seconds: track.duration) : null,
      artUri: artUri,
      displayTitle: title,
      displaySubtitle: subtitle.isEmpty ? null : subtitle,
    );
  }

  /// Refreshes a currently displayed local track after its metadata or cover
  /// was changed in the library, invalidating cached notification artwork.
  void refreshTrack(LocalTrack track) {
    if (track.isRemote) {
      setTrack(track);
      return;
    }
    final key = _trackKey(track);
    if (_currentTrackKey != key) return;
    _artworkPaths.remove(key);
    setTrack(track);
  }

  void setTrack(LocalTrack? track) {
    if (track == null) {
      _currentTrackKey = null;
      mediaItem.add(null);
    } else {
      final key = _trackKey(track);
      _currentTrackKey = key;
      final cached = _artworkPaths[key];
      Uri? artUri;
      if (cached != null && File(cached).existsSync()) {
        artUri = Uri.file(cached);
      } else if (_logoFile != null) {
        artUri = _logoFile!.uri;
      }
      mediaItem.add(_mediaItemFor(track, key: key, artUri: artUri));
      if (cached == null) unawaited(_loadArtwork(track, key));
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
