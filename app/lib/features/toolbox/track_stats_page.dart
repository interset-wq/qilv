import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/stats.dart';
import '../shared/state_views.dart';
import 'stats_widgets.dart';

/// Per-track listening frequency detail opened from "常听音乐".
class TrackStatsPage extends StatefulWidget {
  const TrackStatsPage({
    super.key,
    required this.trackKey,
    this.initialTitle = '',
  });

  final String trackKey;
  final String initialTitle;

  @override
  State<TrackStatsPage> createState() => _TrackStatsPageState();
}

class _TrackStatsPageState extends State<TrackStatsPage> {
  late Future<ListeningTrackDetail> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<ListeningTrackDetail> _load() =>
      context.read<ApiClient>().listeningTrackStats(widget.trackKey);

  Future<void> _refresh() async {
    final future = _load();
    setState(() => _future = future);
    try {
      await future;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = widget.initialTitle.trim();
    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        title: Text(
          title.isEmpty ? '听歌频率' : title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: '刷新统计',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<ListeningTrackDetail>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done &&
              !snapshot.hasData) {
            return const Center(child: QilvLoadingView(label: '正在读取听歌频率…'));
          }
          if (snapshot.hasError && !snapshot.hasData) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                QilvErrorBanner(
                  message: '读取歌曲听歌记录失败：${friendlyError(snapshot.error!)}',
                  onRetry: _refresh,
                ),
              ],
            );
          }
          final detail = snapshot.data;
          if (detail == null) return const SizedBox.shrink();
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                _summaryCard(theme, detail),
                const StatsSectionLabel('最近 30 天频率'),
                _frequencyCard(theme, detail),
                const StatsSectionLabel('听歌时段'),
                _hoursCard(theme, detail),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _summaryCard(ThemeData theme, ListeningTrackDetail detail) {
    final averageMs = detail.playCount > 0
        ? (detail.totalDurationMs / detail.playCount).round()
        : 0;
    final subtitle = [
      detail.artist,
      detail.album,
    ].where((value) => value.trim().isNotEmpty).join(' · ');
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    Icons.music_note_rounded,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        detail.title.isEmpty ? '未知歌曲' : detail.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _Metric(label: '播放次数', value: '${detail.playCount} 次'),
                ),
                Expanded(
                  child: _Metric(
                    label: '累计时长',
                    value: formatListenDuration(detail.totalDurationMs),
                  ),
                ),
                Expanded(
                  child: _Metric(
                    label: '平均每次',
                    value: formatListenDuration(averageMs),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Divider(height: 1, color: theme.dividerColor.withValues(alpha: .7)),
            const SizedBox(height: 10),
            Text(
              '首次播放 ${formatListenDateTime(detail.firstPlayedAt)}',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '最近播放 ${formatListenDateTime(detail.lastPlayedAt)}',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _frequencyCard(ThemeData theme, ListeningTrackDetail detail) {
    final daily = detail.daily;
    final last7 = daily.length >= 7 ? daily.sublist(daily.length - 7) : daily;
    final last7Plays = last7.fold<int>(0, (sum, day) => sum + day.playCount);
    final last7Ms = last7.fold<int>(0, (sum, day) => sum + day.listenedMs);
    final recentTotal = daily.fold<int>(0, (sum, day) => sum + day.playCount);
    final activeDays = daily.where((day) => day.playCount > 0).length;
    final maxDaily = daily.fold<int>(
      0,
      (value, day) => math.max(value, day.playCount),
    );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '近 30 天 $recentTotal 次 · $activeDays 天有播放 · 近 7 天 $last7Plays 次（${formatListenDuration(last7Ms)}）',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            if (maxDaily <= 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  '最近 30 天没有播放记录。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else ...[
              StatsDayBarChart(days: daily, height: 64, showLabels: false),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    daily.isEmpty ? '' : formatListenDayLabel(daily.first.date),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    '今天',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _hoursCard(ThemeData theme, ListeningTrackDetail detail) {
    final peak = detail.hours.reduce(
      (a, b) => a.listenedMs >= b.listenedMs ? a : b,
    );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              peak.listenedMs > 0
                  ? '最常在 ${peak.hour}:00–${(peak.hour + 1) % 24}:00 播放'
                  : '暂无时段分布',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            StatsHourBarChart(hours: detail.hours),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10.5,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}
