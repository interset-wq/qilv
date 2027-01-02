import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'android_library_bridge.dart';
import 'models.dart';

typedef LoudnessAnalyzer = Future<Map<String, dynamic>?> Function({
  required String source,
  required Map<String, String> headers,
  required int maxSeconds,
});

/// Measures a track once and returns the output volume needed to keep playback
/// at a similar perceived loudness across formats and providers.
class VolumeNormalizationService {
  VolumeNormalizationService({
    LoudnessAnalyzer? analyzer,
    DateTime Function()? clock,
  }) : _analyzer = analyzer ?? _androidAnalyzer,
       _clock = clock ?? DateTime.now;

  static const cachePreferencesKey = 'app.volumeNormalizationCache.v1';
  static const targetLufs = -16.0;
  static const maxBoostDb = 6.0;
  static const ceilingDbfs = -1.0;
  static const analysisSeconds = 30;
  static const _minGainDb = -24.0;
  static const _failureRetryMs = 60 * 60 * 1000;
  static const _maxCachedEntries = 1500;

  final LoudnessAnalyzer _analyzer;
  final DateTime Function() _clock;
  Future<Map<String, _VolumeCacheEntry>>? _cacheLoad;
  final Map<String, Future<double>> _inflight = {};

  static Future<Map<String, dynamic>?> _androidAnalyzer({
    required String source,
    required Map<String, String> headers,
    required int maxSeconds,
  }) => const AndroidLibraryBridge().analyzeLoudness(
    source: source,
    headers: headers,
    maxSeconds: maxSeconds,
  );

  static String cacheKeyFor(LocalTrack track) {
    if (track.isRemote) {
      return 'r:${track.remoteSource}:${track.remoteId}:'
          '${track.remoteQuality}:${track.format}';
    }
    return 'l:${track.path}';
  }

  /// Converts measured integrated loudness and sample peak into an output
  /// volume percentage for media_kit. The gain is capped by peak headroom so
  /// normalization cannot introduce clipping.
  static double volumePercentFor({
    required double lufs,
    required double peakDbfs,
  }) {
    var gainDb = (targetLufs - lufs).clamp(_minGainDb, maxBoostDb).toDouble();
    final headroom = ceilingDbfs - peakDbfs;
    if (gainDb > headroom) gainDb = headroom;
    final percent = 100 * math.pow(10, gainDb / 20).toDouble();
    return percent.clamp(5.0, 200.0).toDouble();
  }

  Future<double> volumeFor(
    LocalTrack track, {
    required String path,
    required Map<String, String> headers,
  }) {
    final key = cacheKeyFor(track);
    final existing = _inflight[key];
    if (existing != null) return existing;
    late Future<double> wrapped;
    wrapped = _measureVolume(track, key, path: path, headers: headers)
        .whenComplete(() {
          if (identical(_inflight[key], wrapped)) _inflight.remove(key);
        });
    _inflight[key] = wrapped;
    return wrapped;
  }

  Future<double> _measureVolume(
    LocalTrack track,
    String key, {
    required String path,
    required Map<String, String> headers,
  }) async {
    final cache = await _loadCache();
    final now = _clock().millisecondsSinceEpoch;
    final cached = cache[key];
    if (cached != null) {
      final lufs = cached.lufs;
      final peak = cached.peakDbfs;
      if (lufs == null || peak == null) {
        if (now - cached.updatedAtMs < _failureRetryMs) return 100;
      } else {
        return volumePercentFor(lufs: lufs, peakDbfs: peak);
      }
    }
    try {
      final result = await _analyzer(
        source: path,
        headers: headers,
        maxSeconds: analysisSeconds,
      );
      final lufs = (result?['lufs'] as num?)?.toDouble();
      final peak = (result?['peakDbfs'] as num?)?.toDouble();
      if (lufs != null &&
          peak != null &&
          lufs.isFinite &&
          peak.isFinite &&
          lufs > -80 &&
          lufs < 20 &&
          peak > -120 &&
          peak <= 20) {
        cache[key] = _VolumeCacheEntry(
          lufs: lufs,
          peakDbfs: peak,
          updatedAtMs: now,
        );
        await _persist(cache);
        return volumePercentFor(lufs: lufs, peakDbfs: peak);
      }
    } catch (_) {
      // Unsupported streams and analysis failures should never block playback.
    }
    cache[key] = _VolumeCacheEntry(updatedAtMs: now);
    await _persist(cache);
    return 100;
  }

  Future<Map<String, _VolumeCacheEntry>> _loadCache() {
    return _cacheLoad ??= _readCache();
  }

  Future<Map<String, _VolumeCacheEntry>> _readCache() async {
    final entries = <String, _VolumeCacheEntry>{};
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(cachePreferencesKey);
      if (raw == null || raw.isEmpty) return entries;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return entries;
      for (final item in decoded.entries) {
        final value = item.value;
        if (value is! List || value.length < 3) continue;
        final lufs = (value[0] as num?)?.toDouble();
        final peak = (value[1] as num?)?.toDouble();
        final at = value[2];
        if (at is! num) continue;
        entries['${item.key}'] = _VolumeCacheEntry(
          lufs: lufs,
          peakDbfs: peak,
          updatedAtMs: at.toInt(),
        );
      }
    } catch (_) {
      // Corrupt caching data is discarded instead of affecting playback.
    }
    return entries;
  }

  Future<void> _persist(Map<String, _VolumeCacheEntry> cache) async {
    if (cache.length > _maxCachedEntries) {
      final ordered = cache.entries.toList()
        ..sort((a, b) => b.value.updatedAtMs.compareTo(a.value.updatedAtMs));
      final kept = ordered.take(_maxCachedEntries);
      cache
        ..clear()
        ..addEntries(kept);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        cachePreferencesKey,
        jsonEncode({
          for (final entry in cache.entries)
            entry.key: [
              entry.value.lufs,
              entry.value.peakDbfs,
              entry.value.updatedAtMs,
            ],
        }),
      );
    } catch (_) {
      // Analysis remains useful in memory even if persistence fails.
    }
  }
}

class _VolumeCacheEntry {
  const _VolumeCacheEntry({
    this.lufs,
    this.peakDbfs,
    required this.updatedAtMs,
  });

  final double? lufs;
  final double? peakDbfs;
  final int updatedAtMs;
}
