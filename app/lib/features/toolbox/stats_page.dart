import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/stats.dart';
import '../shared/state_views.dart';
import 'stats_widgets.dart';
import 'track_stats_page.dart';

/// Listening statistics overview opened from the toolbox.
class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  late Future<ListeningStats> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<ListeningStats> _load() => context.read<ApiClient>().listeningStats();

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
    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        title: const Text('听歌统计'),
        actions: [
          IconButton(
            tooltip: '刷新统计',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<ListeningStats>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done &&
              !snapshot.hasData) {
            return const Center(child: QilvLoadingView(label: '正在汇总听歌记录…'));
          }
          if (snapshot.hasError && !snapshot.hasData) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                QilvErrorBanner(
                  message: '读取听歌统计失败：${friendlyError(snapshot.error!)}',
                  onRetry: _refresh,
                ),
              ],
            );
          }
          final stats = snapshot.data;
          if (stats == null || stats.totalPlays == 0) {
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(24, 72, 24, 32),
                children: const [
                  QilvEmptyState(
                    icon: Icons.insights_rounded,
                    title: '还没有听歌记录',
                    message: '开始播放音乐后，这里会汇总听歌时长、常听歌曲、平台分布和本周回顾。',
                  ),
                ],
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
              children: [
                _summaryCard(theme, stats),
                const StatsSectionLabel('本周回顾'),
                _weeklyCard(context, theme, stats.weekly),
                const StatsSectionLabel('听歌时段'),
                _hoursCard(theme, stats.hours),
                if (stats.platforms.isNotEmpty) ...[
                  const StatsSectionLabel('平台分布'),
                  _platformsCard(context, theme, stats),
                ],
                if (stats.topTracks.isNotEmpty) ...[
                  const StatsSectionLabel('常听音乐'),
                  _topTracksCard(context, theme, stats.topTracks),
                ],
                if (stats.topArtists.isNotEmpty) ...[
                  const StatsSectionLabel('常听歌手'),
                  _topArtistsCard(theme, stats.topArtists),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _summaryCard(ThemeData theme, ListeningStats stats) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    Icons.headphones_rounded,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '累计听歌时长',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatListenDuration(stats.totalDurationMs),
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '今日 ${formatListenDuration(stats.todayDurationMs)} · 共 ${stats.totalPlays} 次播放',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Divider(height: 1, color: theme.dividerColor.withValues(alpha: .7)),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _Metric(
                    label: '连续听歌',
                    value: '${stats.currentStreak} 天',
                    hint: '最长 ${stats.longestStreak} 天',
                  ),
                ),
                Expanded(
                  child: _Metric(
                    label: '活跃天数',
                    value: '${stats.activeDays} 天',
                    hint: '${stats.trackCount} 首歌',
                  ),
                ),
                Expanded(
                  child: _Metric(
                    label: '涉及歌手',
                    value: '${stats.artistCount} 位',
                    hint: '${stats.platforms.length} 个平台',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _weeklyCard(
    BuildContext context,
    ThemeData theme,
    ListeningWeeklyRecap weekly,
  ) {
    final topTrack = weekly.topTrack;
    final topArtist = weekly.topArtist;
    final range =
        '${formatListenDayLabel(weekly.startDate)}–${formatListenDayLabel(weekly.endDate)}';
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '本周听歌',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        formatListenDuration(weekly.totalDurationMs),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${weekly.playCount} 次播放 · ${weekly.activeDays} 天有听歌',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  range,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (weekly.totalDurationMs == 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  '本周还没有听歌记录。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              StatsDayBarChart(days: weekly.days, height: 56),
            if (topTrack != null) ...[
              const SizedBox(height: 12),
              Divider(
                height: 1,
                color: theme.dividerColor.withValues(alpha: .7),
              ),
              const SizedBox(height: 10),
              _insightRow(
                context,
                icon: Icons.music_note_rounded,
                label: '本周最常听',
                value: topTrack.artist.trim().isEmpty
                    ? topTrack.title
                    : '${topTrack.title} · ${topTrack.artist}',
                trailing: '${topTrack.playCount} 次',
              ),
            ],
            if (topArtist != null) ...[
              const SizedBox(height: 8),
              _insightRow(
                context,
                icon: Icons.person_outline_rounded,
                label: '本周最常听歌手',
                value: topArtist.artist,
                trailing: formatListenDuration(topArtist.listenedMs),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _hoursCard(ThemeData theme, List<ListeningHourStat> hours) {
    final peak = hours.reduce((a, b) => a.listenedMs >= b.listenedMs ? a : b);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              peak.listenedMs > 0
                  ? '最常在 ${peak.hour}:00–${(peak.hour + 1) % 24}:00 听歌'
                  : '暂无时段分布',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            StatsHourBarChart(hours: hours),
          ],
        ),
      ),
    );
  }

  Widget _platformsCard(
    BuildContext context,
    ThemeData theme,
    ListeningStats stats,
  ) {
    final total = stats.totalDurationMs;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            for (var i = 0; i < stats.platforms.length; i++) ...[
              if (i > 0) const SizedBox(height: 14),
              _platformRow(context, theme, stats.platforms[i], total),
            ],
          ],
        ),
      ),
    );
  }

  Widget _platformRow(
    BuildContext context,
    ThemeData theme,
    ListeningPlatformStat platform,
    int totalMs,
  ) {
    final ratio = totalMs > 0
        ? (platform.listenedMs / totalMs).clamp(0.0, 1.0).toDouble()
        : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                listenSourceLabel(context, platform.source),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${formatListenDuration(platform.listenedMs)} · ${(ratio * 100).round()}%',
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: ratio, minHeight: 6),
        ),
      ],
    );
  }

  Widget _topTracksCard(
    BuildContext context,
    ThemeData theme,
    List<ListeningTrackStat> tracks,
  ) {
    final visible = tracks.take(10).toList();
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < visible.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 48,
                color: theme.dividerColor.withValues(alpha: .7),
              ),
            ListTile(
              contentPadding: const EdgeInsets.only(left: 12, right: 4),
              leading: SizedBox(
                width: 24,
                child: Center(
                  child: Text(
                    '${i + 1}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: i == 0
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              title: Text(
                visible[i].title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '${visible[i].artist} · ${visible[i].playCount} 次 · ${formatListenDuration(visible[i].listenedMs)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => TrackStatsPage(
                    trackKey: visible[i].trackKey,
                    initialTitle: visible[i].title,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _topArtistsCard(ThemeData theme, List<ListeningArtistStat> artists) {
    final visible = artists.take(10).toList();
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < visible.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 48,
                color: theme.dividerColor.withValues(alpha: .7),
              ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              leading: SizedBox(
                width: 24,
                child: Center(
                  child: Text(
                    '${i + 1}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: i == 0
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              title: Text(
                visible[i].artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '${visible[i].playCount} 次 · ${visible[i].trackCount} 首歌 · ${formatListenDuration(visible[i].listenedMs)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _insightRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    required String trailing,
  }) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 16, color: theme.colorScheme.primary),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          trailing,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10.5,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, required this.hint});

  final String label;
  final String value;
  final String hint;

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
        Text(
          hint,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10.5,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
