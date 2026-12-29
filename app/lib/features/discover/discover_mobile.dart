import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../theme/qilv_art.dart';
import '../shared/mobile_ui.dart';
import '../shell/shell_navigation.dart';
import 'discover_widgets.dart';
import 'remote_track_sheet.dart';

/// Mobile feed for Discover: a compact hero, native shortcut row, numbered
/// hot songs, and a two-column recommended playlist grid.
class DiscoverMobileFeed extends StatelessWidget {
  const DiscoverMobileFeed({
    super.key,
    required this.chartSource,
    required this.hotSongs,
    required this.hotSourceName,
    required this.hotLoading,
    required this.hotError,
    required this.recommended,
    required this.recommendedLoading,
    required this.recommendedError,
    required this.onRefreshHot,
    required this.onOpenPlaylist,
  });

  final String chartSource;
  final List<RemoteTrack> hotSongs;
  final String? hotSourceName;
  final bool hotLoading;
  final String? hotError;
  final List<RemotePlaylist> recommended;
  final bool recommendedLoading;
  final String? recommendedError;
  final VoidCallback onRefreshHot;
  final ValueChanged<RemotePlaylist> onOpenPlaylist;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 18),
      children: [
        _DiscoverHero(sourceName: chartSource),
        const SizedBox(height: 20),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 2),
          child: QilvMobileSectionTitle(title: '快捷入口'),
        ),
        const SizedBox(height: 10),
        const _DiscoverShortcutRow(),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: QilvMobileSectionTitle(
            title: '此刻热听',
            subtitle: hotSourceName,
            actionLabel: '刷新',
            actionIcon: Icons.refresh_rounded,
            onAction: hotLoading ? null : onRefreshHot,
          ),
        ),
        const SizedBox(height: 6),
        _hotSongs(context),
        if (recommendedLoading || recommended.isNotEmpty) ...[
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: QilvMobileSectionTitle(
              title: '为你推荐',
              actionLabel: '全部歌单',
              onAction: () =>
                  ShellScope.of(context).navigate(ShellScreen.collections),
            ),
          ),
          const SizedBox(height: 10),
          _recommendedGrid(context),
        ] else if (recommendedError != null) ...[
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              '推荐歌单暂时不可用：$recommendedError',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(fontSize: 12),
            ),
          ),
        ],
      ],
    );
  }

  Widget _hotSongs(BuildContext context) {
    final theme = Theme.of(context);
    if (hotError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                hotError!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  color: theme.colorScheme.error,
                ),
              ),
            ),
            TextButton(
              onPressed: hotLoading ? null : onRefreshHot,
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (hotSongs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: hotLoading
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  '暂时没有热歌数据，稍后再来看看。',
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                ),
        ),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < hotSongs.length && i < 5; i++)
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 26,
                child: Text(
                  '${i + 1}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: i == 0
                        ? theme.colorScheme.primary
                        : (i < 3
                              ? const Color(0xFFC97E62)
                              : theme.colorScheme.onSurfaceVariant.withValues(
                                  alpha: .65,
                                )),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: RemoteTrackRow(
                  track: hotSongs[i],
                  onTap: () => showRemoteTrackSheet(context, hotSongs[i]),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _recommendedGrid(BuildContext context) {
    if (recommendedLoading && recommended.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    final items = recommended.take(8).toList();
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 14,
        crossAxisSpacing: 13,
        childAspectRatio: .68,
      ),
      itemBuilder: (context, index) => RemotePlaylistCard(
        playlist: items[index],
        onTap: () => onOpenPlaylist(items[index]),
      ),
    );
  }
}

class _DiscoverHero extends StatelessWidget {
  const _DiscoverHero({required this.sourceName});

  final String sourceName;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '打开榜单与热歌',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => ShellScope.of(context).navigate(ShellScreen.rankings),
          child: Ink(
            height: 172,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF172333),
                  Color(0xFF203A43),
                  Color(0xFF2F5A50),
                ],
              ),
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -16,
                  top: -6,
                  child: ExcludeSemantics(child: GrooveArt(size: 170)),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: 132,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            const Color(0xFF2B5049).withValues(alpha: 0),
                            const Color(0xFF2B5049).withValues(alpha: .9),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 132, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$sourceName · 实时榜单',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: const Color(0xFF8BD1C0),
                          fontWeight: FontWeight.w700,
                          letterSpacing: .2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '榜单与热歌',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '听此刻正在上升的旋律',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: .72),
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 13),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .14),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: .16),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '去听榜单',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(width: 3),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 17,
                              color: Colors.white,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscoverShortcutRow extends StatelessWidget {
  const _DiscoverShortcutRow();

  static const _items = <(IconData, String, ShellScreen, Color)>[
    (Icons.leaderboard_rounded, '榜单', ShellScreen.rankings, Color(0xFFE6F2EE)),
    (
      Icons.library_music_rounded,
      '歌单',
      ShellScreen.collections,
      Color(0xFFFBF0E2),
    ),
    (Icons.podcasts_rounded, '音源', ShellScreen.sources, Color(0xFFF3ECEF)),
    (Icons.lyrics_rounded, '歌词', ShellScreen.lyrics, Color(0xFFE7F1EF)),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Row(
      children: [
        for (final (icon, label, screen, tint) in _items)
          Expanded(
            child: Semantics(
              button: true,
              label: label,
              child: ExcludeSemantics(
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => ShellScope.of(context).navigate(screen),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            color: dark
                                ? theme.colorScheme.surfaceContainerHigh
                                : tint,
                            borderRadius: BorderRadius.circular(19),
                          ),
                          child: Icon(
                            icon,
                            size: 25,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Compact empty-state button used by the hero if we need it later.
class DiscoverMobileNote extends StatelessWidget {
  const DiscoverMobileNote({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 12),
    );
  }
}
