import 'package:shared_preferences/shared_preferences.dart';

/// Preset playback speeds offered in the player speed sheet.
const playbackRatePresets = <double>[
  0.5,
  0.75,
  1.0,
  1.25,
  1.5,
  1.75,
  2.0,
  2.5,
  3.0,
];

const _playbackRateKey = 'player.playbackRate.v1';
const _minPlaybackRate = 0.5;
const _maxPlaybackRate = 3.0;

/// Clamps and rounds a playback rate to a two-decimal value.
double normalizePlaybackRate(double rate) {
  if (!rate.isFinite) return 1.0;
  final clamped = rate.clamp(_minPlaybackRate, _maxPlaybackRate).toDouble();
  return (clamped * 100).roundToDouble() / 100;
}

/// Formats a playback rate for UI labels such as `1.0x`, `1.25x`, or `0.75x`.
String formatPlaybackRate(double rate) {
  final normalized = normalizePlaybackRate(rate);
  final tenth = (normalized * 10 - (normalized * 10).round()).abs() < 0.0001;
  if (tenth) return '${normalized.toStringAsFixed(1)}x';
  final two = normalized.toStringAsFixed(2);
  return '${two.endsWith('0') ? two.substring(0, two.length - 1) : two}x';
}

Future<double> loadPlaybackRate() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getDouble(_playbackRateKey);
    if (saved != null) return normalizePlaybackRate(saved);
  } catch (_) {
    // Persistence is best-effort; fall back to normal speed.
  }
  return 1.0;
}

Future<void> savePlaybackRate(double rate) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_playbackRateKey, normalizePlaybackRate(rate));
  } catch (_) {
    // Ignore persistence failures; playback speed still applies live.
  }
}
