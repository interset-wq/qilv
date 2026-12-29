import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/android_library_bridge.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../shared/mobile_ui.dart';
import '../shared/state_views.dart';
import 'track_row.dart';

typedef MobileLibraryFilterCallback = void Function({
  bool favorites,
  int? playlistId,
});

/// Mobile-first library: quick-access tiles, pill filters, and a clean track
/// list, replacing the desktop welcome/feature strip on phones.
class MobileLibraryView extends StatelessWidget {
  const MobileLibraryView({
    super.key,
    required this.library,
    required this.search,
    required this.showFavorites,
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
  final TextEditingController search;
  final bool showFavorites;
  final int? playlistId;
  final Future<List<LocalTrack>>? playlistRequest;
  final VoidCallback onScan;
  final VoidCallback onCancelScan;
  final VoidCallback onAddFolder;
  final VoidCallback onCreatePlaylist;
  final MobileLibraryFilterCallback onFilterSelected;
  final VoidCallback onRetryPlaylist;

  static const _playlistColors = [
    [Color(0xFF546A78), Color(0xFF2E3E4A)],
    [Color(0xFF7C6B84), Color(0xFF473C53)],
    [Color(0xFF6F857B), Color(0xFF354943)],
    [Color(0xFF9A8062), Color(0xFF574535)],
  ];

  @override
  Widget build(BuildContext context) {
    final tracks = showFavorites ? library.favorites : library.tracks;
    final selectedPlaylist = playlistId == null
        ? null
        : library.playlists
              .where((playlist) => playlist.id == playlistId)
              .firstOrNull;
    final filterLabels = <String>[
      '全部',
      '收藏',
      ...library.playlists.map((playlist) => playlist.name),
    ];
    var filterIndex = showFavorites ? 1 : 0;
    if (!showFavorites && playlistId != null) {
      final playlistIndex = library.playlists.indexWhere(
        (playlist) => playlist.id == playlistId,
      );
      if (playlistIndex >= 0) filterIndex = playlistIndex + 2;
    }
    final pristineEmpty =
        !library.loading &&
        playlistId == null &&
        library.roots.isEmpty &&
        library.playlists.isEmpty &&
        library.query.trim().isEmpty &&
        library.tracks.isEmpty;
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
                const SizedBox(height: 10),
                QilvElasticTabs(
                  labels: filterLabels,
                  selectedIndex: filterIndex,
                  expand: filterLabels.length <= 4,
                  height: 42,
                  onSelected: (index) {
                    if (index == 0) {
                      onFilterSelected(favorites: false, playlistId: null);
                    } else if (index == 1) {
                      onFilterSelected(favorites: true, playlistId: null);
                    } else {
                      final playlist = library.playlists[index - 2];
                      onFilterSelected(
                        favorites: false,
                        playlistId: playlist.id,
                      );
                    }
                  },
                ),
                const SizedBox(height: 10),
                _StatusLine(library: library),
                const SizedBox(height: 12),
                _QuickAccessGrid(
                  library: library,
                  onSelectAll: () =>
                      onFilterSelected(favorites: false, playlistId: null),
                  onSelectFavorites: () =>
                      onFilterSelected(favorites: true, playlistId: null),
                  onOpenPlaylists: () => _openPlaylists(context),
                  onOpenActions: () => _openActions(context),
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
                  title: _listTitle(selectedPlaylist),
                  meta: _listMeta(tracks),
                  showPlay: tracks.isNotEmpty && playlistId == null,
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
        _contentSliver(context, tracks),
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
      ],
    );
  }

  String _listTitle(PlaylistInfo? selectedPlaylist) {
    if (library.query.trim().isNotEmpty) return '搜索结果';
    if (selectedPlaylist != null) return selectedPlaylist.name;
    if (showFavorites) return '我的收藏';
    return '全部歌曲';
  }

  String _listMeta(List<LocalTrack> tracks) {
    if (library.query.trim().isNotEmpty) return '${tracks.length} 首匹配';
    if (playlistId != null) return '本地歌单 · ${tracks.length} 首';
    return '${tracks.length} 首歌曲';
  }

  Widget _searchField(BuildContext context) {
    return QilvTaobaoSearchBox(
      controller: search,
      hintText: '搜索曲名、歌手或专辑',
      onChanged: library.setQuery,
      onSubmitted: (value) => library.setQuery(value),
    );
  }

  Widget _contentSliver(BuildContext context, List<LocalTrack> tracks) {
    if (library.loading) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: QilvLoadingView(label: '正在读取本地曲库…'),
      );
    }
    if (playlistId != null) {
      final request = playlistRequest;
      if (request == null) {
        return const SliverFillRemaining(
          hasScrollBody: false,
          child: QilvLoadingView(label: '正在打开歌单…'),
        );
      }
      return SliverToBoxAdapter(
        child: FutureBuilder<List<LocalTrack>>(
          future: request,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: QilvLoadingView(label: '正在打开歌单…'),
              );
            }
            if (snapshot.hasError) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: QilvErrorBanner(
                  message: '无法打开歌单：${snapshot.error}',
                  onRetry: onRetryPlaylist,
                ),
              );
            }
            final items = snapshot.data ?? const <LocalTrack>[];
            if (items.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 26),
                child: QilvEmptyState(
                  icon: Icons.queue_music_rounded,
                  title: '这个歌单还是空的',
                  message: '在曲目菜单中选择「加入歌单」，歌曲会出现在这里。',
                ),
              );
            }
            return _trackSliver(context, items);
          },
        ),
      );
    }
    if (tracks.isEmpty) {
      final Widget empty;
      if (library.query.trim().isNotEmpty) {
        empty = QilvEmptyState(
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
      } else if (showFavorites) {
        empty = const QilvEmptyState(
          icon: Icons.favorite_border_rounded,
          title: '还没有收藏歌曲',
          message: '点击曲目右侧的爱心，把喜欢的歌收进来。',
        );
      } else {
        empty = QilvEmptyState(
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
      return SliverFillRemaining(hasScrollBody: false, child: empty);
    }
    return _trackSliver(context, tracks);
  }

  Widget _trackSliver(BuildContext context, List<LocalTrack> tracks) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      sliver: SliverList.builder(
        itemCount: tracks.length,
        itemBuilder: (context, index) =>
            TrackRow(track: tracks[index], queue: tracks, index: index + 1),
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

  Future<void> _openPlaylists(BuildContext context) async {
    final selected = await showModalBottomSheet<_PlaylistSheetResult>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '我的歌单',
                      style: Theme.of(sheetContext).textTheme.titleLarge
                          ?.copyWith(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ),
                  QilvMobileIconButton(
                    icon: Icons.add_rounded,
                    tooltip: '新建歌单',
                    filled: true,
                    size: 38,
                    onPressed: () {
                      Navigator.pop(
                        sheetContext,
                        const _PlaylistSheetResult.create(),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (library.playlists.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Text('还没有歌单，点击右上角新建。'),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: library.playlists.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 4),
                    itemBuilder: (_, index) {
                      final playlist = library.playlists[index];
                      return ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                        ),
                        leading: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            gradient: LinearGradient(
                              colors:
                                  _playlistColors[index %
                                      _playlistColors.length],
                            ),
                          ),
                          child: const Icon(
                            Icons.queue_music_rounded,
                            color: Colors.white,
                          ),
                        ),
                        title: Text(
                          playlist.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('${playlist.trackCount} 首曲目'),
                        onTap: () => Navigator.pop(
                          sheetContext,
                          _PlaylistSheetResult.playlist(playlist.id),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || selected == null) return;
    if (selected.createNew) {
      onCreatePlaylist();
    } else if (selected.playlistId != null) {
      onFilterSelected(favorites: false, playlistId: selected.playlistId);
    }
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

class _QuickAccessGrid extends StatelessWidget {
  const _QuickAccessGrid({
    required this.library,
    required this.onSelectAll,
    required this.onSelectFavorites,
    required this.onOpenPlaylists,
    required this.onOpenActions,
  });

  final LibraryController library;
  final VoidCallback onSelectAll;
  final VoidCallback onSelectFavorites;
  final VoidCallback onOpenPlaylists;
  final VoidCallback onOpenActions;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _QuickTile(
                title: '全部歌曲',
                subtitle: '${library.tracks.length} 首',
                icon: Icons.library_music_rounded,
                colors: const [Color(0xFF2E8677), Color(0xFF1F5D55)],
                onTap: onSelectAll,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _QuickTile(
                title: '我的收藏',
                subtitle: '${library.favorites.length} 首',
                icon: Icons.favorite_rounded,
                colors: const [Color(0xFFB87A66), Color(0xFF7C4C44)],
                onTap: onSelectFavorites,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _QuickTile(
                title: '歌单',
                subtitle: '${library.playlists.length} 个',
                icon: Icons.queue_music_rounded,
                colors: const [Color(0xFF5D7890), Color(0xFF3C556C)],
                onTap: onOpenPlaylists,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _QuickTile(
                title: '添加音乐',
                subtitle: '文件夹 · 扫描',
                icon: Icons.add_rounded,
                light: true,
                dark: dark,
                onTap: onOpenActions,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.colors,
    this.light = false,
    this.dark = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final List<Color>? colors;
  final bool light;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = light ? theme.colorScheme.onSurface : Colors.white;
    final sub = light
        ? theme.colorScheme.onSurfaceVariant
        : Colors.white.withValues(alpha: .72);
    return Material(
      color: Colors.transparent,
      child: Ink(
        height: 84,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: light
              ? (dark
                    ? theme.colorScheme.surfaceContainerHigh
                    : theme.colorScheme.surface)
              : null,
          gradient: light
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: colors!,
                ),
          boxShadow: light && !dark
              ? [
                  BoxShadow(
                    color: const Color(0xFF172333).withValues(alpha: .055),
                    blurRadius: 18,
                    offset: const Offset(0, 7),
                  ),
                ]
              : null,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                          color: sub,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: light
                        ? theme.colorScheme.primaryContainer
                        : Colors.white.withValues(alpha: .16),
                  ),
                  child: Icon(
                    icon,
                    size: 21,
                    color: light
                        ? theme.colorScheme.primary
                        : Colors.white.withValues(alpha: .94),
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

class _PlaylistSheetResult {
  const _PlaylistSheetResult.playlist(int this.playlistId) : createNew = false;
  const _PlaylistSheetResult.create() : playlistId = null, createNew = true;

  final int? playlistId;
  final bool createNew;
}

enum _LibraryAction { addFolder, scan, cancelScan, createPlaylist }
