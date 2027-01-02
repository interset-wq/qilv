import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

const settingsThemeModeKey = 'app.themeMode.v1';
const settingsRestoreQueueKey = 'app.restorePlaybackQueue.v1';
const settingsCrossfadeKey = 'app.crossfade.v1';
const settingsVolumeNormalizationKey = 'app.volumeNormalization.v1';
const settingsShowToolboxKey = 'app.showToolbox.v1';
const settingsShowAssistantKey = 'app.showAssistant.v1';
const settingsScanAllLibraryRootsKey = 'app.scanAllLibraryRoots.v1';
const settingsAutoRefreshLibraryKey = 'app.autoRefreshLibrary.v1';
const settingsAutoSwitchPreviewSourceKey = 'app.autoSwitchPreviewSource.v1';

/// Persists app-level preferences such as appearance and playback behavior.
class SettingsController extends ChangeNotifier {
  ThemeMode themeMode = ThemeMode.system;
  bool restorePlaybackQueue = true;
  bool crossfadeEnabled = false;
  bool volumeNormalization = true;
  bool showToolbox = true;
  bool showAssistant = false;
  bool scanAllLibraryRoots = false;
  bool autoRefreshLibrary = true;
  bool autoSwitchPreviewSource = true;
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
      crossfadeEnabled = prefs.getBool(settingsCrossfadeKey) ?? false;
      volumeNormalization =
          prefs.getBool(settingsVolumeNormalizationKey) ?? true;
      showToolbox = prefs.getBool(settingsShowToolboxKey) ?? true;
      showAssistant = prefs.getBool(settingsShowAssistantKey) ?? false;
      scanAllLibraryRoots =
          prefs.getBool(settingsScanAllLibraryRootsKey) ?? false;
      autoRefreshLibrary = prefs.getBool(settingsAutoRefreshLibraryKey) ?? true;
      autoSwitchPreviewSource =
          prefs.getBool(settingsAutoSwitchPreviewSourceKey) ?? true;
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

  Future<void> setCrossfadeEnabled(bool value) async {
    if (crossfadeEnabled == value) return;
    crossfadeEnabled = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(settingsCrossfadeKey, value);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }

  Future<void> setVolumeNormalization(bool value) async {
    if (volumeNormalization == value) return;
    volumeNormalization = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(settingsVolumeNormalizationKey, value);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }

  Future<void> setShowToolbox(bool value) async {
    if (showToolbox == value) return;
    showToolbox = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(settingsShowToolboxKey, value);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }

  Future<void> setShowAssistant(bool value) async {
    if (showAssistant == value) return;
    showAssistant = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(settingsShowAssistantKey, value);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }

  Future<void> setAutoSwitchPreviewSource(bool value) async {
    if (autoSwitchPreviewSource == value) return;
    autoSwitchPreviewSource = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(settingsAutoSwitchPreviewSourceKey, value);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }

  Future<void> setScanAllLibraryRoots(bool value) async {
    if (scanAllLibraryRoots == value) return;
    scanAllLibraryRoots = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(settingsScanAllLibraryRootsKey, value);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }

  Future<void> setAutoRefreshLibrary(bool value) async {
    if (autoRefreshLibrary == value) return;
    autoRefreshLibrary = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(settingsAutoRefreshLibraryKey, value);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }
}
