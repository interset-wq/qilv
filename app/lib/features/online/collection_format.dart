/// Formats large play counts into compact Chinese 万/亿 units.
String formatCompactCount(int value) {
  if (value <= 0) return '0';
  if (value < 10000) return '$value';
  if (value < 100000000) return '${_trimDecimal(value / 10000)}万';
  return '${_trimDecimal(value / 100000000)}亿';
}

String _trimDecimal(double value) {
  final formatted = value.toStringAsFixed(1);
  return formatted.endsWith('.0')
      ? formatted.substring(0, formatted.length - 2)
      : formatted;
}
