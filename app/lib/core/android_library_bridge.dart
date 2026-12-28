import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AndroidLibraryBridge {
  const AndroidLibraryBridge();

  static const _channel = MethodChannel('qilv/android');

  bool get isAndroid => defaultTargetPlatform == TargetPlatform.android;

  Future<int?> pickAndScanMusicDirectory() =>
      _channel.invokeMethod<int>('pickAndScanMusicDirectory');

  Future<int> scanMusicRoots() async =>
      await _channel.invokeMethod<int>('scanMusicRoots') ?? 0;

  Future<String> materializeTrack(String uri) async {
    if (!isAndroid || !uri.startsWith('content://')) {
      throw UnsupportedError('This track URI can only be opened on Android');
    }
    final path = await _channel.invokeMethod<String>('materializeTrack', {
      'uri': uri,
    });
    if (path == null || path.isEmpty) {
      throw StateError('Android did not provide a playable file path');
    }
    return path;
  }
}
