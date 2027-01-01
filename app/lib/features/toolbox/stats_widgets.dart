import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/online_controller.dart';
import '../../core/stats.dart';

String listenSourceLabel(BuildContext context, String source) {
  if (source == 'local' || source.isEmpty) return '本地';
  try {
    final name = context.read<OnlineController>().sourceById(source)?.name;
    if (name != null && name.trim().isNotEmpty) return name.trim();
  } catch (_) {}
  return switch (source) {
    'netease' => '网易云音乐',
    'qq' => 'QQ 音乐',
    'kugou' => '酷狗音乐',
    'kuwo' => '酷我音乐',
    'migu' => '咪咕音乐',
    'soda' => '汽水音乐',
    'spotify' => 'Spotify',
    _ => source,
  };
}

class StatsSectionLabel extends StatelessWidget {
  const StatsSectionLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: .3,
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class StatsDayBarChart extends StatelessWidget {
  const StatsDayBarChart({
    super.key,
    required this.days,
    this.height = 60,
    this.showLabels = true,
  });

  final List<ListeningDayStat> days;
  final double height;
  final bool showLabels;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (days.isEmpty) return const SizedBox.shrink();
    final maxMs = days.fold<int>(
      0,
      (value, day) => math.max(value, day.listenedMs),
    );
    final spacing = days.length <= 7 ? 2.5 : 0.7;
    return Column(
      children: [
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final day in days)
                Expanded(
                  child: Tooltip(
                    message:
                        '${formatListenDayLabel(day.date)} · ${formatListenDuration(day.listenedMs)} · ${day.playCount} 次',
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: spacing),
                      child: Container(
                        height: day.listenedMs <= 0
                            ? 3
                            : math.max(
                                4,
                                height * (day.listenedMs / math.max(1, maxMs)),
                              ),
                        decoration: BoxDecoration(
                          color: day.listenedMs <= 0
                              ? theme.colorScheme.surfaceContainerHighest
                              : (day.playCount > 0
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.primary.withValues(
                                        alpha: .4,
                                      )),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (showLabels) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 0; i < days.length; i++)
                Expanded(
                  child: Center(
                    child: Text(
                      _weekdayLabel(days[i].date),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  String _weekdayLabel(String date) {
    final parsed = DateTime.tryParse(date);
    if (parsed == null) return '';
    const labels = ['一', '二', '三', '四', '五', '六', '日'];
    return labels[(parsed.weekday - 1).clamp(0, 6)];
  }
}

class StatsHourBarChart extends StatelessWidget {
  const StatsHourBarChart({super.key, required this.hours, this.height = 72});

  final List<ListeningHourStat> hours;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = hours.length >= 24
        ? hours.sublist(0, 24)
        : [
            for (var hour = 0; hour < 24; hour++)
              hours.where((item) => item.hour == hour).firstOrNull ??
                  ListeningHourStat(hour: hour, listenedMs: 0, playCount: 0),
          ];
    final maxMs = items.fold<int>(
      0,
      (value, item) => math.max(value, item.listenedMs),
    );
    final peakHour = maxMs <= 0
        ? -1
        : items.firstWhere((item) => item.listenedMs == maxMs).hour;
    return Column(
      children: [
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final item in items)
                Expanded(
                  child: Tooltip(
                    message:
                        '${item.hour}:00–${(item.hour + 1) % 24}:00 · ${formatListenDuration(item.listenedMs)} · ${item.playCount} 次',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: Container(
                        height: item.listenedMs <= 0
                            ? 3
                            : math.max(
                                4,
                                height * (item.listenedMs / math.max(1, maxMs)),
                              ),
                        decoration: BoxDecoration(
                          color: item.listenedMs <= 0
                              ? theme.colorScheme.surfaceContainerHighest
                              : (item.hour == peakHour
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.primary.withValues(
                                        alpha: .42,
                                      )),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final label in const ['0时', '6时', '12时', '18时', '23时'])
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
