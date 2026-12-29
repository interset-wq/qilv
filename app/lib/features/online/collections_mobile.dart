import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../theme/qilv_art.dart';
import '../discover/discover_widgets.dart';
import '../discover/remote_track_sheet.dart';
import '../shared/mobile_ui.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'online_common.dart';

/// Mobile playlist browser: source pills, a native segmented switch, category
/// pills, and a two-column borderless playlist grid.
class MobileCollectionsView extends StatelessWidget {
  const MobileCollectionsView({
    super.key,
    required this.sources,
    required this.sourceId,
    required this.categoryMode,
    required this.canSwitchMode,
    required this.categories,
    required this.selectedCategory,
    required this.playlists,
    required this.loading,
    required this.error,
    required this.enabled,
    required this.onEnable,
    required this.onSelectSource,
    required this.onSelectMode,
    required this.onSelectCategory,
    required this.onRefresh,
    required this.onOpenPlaylist,
  });

  final List<MusicSource> sources;
  final String? sourceId;
  final bool categoryMode;
  final bool canSwitchMode;
  final List<PlaylistCategory> categories;
  final PlaylistCategory? selectedCategory;
  final List<RemotePlaylist> playlists;
  final bool loading;
  final String? error;
  final bool enabled;
  final VoidCallback onEnable;
  final ValueChanged<String> onSelectSource;
  final ValueChanged<bool> onSelectMode;
  final ValueChanged<PlaylistCategory> onSelectCategory;
  final Future<void> Function() onRefresh;
  final ValueChanged<RemotePlaylist> onOpenPlaylist;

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
                    '开启在线功能后即可浏览歌单与专辑。',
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
                    selected: sourceId == source.id,
                    onTap: () => onSelectSource(source.id),
                  );
                },
              ),
            ),
          if (canSwitchMode) ...[
            const SizedBox(height: 12),
            QilvMobileSegmented(
              labels: const ['推荐歌单', '分类歌单'],
              selectedIndex: categoryMode ? 1 : 0,
              onChanged: (index) => onSelectMode(index == 1),
            ),
          ],
          if (categoryMode && categories.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, index) {
                  final category = categories[index];
                  return QilvMobilePill(
                    label: category.name,
                    selected: selectedCategory?.id == category.id,
                    onTap: () => onSelectCategory(category),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (loading && playlists.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: QilvLoadingView(label: '正在读取歌单…'),
            )
          else if (error != null)
            QilvErrorBanner(message: error!, onRetry: onRefresh)
          else if (enabled && sourceId != null && playlists.isEmpty && !loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: QilvEmptyState(
                icon: Icons.queue_music_rounded,
                title: categoryMode ? '这个分类下暂时没有歌单' : '这个音源暂未返回推荐歌单',
                message: '切换到其他来源或分类，或到发现页搜索歌单与专辑。',
              ),
            )
          else if (playlists.isNotEmpty)
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: playlists.take(40).length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 16,
                crossAxisSpacing: 13,
                childAspectRatio: .68,
              ),
              itemBuilder: (_, index) {
                final playlist = playlists[index];
                return RemotePlaylistCard(
                  playlist: playlist,
                  onTap: () => onOpenPlaylist(playlist),
                );
              },
            ),
          if (enabled && playlists.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(
              '导入会创建本地歌单，并在下载完成后自动关联曲目。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: .8),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Mobile playlist detail with an immersive header and compact action row.
class MobileCollectionDetail extends StatelessWidget {
  const MobileCollectionDetail({
    super.key,
    required this.playlist,
    required this.sourceId,
    required this.songs,
    required this.loading,
    required this.error,
    required this.onBack,
    required this.onRetry,
  });

  final RemotePlaylist playlist;
  final String sourceId;
  final List<RemoteTrack> songs;
  final bool loading;
  final String? error;
  final VoidCallback onBack;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sourceName = sourceNameFor(context, sourceId);
    final title = playlist.name.isEmpty ? '未命名歌单' : playlist.name;
    final description = playlist.description.trim();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Row(
          children: [
            QilvMobileIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: '返回歌单与专辑',
              size: 40,
              onPressed: onBack,
            ),
            const SizedBox(width: 8),
            Text(
              '歌单',
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -.4,
              ),
            ),
            const Spacer(),
            QilvMobilePill(label: sourceName, selected: false, onTap: onBack),
          ],
        ),
        const SizedBox(height: 12),
        QilvMobileCard(
          padding: const EdgeInsets.all(18),
          radius: 26,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1C303A), Color(0xFF172733), Color(0xFF2A5049)],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _PlaylistArt(playlist: playlist, size: 108),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            height: 1.24,
                            letterSpacing: -.35,
                          ),
                        ),
                        const SizedBox(height: 7),
                        if (playlist.creator.isNotEmpty)
                          Text(
                            playlist.creator,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: .72),
                              fontSize: 12.5,
                            ),
                          ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _MetaTag(
                              label: playlist.trackCount > 0
                                  ? '${playlist.trackCount} 首'
                                  : '${songs.length} 首',
                            ),
                            if (playlist.playCount > 0)
                              _MetaTag(label: '播放 ${playlist.playCount}'),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .62),
                    fontSize: 12,
                    height: 1.55,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        _ActionRow(playlist: playlist, sourceId: sourceId, songs: songs),
        const SizedBox(height: 22),
        QilvMobileSectionTitle(
          title: '歌曲',
          subtitle: loading ? '正在读取…' : '${songs.length} 首',
        ),
        const SizedBox(height: 6),
        if (loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: QilvLoadingView(label: '正在读取歌单曲目…'),
          )
        else if (error != null)
          QilvErrorBanner(message: error!, onRetry: onRetry)
        else if (songs.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 26),
            child: QilvEmptyState(
              icon: Icons.music_off_rounded,
              title: '这个歌单没有可显示的曲目',
            ),
          )
        else
          for (final song in songs)
            RemoteTrackRow(
              track: song,
              onTap: () => showRemoteTrackSheet(context, song),
            ),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.playlist,
    required this.sourceId,
    required this.songs,
  });

  final RemotePlaylist playlist;
  final String sourceId;
  final List<RemoteTrack> songs;

  @override
  Widget build(BuildContext context) {
    final title = playlist.name.trim().isEmpty
        ? '导入的远程歌单'
        : playlist.name.trim();
    return Row(
      children: [
        Expanded(
          child: QilvMobilePrimaryButton(
            label: '播放全部',
            icon: Icons.play_arrow_rounded,
            expanded: true,
            onPressed: songs.isEmpty
                ? null
                : () => playRemoteTracks(context, songs),
          ),
        ),
        const SizedBox(width: 8),
        _DetailAction(
          icon: Icons.queue_music_rounded,
          label: '入队',
          onTap: songs.isEmpty
              ? null
              : () => enqueueRemoteTracks(context, songs),
        ),
        _DetailAction(
          icon: Icons.library_add_rounded,
          label: '导入',
          onTap: songs.isEmpty
              ? null
              : () =>
                    importRemoteCollection(context, name: title, tracks: songs),
        ),
        _DetailAction(
          icon: Icons.download_rounded,
          label: '下载',
          onTap: songs.isEmpty
              ? null
              : () => downloadRemoteTracks(context, songs),
        ),
      ],
    );
  }
}

class _DetailAction extends StatelessWidget {
  const _DetailAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 48,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          QilvMobileIconButton(
            icon: icon,
            tooltip: label,
            size: 44,
            iconSize: 21,
            onPressed: onTap,
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaTag extends StatelessWidget {
  const _MetaTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: Colors.white.withValues(alpha: .88),
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _PlaylistArt extends StatelessWidget {
  const _PlaylistArt({required this.playlist, required this.size});

  final RemotePlaylist playlist;
  final double size;

  @override
  Widget build(BuildContext context) {
    final seed = playlist.id.isNotEmpty ? playlist.id : playlist.name;
    if (playlist.cover.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Image.network(
          playlist.cover,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => QilvCoverTile(
            seed: seed,
            size: size,
            radius: 20,
            icon: Icons.queue_music_rounded,
          ),
        ),
      );
    }
    return QilvCoverTile(
      seed: seed,
      size: size,
      radius: 20,
      icon: Icons.queue_music_rounded,
    );
  }
}
