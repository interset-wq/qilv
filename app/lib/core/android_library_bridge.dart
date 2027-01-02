import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'models.dart';

class AndroidLibraryBridge {
  const AndroidLibraryBridge();

  static const _channel = MethodChannel('qilv/android');

  /// Latest number of audio files discovered by a running SAF scan.
  static final ValueNotifier<int> scanProgress = ValueNotifier<int>(0);
  static bool _handlerInstalled = false;

  static void _installHandler() {
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'scanProgress') {
        final arguments = call.arguments;
        if (arguments is Map) {
          scanProgress.value =
              (arguments['count'] as num?)?.toInt() ?? scanProgress.value;
        }
      }
      return null;
    });
  }

  bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<int?> pickAndScanMusicDirectory() {
    _installHandler();
    scanProgress.value = 0;
    return _channel.invokeMethod<int>('pickAndScanMusicDirectory');
  }

  Future<int> scanMusicRoots() async {
    _installHandler();
    scanProgress.value = 0;
    return await _channel.invokeMethod<int>('scanMusicRoots') ?? 0;
  }

  /// Requests audio permission when needed and indexes the device Music and
  /// Downloads folders through MediaStore. Returns the number of indexed tracks.
  Future<int> autoScanDefaultDirectories() async {
    _installHandler();
    scanProgress.value = 0;
    return await _channel.invokeMethod<int>('autoScanDefaultDirectories') ?? 0;
  }

  Future<void> cancelScan() async {
    if (!isAndroid) return;
    await _channel.invokeMethod<bool>('cancelScan');
  }

  Future<String> materializeTrack(
    String uri, {
    bool forceRefresh = false,
    String format = '',
  }) async {
    if (!isAndroid || !uri.startsWith('content://')) {
      throw UnsupportedError('This track URI can only be opened on Android');
    }
    final path = await _channel.invokeMethod<String>('materializeTrack', {
      'uri': uri,
      if (forceRefresh) 'forceRefresh': true,
      if (format.trim().isNotEmpty) 'extension': format.trim(),
    });
    if (path == null || path.isEmpty) {
      throw StateError('Android did not provide a playable file path');
    }
    return path;
  }

  /// Replaces the bytes of an Android `content://` audio document with the
  /// contents of [inputPath] through the system ContentResolver. Throws a
  /// [PlatformException] with code `permission_denied` when the app does not
  /// have write access to the document.
  Future<void> writeTrackContent({
    required String uri,
    required String inputPath,
  }) async {
    if (!isAndroid || !uri.startsWith('content://')) {
      throw UnsupportedError('Only Android content URIs can be written here');
    }
    final written = await _channel.invokeMethod<bool>('writeTrackContent', {
      'uri': uri,
      'inputPath': inputPath,
    });
    if (written != true) {
      throw StateError('Android did not confirm the track was written');
    }
  }

  Future<PlaybackCacheInfo> cacheInfo() async {
    if (!isAndroid) return const PlaybackCacheInfo.empty();
    final data = await _channel.invokeMapMethod<String, dynamic>('cacheInfo');
    return PlaybackCacheInfo.fromJson(data ?? const {});
  }

  Future<PlaybackCacheInfo> clearCache() async {
    if (!isAndroid) return const PlaybackCacheInfo.empty();
    final data = await _channel.invokeMapMethod<String, dynamic>('clearCache');
    return PlaybackCacheInfo.fromJson(data ?? const {});
  }

  /// Copies a finished download into the public Music/qilv library through
  /// MediaStore. Returns the content URI and public display path.
  Future<Map<String, String>?> publishAudioToMusic({
    required String inputPath,
    required String fileName,
    required String title,
    required String artist,
    required String album,
  }) async {
    if (!isAndroid) return null;
    final data = await _channel.invokeMapMethod<String, dynamic>(
      'publishAudioToMusic',
      {
        'inputPath': inputPath,
        'fileName': fileName,
        'title': title,
        'artist': artist,
        'album': album,
      },
    );
    if (data == null) return null;
    return {'uri': '${data['uri'] ?? ''}', 'path': '${data['path'] ?? ''}'};
  }

  Future<void> deleteMusicUri(String uri) async {
    if (!isAndroid || uri.trim().isEmpty) return;
    await _channel.invokeMethod<bool>('deleteMusicUri', {'uri': uri});
  }

  /// Reads a same-name `.lrc` sidecar next to an Android SAF document URI.
  /// Returns an empty string when the URI is not a SAF document or has no
  /// reachable sidecar.
  Future<String> readTrackLyrics(String uri) async {
    if (!isAndroid || !uri.startsWith('content://')) return '';
    final lyrics = await _channel.invokeMethod<String>('readTrackLyrics', {
      'uri': uri,
    });
    return lyrics ?? '';
  }

  /// Creates a same-name `.lrc` sidecar next to an Android SAF document URI.
  /// Throws a [PlatformException] with `already_exists`, `permission_denied`,
  /// or `unsupported_operation` when the sidecar cannot be created.
  Future<void> writeTrackLyrics({
    required String uri,
    required String lyrics,
  }) async {
    if (!isAndroid || !uri.startsWith('content://')) {
      throw UnsupportedError('Only Android SAF content URIs support lyrics');
    }
    await _channel.invokeMethod<Map<dynamic, dynamic>>('writeTrackLyrics', {
      'uri': uri,
      'lyrics': lyrics,
    });
  }

  /// Decodes a bounded section of a local file or remote stream with Android
  /// MediaCodec and returns its integrated loudness and peak level.
  Future<Map<String, dynamic>?> analyzeLoudness({
    required String source,
    Map<String, String> headers = const {},
    int maxSeconds = 30,
  }) async {
    if (!isAndroid) return null;
    return _channel.invokeMapMethod<String, dynamic>('analyzeLoudness', {
      'source': source,
      'headers': headers,
      'maxSeconds': maxSeconds,
    });
  }
}
