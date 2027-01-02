import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const downloadQualityKey = 'download.quality.v1';
const downloadFilenameTemplateKey = 'download.filenameTemplate.v1';
const downloadConvertFormatKey = 'download.convertFormat.v1';
const downloadEmbedCoverKey = 'download.embedCover.v1';
const defaultDownloadFilenameTemplate = '{artist} - {title}';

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

const downloadFilenamePresets = <String>[
  '{artist} - {title}',
  '{title} - {artist}',
  '{title}',
  '{artist} - {album} - {title}',
];

const downloadConvertFormatOptions = <({String value, String label})>[
  (value: '', label: '保留原格式'),
  (value: 'm4a', label: 'M4A (AAC)'),
  (value: 'mp3', label: 'MP3'),
  (value: 'flac', label: 'FLAC'),
];

String downloadQualityLabel(String value) {
  final normalized = value.trim().toLowerCase();
  for (final option in downloadQualityOptions) {
    if (option.value == normalized) return option.label;
  }
  return normalized.isEmpty ? '每次询问' : normalized;
}

String downloadConvertFormatLabel(String value) {
  final normalized = value.trim().toLowerCase();
  for (final option in downloadConvertFormatOptions) {
    if (option.value == normalized) return option.label;
  }
  return '保留原格式';
}

bool downloadFormatSupportsTags(String format) {
  final ext = format.trim().toLowerCase().replaceFirst('.', '');
  return ext == 'mp3' ||
      ext == 'flac' ||
      ext == 'm4a' ||
      ext == 'mp4' ||
      ext == 'm4b';
}

/// Renders a download filename template for previews and export dialogs.
String renderDownloadFilenameTemplate(
  String template, {
  required String title,
  String artist = '',
  String album = '',
  String id = '',
}) {
  var result = template.trim().isEmpty
      ? defaultDownloadFilenameTemplate
      : template.trim();
  for (final entry in {
    '{title}': title,
    '{artist}': artist,
    '{album}': album,
    '{id}': id,
  }.entries) {
    result = result.replaceAll(entry.key, entry.value);
  }
  result = result.replaceAll(RegExp(r'\s+'), ' ').trim();
  result = result.replaceAll(RegExp(r'^[\s\-_.]+|[\s\-_.]+$'), '');
  result = result.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_');
  return result;
}

/// Persisted global download preferences.
class DownloadPreferences extends ChangeNotifier {
  DownloadPreferences._() {
    unawaited(load());
  }

  static final DownloadPreferences instance = DownloadPreferences._();

  /// Canonical provider quality value; empty means ask before every download.
  String quality = '';
  String filenameTemplate = defaultDownloadFilenameTemplate;
  String convertFormat = '';
  bool embedCoverInMetadata = true;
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
      final template = prefs.getString(downloadFilenameTemplateKey);
      if (template != null && template.trim().isNotEmpty) {
        filenameTemplate = template.trim();
      }
      final convert = prefs.getString(downloadConvertFormatKey);
      if (convert != null) {
        final next = convert.trim().toLowerCase();
        if (next == 'm4a' || next == 'mp3' || next == 'flac') {
          convertFormat = next;
        }
      }
      final embedCover = prefs.getBool(downloadEmbedCoverKey);
      if (embedCover != null) embedCoverInMetadata = embedCover;
    } catch (_) {
      // Preferences are best-effort; defaults remain usable.
    } finally {
      loaded = true;
      _loading = false;
      notifyListeners();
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

  Future<void> setFilenameTemplate(String value) async {
    final next = value.trim().isEmpty
        ? defaultDownloadFilenameTemplate
        : value.trim();
    if (filenameTemplate == next) return;
    filenameTemplate = next;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(downloadFilenameTemplateKey, next);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }

  Future<void> setConvertFormat(String value) async {
    final raw = value.trim().toLowerCase();
    final next = raw == 'm4a' || raw == 'mp3' || raw == 'flac' ? raw : '';
    if (convertFormat == next) return;
    convertFormat = next;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(downloadConvertFormatKey, next);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }

  Future<void> setEmbedCoverInMetadata(bool value) async {
    if (embedCoverInMetadata == value) return;
    embedCoverInMetadata = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(downloadEmbedCoverKey, value);
    } catch (_) {
      // Keep the in-memory preference for this session.
    }
  }

  @visibleForTesting
  void resetForTest() {
    quality = '';
    filenameTemplate = defaultDownloadFilenameTemplate;
    convertFormat = '';
    embedCoverInMetadata = true;
    loaded = false;
    _loading = false;
  }
}
