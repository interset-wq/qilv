import 'dart:io';

import 'package:flutter/foundation.dart';

/// Resolves the user's default Music folder on desktop platforms, if present.
String? defaultMusicDirectoryPath() {
  if (kIsWeb) return null;
  if (!Platform.isLinux && !Platform.isMacOS && !Platform.isWindows) {
    return null;
  }
  if (Platform.isLinux) {
    final xdg = Platform.environment['XDG_MUSIC_DIR']?.trim();
    if (xdg != null && xdg.startsWith('/') && Directory(xdg).existsSync()) {
      return xdg;
    }
  }
  final home = Platform.isWindows
      ? Platform.environment['USERPROFILE']
      : Platform.environment['HOME'];
  if (home == null || home.trim().isEmpty) return null;
  final path = '$home${Platform.pathSeparator}Music';
  return Directory(path).existsSync() ? path : null;
}
