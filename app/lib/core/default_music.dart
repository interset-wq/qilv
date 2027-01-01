import 'dart:io';

import 'package:flutter/foundation.dart';

/// Resolves the default library directories that exist on desktop platforms.
///
/// The default scan covers the user's Music and Downloads folders (honoring XDG
/// user directories on Linux when configured).
List<String> defaultScanDirectoryPaths({
  Map<String, String>? environment,
  String? home,
}) {
  if (kIsWeb) return const [];
  if (!Platform.isLinux && !Platform.isMacOS && !Platform.isWindows) {
    return const [];
  }
  final env = environment ?? Platform.environment;
  final windows = Platform.isWindows;
  final homeDir =
      (home ?? (windows ? env['USERPROFILE'] : env['HOME']))?.trim() ?? '';
  if (homeDir.isEmpty) return const [];
  final paths = <String>[];
  void addExisting(String? path) {
    if (path == null || path.isEmpty) return;
    if (!Directory(path).existsSync()) return;
    if (!paths.contains(path)) paths.add(path);
  }

  String? xdgDirectory(String key) {
    if (windows) return null;
    final value = env[key]?.trim();
    if (value == null || !value.startsWith('/')) return null;
    return Directory(value).existsSync() ? value : null;
  }

  final music = xdgDirectory('XDG_MUSIC_DIR');
  addExisting(music ?? '$homeDir${Platform.pathSeparator}Music');
  final downloads =
      xdgDirectory('XDG_DOWNLOAD_DIR') ??
      '$homeDir${Platform.pathSeparator}Downloads';
  addExisting(downloads);
  return paths;
}
