import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/android_library_bridge.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../shared/mobile_ui.dart';
import '../shared/state_views.dart';
import '../shell/shell_navigation.dart';
import 'library_search_page.dart';
import 'playlist_actions.dart';
import 'track_row.dart';

typedef MobileLibraryFilterCallback = void Function({
  bool favorites,
  int? playlistId,
});

/// Mobile-first library with top-level Song, Playlist, and Favorite sections.
class MobileLibraryView extends StatelessWidget {
  const MobileLibraryView({
    super.key,
    required this.library,
    required this.section,
    required this.search,
    required this.playlistId,
    required this.playlistRequest,
    required this.onScan,
    required this.onCancelScan,
    required this.onAddFolder,
    required this.onCreatePlaylist,
    required this.onFilterSelected,
    required this.onRetryPlaylist,
  });

  final LibraryController library;
  final LibrarySection section;
  final TextEditingController search;
  final int? playlistId;
  final Future<List<LocalTrack>>? playlistRequest;
  final VoidCallback onScan;
  final VoidCallback onCancelScan;
  final VoidCallback onAddFolder;
  final VoidCallback onCreatePlaylist;
  final MobileLibraryFilterCallback onFilterSelected;
  final VoidCallback onRetryPlaylist;

  static const _playlistColors = [
    [Color(0xFF2E8677), Color(0xFF1F5D55)],
    [Color(0xFFB87A66), Color(0xFF7C4C44)],
    [Color(0xFF5D7890), Color(0xFF3C556C)],
    [Color(0xFF8D7A9E), Color(0xFF594967)],
    [Color(0xFFA98A5F), Color(0xFF705A3C)],
  ];

  @override
  Widget build(BuildContext context) {
    return switch (section) {
      LibrarySection.songs => _songsView(context),
      LibrarySection.playlists => _playlistsView(context),
      LibrarySection.recent => _recentView(context),
      LibrarySection.favorites => _favoritesView(context),
    };
  }

  Widget _songsView(BuildContext context) {
    final tracks = library.tracks;
    final pristineEmpty =
        !library.loading &&
        library.roots.isEmpty &&
        library.playlists.isEmpty &&
        library.query.trim().isEmpty &&
        tracks.isEmpty;
    if (pristineEmpty) {
      return CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: _EmptyLibrary(
              scanning: library.scanning,
              onAddFolder: onAddFolder,
              onScan: onScan,
            ),
          ),
        ],
      );
    }
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _searchField(context),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _StatusLine(library: library)),
                    const SizedBox(width: 8),
                    QilvMobileIconButton(
                      icon: Icons.add_rounded,
                      tooltip: '添加音乐',
                      filled: true,
                      size: 38,
                      onPressed: () => _openActions(context),
                    ),
                  ],
                ),
                if (library.scanning) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: const LinearProgressIndicator(minHeight: 3),
                  ),
                ],
                const SizedBox(height: 14),
                _ListHeader(
                  title: library.query.trim().isNotEmpty ? '搜索结果' : '全部歌曲',
                  meta: library.query.trim().isNotEmpty
                      ? '${tracks.length} 首匹配'
                      : '${tracks.length} 首歌曲',
                  showPlay: tracks.isNotEmpty,
                  onPlayAll: () => _playAll(context, tracks, shuffle: false),
                  onShuffle: () => _playAll(context, tracks, shuffle: true),
                ),
                if (library.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: QilvErrorBanner(
                      message: library.error!,
                      onRetry: library.load,
                    ),
                  ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
        _trackContentSliver(context, tracks, _songsEmpty(context)),
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
      ],
    );
  }

  Widget _songsEmpty(BuildContext context) {
    if (library.query.trim().isNotEmpty) {
      return QilvEmptyState(
        icon: Icons.search_off_rounded,
        title: '没有找到「${library.query.trim()}」',
        message: '换个关键词试试，或清空搜索查看全部曲目。',
        action: TextButton.icon(
          onPressed: () {
            search.clear();
            library.setQuery('');
          },
          icon: const Icon(Icons.close_rounded, size: 18),
          label: const Text('清空搜索'),
        ),
      );
    }
    return QilvEmptyState(
      icon: Icons.album_rounded,
      title: '曲库中暂时没有可显示的曲目',
      message: '重新扫描音乐文件夹，或添加一个新的文件夹。',
      action: FilledButton.icon(
        onPressed: onAddFolder,
        icon: const Icon(Icons.folder_open_rounded, size: 18),
        label: const Text('添加音乐文件夹'),
      ),
    );
  }

  Widget _playlistsView(BuildContext context) {
    if (playlistId != null) return _playlistDetail(context, playlistId!);
    final playlists = library.playlists;
    final theme = Theme.of(context);
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
          sliver: SliverToBoxAdapter(
            child: QilvMobileSectionTitle(
              title: '我的歌单',
              subtitle: playlists.isEmpty
                  ? '整理你的本地曲目'
                  : '${playlists.length} 个本地歌单',
              actionLabel: '新建',
              actionIcon: Icons.add_rounded,
              onAction: onCreatePlaylist,
            ),
          ),
        ),
        if (playlists.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: QilvEmptyState(
              icon: Icons.queue_music_rounded,
              title: '还没有歌单',
              message: '新建一个歌单，把喜欢的本地曲目整理到一起。',
              action: FilledButton.icon(
                onPressed: onCreatePlaylist,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('新建歌单'),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: .78,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final playlist = playlists[index];
                return _PlaylistCard(
                  playlist: playlist,
                  colors: _playlistColors[index % _playlistColors.length],
                  onTap: () => onFilterSelected(
                    favorites: false,
                    playlistId: playlist.id,
                  ),
                );
              }, childCount: playlists.length),
            ),
          ),
        if (playlists.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              child: Text(
                '歌单只保存本地曲目的引用，不会移动或复制音乐文件。',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  height: 1.5,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _playlistDetail(BuildContext context, int id) {
    final playlist = library.playlists
        .where((item) => item.id == id)
        .firstOrNull;
    return FutureBuilder<List<LocalTrack>>(
      future: playlistRequest,
      builder: (context, snapshot) {
        final tracks = snapshot.data ?? const <LocalTrack>[];
        final loading = snapshot.connectionState != ConnectionState.done;
        final error = snapshot.hasError ? snapshot.error : null;
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        QilvMobileIconButton(
                          icon: Icons.chevron_left_rounded,
                          tooltip: '返回歌单',
                          size: 40,
                          onPressed: () => onFilterSelected(
                            favorites: false,
                            playlistId: null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _ListHeader(
                            title: playlist?.name ?? '歌单',
                            meta: loading
                                ? '正在打开歌单…'
                                : '本地歌单 · ${tracks.length} 首',
                            showPlay: tracks.isNotEmpty,
                            onPlayAll: () =>
                                _playAll(context, tracks, shuffle: false),
                            onShuffle: () =>
                                _playAll(context, tracks, shuffle: true),
                          ),
                        ),
                        if (playlist != null)
                          PopupMenuButton<String>(
                            tooltip: '歌单操作',
                            icon: const Icon(Icons.more_horiz_rounded),
                            onSelected: (value) async {
                              if (value == 'rename') {
                                await renamePlaylistAction(context, playlist);
                              } else if (value == 'delete') {
                                final deleted = await deletePlaylistAction(
                                  context,
                                  playlist,
                                );
                                if (deleted) {
                                  onFilterSelected(
                                    favorites: false,
                                    playlistId: null,
                                  );
                                }
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'rename',
                                child: Text('重命名歌单'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('删除歌单'),
                              ),
                            ],
                          ),
                      ],
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: QilvErrorBanner(
                          message: '无法打开歌单：$error',
                          onRetry: onRetryPlaylist,
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            if (loading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: QilvLoadingView(label: '正在打开歌单…'),
              )
            else if (error == null && tracks.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: QilvEmptyState(
                  icon: Icons.queue_music_rounded,
                  title: '这个歌单还是空的',
                  message: '在曲目菜单中选择「加入歌单」，歌曲会出现在这里。',
                ),
              )
            else if (error == null)
              _trackSliver(context, tracks, playlistId: id),
            const SliverToBoxAdapter(child: SizedBox(height: 20)),
          ],
        );
      },
    );
  }

  Widget _recentView(BuildContext context) {
    final tracks = library.historyTracks;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ListHeader(
                  title: '最近播放',
                  meta: tracks.isEmpty
                      ? '播放过的曲目会保存在本机'
                      : '${tracks.length} 首 · 最近播放优先',
                  showPlay: tracks.isNotEmpty,
                  onPlayAll: () => _playAll(context, tracks, shuffle: false),
                  onShuffle: () => _playAll(context, tracks, shuffle: true),
                ),
                if (tracks.isNotEmpty)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => _clearHistory(context),
                      icon: const Icon(Icons.delete_sweep_outlined, size: 17),
                      label: const Text('清空记录'),
                    ),
                  ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
        if (library.loading)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: QilvLoadingView(label: '正在读取最近播放…'),
          )
        else if (tracks.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: QilvEmptyState(
              icon: Icons.history_rounded,
              title: '还没有播放记录',
              message: '开始播放歌曲后，最近听过的曲目会出现在这里。',
            ),
          )
        else
          _trackSliver(context, tracks),
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
      ],
    );
  }

  Future<void> _clearHistory(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清空最近播放？'),
        content: const Text('只会清除播放记录，不会删除本地曲目、歌单或收藏。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await library.clearHistory();
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已清空最近播放')));
    }
  }

  Widget _favoritesView(BuildContext context) {
    final favorites = library.favorites;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ListHeader(
                  title: '我的收藏',
                  meta: '${favorites.length} 首歌曲',
                  showPlay: favorites.isNotEmpty,
                  onPlayAll: () => _playAll(context, favorites, shuffle: false),
                  onShuffle: () => _playAll(context, favorites, shuffle: true),
                ),
                if (library.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: QilvErrorBanner(
                      message: library.error!,
                      onRetry: library.load,
                    ),
                  ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
        if (library.loading)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: QilvLoadingView(label: '正在读取本地曲库…'),
          )
        else if (favorites.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: QilvEmptyState(
              icon: Icons.favorite_border_rounded,
              title: '还没有收藏歌曲',
              message: '点击曲目右侧的爱心，把喜欢的歌收进来。',
            ),
          )
        else
          _trackSliver(context, favorites),
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
      ],
    );
  }

  Widget _searchField(BuildContext context) {
    return QilvTaobaoSearchBox(
      controller: search,
      readOnly: true,
      hintText: '搜索曲名、歌手或专辑',
      onTap: () {
        FocusScope.of(context).unfocus();
        if (library.query.isNotEmpty) {
          unawaited(library.setQuery(''));
        }
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const LibrarySearchPage()),
        );
      },
    );
  }

  Widget _trackContentSliver(
    BuildContext context,
    List<LocalTrack> tracks,
    Widget empty,
  ) {
    if (library.loading) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: QilvLoadingView(label: '正在读取本地曲库…'),
      );
    }
    if (tracks.isEmpty) {
      return SliverFillRemaining(hasScrollBody: false, child: empty);
    }
    return _trackSliver(context, tracks);
  }

  Widget _trackSliver(
    BuildContext context,
    List<LocalTrack> tracks, {
    int? playlistId,
  }) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      sliver: SliverList.builder(
        itemCount: tracks.length,
        itemBuilder: (context, index) {
          final track = tracks[index];
          return TrackRow(
            track: track,
            queue: tracks,
            index: index + 1,
            onRemoveFromPlaylist: playlistId == null
                ? null
                : () async {
                    final removed = await removeTrackFromPlaylistAction(
                      context,
                      playlistId,
                      track,
                    );
                    if (removed) onRetryPlaylist();
                  },
          );
        },
      ),
    );
  }

  void _playAll(
    BuildContext context,
    List<LocalTrack> tracks, {
    required bool shuffle,
  }) {
    if (tracks.isEmpty) return;
    final player = context.read<PlayerController>();
    if (player.shuffle != shuffle) player.toggleShuffle();
    player.playTrack(tracks.first, from: tracks);
  }

  Future<void> _openActions(BuildContext context) async {
    final action = await showModalBottomSheet<_LibraryAction>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ActionTile(
                icon: Icons.folder_open_rounded,
                title: '选择音乐文件夹',
                subtitle: '通过系统文件授权添加目录，只建立索引',
                onTap: () =>
                    Navigator.pop(sheetContext, _LibraryAction.addFolder),
              ),
              _ActionTile(
                icon: library.scanning
                    ? Icons.stop_circle_outlined
                    : Icons.refresh_rounded,
                title: library.scanning ? '取消扫描' : '重新扫描曲库',
                subtitle: library.scanning ? '停止当前的索引任务' : '检查已有文件夹中的新增曲目',
                onTap: () => Navigator.pop(
                  sheetContext,
                  library.scanning
                      ? _LibraryAction.cancelScan
                      : _LibraryAction.scan,
                ),
              ),
              _ActionTile(
                icon: Icons.playlist_add_rounded,
                title: '新建歌单',
                subtitle: '整理本地曲目',
                onTap: () =>
                    Navigator.pop(sheetContext, _LibraryAction.createPlaylist),
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    switch (action) {
      case _LibraryAction.addFolder:
        onAddFolder();
      case _LibraryAction.scan:
        onScan();
      case _LibraryAction.cancelScan:
        onCancelScan();
      case _LibraryAction.createPlaylist:
        onCreatePlaylist();
      case null:
        break;
    }
  }
}

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({
    required this.playlist,
    required this.colors,
    required this.onTap,
  });

  final PlaylistInfo playlist;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return QilvMobileCard(
      padding: const EdgeInsets.all(10),
      radius: 22,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: colors,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned(
                    right: -18,
                    bottom: -18,
                    child: Container(
                      width: 78,
                      height: 78,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: .10),
                      ),
                    ),
                  ),
                  Center(
                    child: Icon(
                      Icons.queue_music_rounded,
                      color: Colors.white.withValues(alpha: .92),
                      size: 38,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            playlist.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '${playlist.trackCount} 首歌曲',
            style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.library});

  final LibraryController library;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<int>(
      valueListenable: AndroidLibraryBridge.scanProgress,
      builder: (context, found, _) {
        final status = library.scanning
            ? '正在扫描 · 已发现 $found 首'
            : library.roots.isEmpty
            ? '本地曲库'
            : '${library.roots.length} 个文件夹 · ${library.tracks.length} 首曲目';
        return Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: library.scanning
                    ? theme.colorScheme.tertiary
                    : theme.colorScheme.secondary,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                status,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ListHeader extends StatelessWidget {
  const _ListHeader({
    required this.title,
    required this.meta,
    required this.showPlay,
    required this.onPlayAll,
    required this.onShuffle,
  });

  final String title;
  final String meta;
  final bool showPlay;
  final VoidCallback onPlayAll;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                meta,
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
              ),
            ],
          ),
        ),
        if (showPlay) ...[
          QilvMobileIconButton(
            icon: Icons.shuffle_rounded,
            tooltip: '随机播放当前列表',
            size: 38,
            iconSize: 18,
            filled: true,
            onPressed: onShuffle,
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: onPlayAll,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(19),
              ),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            icon: const Icon(Icons.play_arrow_rounded, size: 19),
            label: const Text('播放'),
          ),
        ],
      ],
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({
    required this.scanning,
    required this.onAddFolder,
    required this.onScan,
  });

  final bool scanning;
  final VoidCallback onAddFolder;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 118,
            height: 118,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  theme.colorScheme.primaryContainer,
                  theme.colorScheme.primaryContainer.withValues(alpha: .45),
                ],
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.library_music_rounded,
                  size: 52,
                  color: theme.colorScheme.primary,
                ),
                Positioned(
                  right: 22,
                  top: 24,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFFF2B66D),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            '把音乐带进来',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -.5,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            '栖律会自动扫描设备的 Music 目录，也可以手动选择一个音乐文件夹；只建立本地索引，不会移动或上传你的文件。',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 13.5,
              height: 1.6,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: 230,
            child: QilvMobilePrimaryButton(
              label: scanning ? '正在扫描…' : '选择音乐文件夹',
              icon: Icons.folder_open_rounded,
              expanded: true,
              onPressed: scanning ? null : onAddFolder,
            ),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: scanning ? null : onScan,
            child: const Text('重新扫描音乐目录'),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: theme.colorScheme.primaryContainer,
        ),
        child: Icon(icon, color: theme.colorScheme.primary, size: 22),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
      onTap: onTap,
    );
  }
}

enum _LibraryAction { addFolder, scan, cancelScan, createPlaylist }
