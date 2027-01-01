import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const downloadQualityKey = 'download.quality.v1';

/// Canonical download quality choices shared by providers. The empty value
/// means no global preference, so the quality picker is shown before download.
const downloadQualityOptions = <({String value, String label})>[
  (value: '', label: '每次询问'),
  (value: 'auto', label: '自动（音源默认）'),
  (value: 'standard', label: '标准音质'),
  (value: 'higher', label: '较高音质'),
  (value: 'high', label: '高品质'),
  (value: 'lossless', label: '无损'),
  (value: 'hires', label: 'Hi-Res'),
  (value: 'ultra', label: '超高品质'),
  (value: 'master', label: '臻品母带'),
];

String downloadQualityLabel(String value) {
  final normalized = value.trim().toLowerCase();
  for (final option in downloadQualityOptions) {
    if (option.value == normalized) return option.label;
  }
  return normalized.isEmpty ? '每次询问' : normalized;
}

/// Persisted global download quality preference.
class DownloadPreferences extends ChangeNotifier {
  DownloadPreferences._() {
    unawaited(load());
  }

  static final DownloadPreferences instance = DownloadPreferences._();

  /// Canonical provider quality value; empty means ask before every download.
  String quality = '';
  bool loaded = false;
  bool _loading = false;

  Future<void> load() async {
    if (loaded || _loading) return;
    _loading = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(downloadQualityKey);
      if (saved != null) {
        final next = saved.trim().toLowerCase();
        if (next != quality) {
          quality = next;
          notifyListeners();
        }
      }
    } catch (_) {
      // Preferences are best-effort; ask on download when unavailable.
    } finally {
      loaded = true;
      _loading = false;
    }
  }

  Future<void> setQuality(String value) async {
    final next = value.trim().toLowerCase();
    if (quality == next) return;
    quality = next;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(downloadQualityKey, next);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }

  @visibleForTesting
  void resetForTest() {
    quality = '';
    loaded = false;
    _loading = false;
  }
}
