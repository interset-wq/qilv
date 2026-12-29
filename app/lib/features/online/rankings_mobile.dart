import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../theme/qilv_art.dart';
import '../discover/remote_track_sheet.dart';
import '../shared/mobile_ui.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'online_common.dart';

/// Mobile rankings screen: source pills, horizontal chart cards, a compact
/// chart header, and a clean ranked song list without desktop panels.
class MobileRankingsView extends StatelessWidget {
  const MobileRankingsView({
    super.key,
    required this.sources,
    required this.selectedSource,
    required this.topLists,
    required this.selectedList,
    required this.songs,
    required this.loadingLists,
    required this.loadingSongs,
    required this.error,
    required this.songsError,
    required this.enabled,
    required this.onEnable,
    required this.onSelectSource,
    required this.onRefresh,
    required this.onSelectList,
    required this.onRetrySongs,
  });

  final List<MusicSource> sources;
  final String? selectedSource;
  final List<RemoteTopList> topLists;
  final RemoteTopList? selectedList;
  final List<RemoteTrack> songs;
  final bool loadingLists;
  final bool loadingSongs;
  final String? error;
  final String? songsError;
  final bool enabled;
  final VoidCallback onEnable;
  final ValueChanged<String> onSelectSource;
  final Future<void> Function() onRefresh;
  final ValueChanged<RemoteTopList> onSelectList;
  final VoidCallback onRetrySongs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
        children: [
          if (!enabled) ...[
            QilvNoteCard(
              icon: Icons.lock_outline_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '开启在线功能后即可查看各音源榜单。',
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 12.5),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.tonal(
                    onPressed: onEnable,
                    child: const Text('查看说明并开启'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (sources.isNotEmpty)
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: sources.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, index) {
                  final source = sources[index];
                  return QilvSourcePill(
                    label: source.name,
                    sourceId: source.id,
                    compact: true,
                    selected: selectedSource == source.id,
                    onTap: () => onSelectSource(source.id),
                  );
                },
              ),
            ),
          const SizedBox(height: 14),
          if (loadingLists && topLists.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 38),
              child: QilvLoadingView(label: '正在读取榜单…'),
            )
          else if (error != null)
            QilvErrorBanner(message: error!, onRetry: onRefresh)
          else if (enabled && selectedSource == null && topLists.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 26),
              child: QilvEmptyState(
                icon: Icons.leaderboard_outlined,
                title: '当前没有支持榜单的音源',
                message: '接入更多支持榜单的音源后，榜单会按来源出现在这里。',
              ),
            )
          else if (topLists.isNotEmpty) ...[
            SizedBox(
              height: 124,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: topLists.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, index) {
                  final item = topLists[index];
                  return _ChartCard(
                    item: item,
                    selected: selectedList?.id == item.id,
                    onTap: () => onSelectList(item),
                  );
                },
              ),
            ),
            if (selectedList != null) ...[
              const SizedBox(height: 16),
              _ChartHeader(
                list: selectedList!,
                loading: loadingSongs,
                songCount: songs.length,
                onPlay: songs.isEmpty || loadingSongs
                    ? null
                    : () => playRemoteTracks(context, songs),
              ),
              const SizedBox(height: 10),
              if (loadingSongs)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: QilvLoadingView(label: '正在读取榜单曲目…'),
                )
              else if (songsError != null)
                QilvErrorBanner(message: songsError!, onRetry: onRetrySongs)
              else if (songs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: QilvEmptyState(
                    icon: Icons.music_off_rounded,
                    title: '这个榜单暂时没有曲目',
                  ),
                )
              else
                for (var index = 0; index < songs.length; index++)
                  _RankSongRow(song: songs[index], index: index),
            ],
          ] else if (selectedSource != null && !loadingLists)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: QilvEmptyState(
                icon: Icons.leaderboard_outlined,
                title: '这个音源暂未返回榜单',
                message: '可以切换其他来源，或下拉刷新。',
              ),
            ),
          const SizedBox(height: 12),
          Text(
            '榜单顺序与更新信息来自所选音源。',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: .8),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final RemoteTopList item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: item.name,
      child: ExcludeSemantics(
        child: SizedBox(
          width: 172,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: onTap,
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: selected
                        ? theme.colorScheme.primary
                        : Colors.transparent,
                    width: 2,
                  ),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF243C46),
                      Color(0xFF1A2A34),
                      Color(0xFF365B52),
                    ],
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (item.cover.isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.network(
                          item.cover,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: .05),
                            Colors.black.withValues(alpha: .68),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      right: 10,
                      bottom: 10,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                            ),
                          ),
                          if (item.updateFrequency.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              item.updateFrequency,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .68),
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Positioned(
                      right: 10,
                      top: 10,
                      child: Icon(
                        Icons.leaderboard_rounded,
                        size: 18,
                        color: Colors.white70,
                      ),
                    ),
                    if (selected)
                      Positioned(
                        right: 8,
                        top: 8,
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 15,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChartHeader extends StatelessWidget {
  const _ChartHeader({
    required this.list,
    required this.loading,
    required this.songCount,
    required this.onPlay,
  });

  final RemoteTopList list;
  final bool loading;
  final int songCount;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final meta = [
      if (list.updateFrequency.isNotEmpty) list.updateFrequency,
      if (songCount > 0 && !loading) '$songCount 首',
    ].join(' · ');
    final description = list.description.trim();
    return QilvMobileCard(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1D323D), Color(0xFF172732), Color(0xFF24423F)],
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          _ChartCover(label: list.name, cover: list.cover, size: 76),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  list.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.3,
                    height: 1.22,
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .68),
                      fontSize: 11.5,
                    ),
                  ),
                ],
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .62),
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: '播放榜单',
            child: IconButton.filled(
              tooltip: '播放榜单',
              onPressed: onPlay,
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFF54B5A1),
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.white.withValues(alpha: .12),
                fixedSize: const Size.square(48),
              ),
              icon: const Icon(Icons.play_arrow_rounded, size: 28),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartCover extends StatelessWidget {
  const _ChartCover({required this.label, required this.cover, this.size = 76});

  final String label;
  final String cover;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (cover.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size * .22),
        child: Image.network(
          cover,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _fallback(),
        ),
      );
    }
    return _fallback();
  }

  Widget _fallback() {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD9AF77), Color(0xFF566D68), Color(0xFF283A43)],
        ),
      ),
      child: Text(
        label.trim().isEmpty ? '榜' : label.trim().substring(0, 1),
        style: TextStyle(
          color: Colors.white,
          fontSize: size * .34,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _RankSongRow extends StatelessWidget {
  const _RankSongRow({required this.song, required this.index});

  final RemoteTrack song;
  final int index;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seed = song.id.isNotEmpty ? song.id : song.name;
    final subtitle = [
      song.artist,
      song.album,
    ].where((value) => value.isNotEmpty).join(' · ');
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => showRemoteTrackSheet(context, song),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  '${index + 1}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: index == 0
                        ? theme.colorScheme.primary
                        : (index < 3
                              ? const Color(0xFFC97E62)
                              : theme.colorScheme.onSurfaceVariant.withValues(
                                  alpha: .68,
                                )),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              song.cover.isNotEmpty
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        song.cover,
                        width: 46,
                        height: 46,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            QilvCoverTile(seed: seed, size: 46),
                      ),
                    )
                  : QilvCoverTile(seed: seed, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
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
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (song.isVip)
                Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    'VIP',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
              const SizedBox(width: 2),
              Icon(
                Icons.more_horiz_rounded,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: .7),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
