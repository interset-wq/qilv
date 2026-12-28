import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// iOS bridge for the embedded Go core and app-managed local audio imports.
///
/// iOS has no Storage Access Framework equivalent, so picked audio files are
/// copied into the app's Documents directory and indexed by the shared Go
/// scanner. Originals are never modified.
class AppleLibraryBridge {
  const AppleLibraryBridge();

  static const _channel = MethodChannel('qilv/ios');

  bool get isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<int> startCore(String token) async {
    if (!isIOS) {
      throw UnsupportedError('AppleLibraryBridge is only available on iOS');
    }
    final support = await getApplicationSupportDirectory();
    final dataDir = Directory(
      '${support.path}${Platform.pathSeparator}qilv-core',
    );
    await dataDir.create(recursive: true);
    final port = await _channel.invokeMethod<int>('startCore', {
      'dataDir': dataDir.path,
      'token': token,
    });
    if (port == null || port <= 0) {
      throw StateError('iOS did not return a local core port');
    }
    return port;
  }

  Future<void> stopCore() async {
    if (!isIOS) return;
    try {
      await _channel.invokeMethod<bool>('stopCore');
    } catch (_) {
      // Shutdown is best-effort when the engine is already detaching.
    }
  }

  /// Opens the system document picker for audio files, copies selected files
  /// into the app-managed import folder, and returns that folder path.
  Future<String?> importAudioFiles() async {
    final picked = await FilePicker.pickFiles(type: FileType.audio);
    if (picked.isEmpty) return null;
    final documents = await getApplicationDocumentsDirectory();
    final importDir = Directory(
      '${documents.path}${Platform.pathSeparator}qilv-import',
    );
    await importDir.create(recursive: true);
    var copied = 0;
    for (final file in picked) {
      final sourcePath = file.path;
      if (sourcePath == null || sourcePath.isEmpty) continue;
      final source = File(sourcePath);
      if (!await source.exists()) continue;
      final target = await _uniqueTarget(importDir, file.name);
      await source.copy(target.path);
      copied++;
    }
    if (copied == 0) return null;
    return importDir.path;
  }

  Future<File> _uniqueTarget(Directory directory, String name) async {
    final sanitized = name
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'^\.+'), '');
    final safeName = sanitized.isEmpty ? 'audio' : sanitized;
    final dot = safeName.lastIndexOf('.');
    final stem = dot > 0 ? safeName.substring(0, dot) : safeName;
    final extension = dot > 0 ? safeName.substring(dot) : '';
    var candidate = File('${directory.path}${Platform.pathSeparator}$safeName');
    var suffix = 1;
    while (await candidate.exists()) {
      candidate = File(
        '${directory.path}${Platform.pathSeparator}$stem-$suffix$extension',
      );
      suffix++;
    }
    return candidate;
  }
}
