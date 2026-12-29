import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

const settingsThemeModeKey = 'app.themeMode.v1';
const settingsRestoreQueueKey = 'app.restorePlaybackQueue.v1';

/// Persists app-level preferences such as appearance and playback behavior.
class SettingsController extends ChangeNotifier {
  ThemeMode themeMode = ThemeMode.system;
  bool restorePlaybackQueue = true;
  bool loaded = false;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedTheme = prefs.getString(settingsThemeModeKey);
      themeMode = ThemeMode.values.firstWhere(
        (mode) => mode.name == savedTheme,
        orElse: () => ThemeMode.system,
      );
      restorePlaybackQueue = prefs.getBool(settingsRestoreQueueKey) ?? true;
    } catch (_) {
      // Preferences are best-effort; defaults remain usable.
    } finally {
      loaded = true;
      notifyListeners();
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (themeMode == mode) return;
    themeMode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(settingsThemeModeKey, mode.name);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }

  Future<void> setRestorePlaybackQueue(bool value) async {
    if (restorePlaybackQueue == value) return;
    restorePlaybackQueue = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(settingsRestoreQueueKey, value);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }
}
