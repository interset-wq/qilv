import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const lyricsShowTranslationKey = 'lyrics.showTranslation.v1';
const lyricsShowRomanizationKey = 'lyrics.showRomanization.v1';
const lyricsFontScaleKey = 'lyrics.fontScale.v1';
const lyricsOffsetMsKey = 'lyrics.offsetMs.v1';

/// Persisted display preferences shared by every lyrics surface.
class LyricsPreferences extends ChangeNotifier {
  LyricsPreferences._() {
    unawaited(load());
  }

  static final LyricsPreferences instance = LyricsPreferences._();

  static const double minFontScale = 0.8;
  static const double maxFontScale = 1.5;
  static const int minOffsetMs = -10000;
  static const int maxOffsetMs = 10000;

  bool showTranslation = true;
  bool showRomanization = true;
  double fontScale = 1.0;
  int offsetMs = 0;
  bool loaded = false;
  bool _loading = false;

  Future<void> load() async {
    if (loaded || _loading) return;
    _loading = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final translation = prefs.getBool(lyricsShowTranslationKey);
      final romanization = prefs.getBool(lyricsShowRomanizationKey);
      final scale = prefs.getDouble(lyricsFontScaleKey);
      final offset = prefs.getInt(lyricsOffsetMsKey);
      var changed = false;
      if (translation != null && translation != showTranslation) {
        showTranslation = translation;
        changed = true;
      }
      if (romanization != null && romanization != showRomanization) {
        showRomanization = romanization;
        changed = true;
      }
      if (scale != null) {
        final clamped = scale.clamp(minFontScale, maxFontScale).toDouble();
        if (clamped != fontScale) {
          fontScale = clamped;
          changed = true;
        }
      }
      if (offset != null) {
        final clamped = offset.clamp(minOffsetMs, maxOffsetMs);
        if (clamped != offsetMs) {
          offsetMs = clamped;
          changed = true;
        }
      }
      if (changed) notifyListeners();
    } catch (_) {
      // Preferences are best-effort; defaults remain usable.
    } finally {
      loaded = true;
      _loading = false;
    }
  }

  void setShowTranslation(bool value) {
    if (showTranslation == value) return;
    showTranslation = value;
    notifyListeners();
    unawaited(_saveBool(lyricsShowTranslationKey, value));
  }

  void setShowRomanization(bool value) {
    if (showRomanization == value) return;
    showRomanization = value;
    notifyListeners();
    unawaited(_saveBool(lyricsShowRomanizationKey, value));
  }

  void setFontScale(double value) {
    final next = value.clamp(minFontScale, maxFontScale).toDouble();
    if ((fontScale - next).abs() < 0.001) return;
    fontScale = next;
    notifyListeners();
    unawaited(_saveDouble(lyricsFontScaleKey, next));
  }

  void adjustFontScale(double delta) => setFontScale(fontScale + delta);

  void setOffsetMs(int value) {
    final next = value.clamp(minOffsetMs, maxOffsetMs);
    if (offsetMs == next) return;
    offsetMs = next;
    notifyListeners();
    unawaited(_saveInt(lyricsOffsetMsKey, next));
  }

  void adjustOffsetMs(int deltaMs) => setOffsetMs(offsetMs + deltaMs);

  void reset() {
    showTranslation = true;
    showRomanization = true;
    fontScale = 1.0;
    offsetMs = 0;
    notifyListeners();
    unawaited(
      Future(() async {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove(lyricsShowTranslationKey);
          await prefs.remove(lyricsShowRomanizationKey);
          await prefs.remove(lyricsFontScaleKey);
          await prefs.remove(lyricsOffsetMsKey);
        } catch (_) {
          // Keep the in-memory defaults for this session.
        }
      }),
    );
  }

  @visibleForTesting
  void resetForTest() {
    showTranslation = true;
    showRomanization = true;
    fontScale = 1.0;
    offsetMs = 0;
  }

  Future<void> _saveBool(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }

  Future<void> _saveDouble(String key, double value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(key, value);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }

  Future<void> _saveInt(String key, int value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(key, value);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }
}
