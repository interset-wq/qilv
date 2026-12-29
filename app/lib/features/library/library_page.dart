import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/android_library_bridge.dart';
import '../../core/api_client.dart';
import '../../core/apple_library_bridge.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../shared/state_views.dart';
import 'library_overview.dart';
import 'track_row.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, this.playlistSelection});

  /// Optional shared selection so the sidebar playlist list can open a
  /// playlist directly in the library page.
  final ValueNotifier<int?>? playlistSelection;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _search = TextEditingController();
  bool _showFavorites = false;
  int? _playlistId;
  Future<List<LocalTrack>>? _playlistRequest;
  LibraryController? _linkedLibrary;

  @override
  void initState() {
    super.initState();
    widget.playlistSelection?.addListener(_onExternalPlaylist);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final library = context.read<LibraryController>();
    if (!identical(_linkedLibrary, library)) {
      _linkedLibrary?.removeListener(_syncExternalQuery);
      _linkedLibrary = library..addListener(_syncExternalQuery);
      _syncExternalQuery();
    }
  }

  void _syncExternalQuery() {
    final query = _linkedLibrary?.query ?? '';
    if (_search.text != query) _search.text = query;
  }

  @override
  void didUpdateWidget(covariant LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playlistSelection != widget.playlistSelection) {
      oldWidget.playlistSelection?.removeListener(_onExternalPlaylist);
      widget.playlistSelection?.addListener(_onExternalPlaylist);
    }
  }

  @override
  void dispose() {
    _linkedLibrary?.removeListener(_syncExternalQuery);
    widget.playlistSelection?.removeListener(_onExternalPlaylist);
    _search.dispose();
    super.dispose();
  }

  void _onExternalPlaylist() {
    if (!mounted) return;
    final id = widget.playlistSelection?.value;
    if (id == _playlistId) return;
    if (id == null) {
      if (_playlistId == null) return;
      setState(() {
        _playlistId = null;
        _playlistRequest = null;
      });
      return;
    }
    final library = context.read<LibraryController>();
    if (!library.playlists.any((playlist) => playlist.id == id)) return;
    setState(() {
      _showFavorites = false;
      _playlistId = id;
      _playlistRequest = context.read<ApiClient>().playlistTracks(id);
    });
  }

  void _syncPlaylistSelection(int? id) {
    final selection = widget.playlistSelection;
    if (selection != null && selection.value != id) {
      selection.value = id;
    }
  }

  void _applyFilter({bool favorites = false, int? playlistId}) {
    setState(() {
      _showFavorites = favorites;
      _playlistId = playlistId;
      _playlistRequest = playlistId == null
          ? null
          : context.read<ApiClient>().playlistTracks(playlistId);
    });
    _syncPlaylistSelection(playlistId);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<LibraryController>(
      builder: (context, library, _) {
        final width = MediaQuery.sizeOf(context).width;
        final narrow = width < 620;
        final wide = width > 900;
        final hasSidebar = width >= 900;
        final horizontal = wide ? 36.0 : (narrow ? 16.0 : 24.0);
        final topPadding = narrow ? 18.0 : 26.0;
        final contentWidth = width - (hasSidebar ? 228 : 0) - horizontal * 2;
        final tracks = _showFavorites ? library.favorites : library.tracks;
        final selectedPlaylist = _playlistId == null
            ? null
            : library.playlists
                  .where((playlist) => playlist.id == _playlistId)
                  .firstOrNull;
        final featurePlaylist =
            selectedPlaylist ?? library.playlists.firstOrNull;
        final hasTracks = library.tracks.isNotEmpty;
        final pristineEmpty =
            !library.loading &&
            _playlistId == null &&
            library.roots.isEmpty &&
            library.playlists.isEmpty &&
            library.query.trim().isEmpty &&
            library.tracks.isEmpty;
        if (pristineEmpty) {
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  horizontal,
                  topPadding,
                  horizontal,
                  0,
                ),
                sliver: SliverToBoxAdapter(
                  child: _buildHeader(context, library, narrow),
                ),
              ),
              SliverFillRemaining(
                hasScrollBody: false,
                child: _emptyState(context, library),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ],
          );
        }
        final top = <Widget>[
          _buildHeader(context, library, narrow),
          if (!narrow) ...[
            const SizedBox(height: 20),
            LibraryFeatureStrip(
              eyebrow: featurePlaylist != null ? '从歌单开始' : '为今天挑一张',
              title:
                  featurePlaylist?.name ?? (hasTracks ? '把曲库交给耳朵' : '把音乐带进来'),
              description: featurePlaylist != null
                  ? '来自你的本地歌单，共 ${featurePlaylist.trackCount} 首曲目。'
                  : hasTracks
                  ? '来自你的本地曲库，共 ${library.tracks.length} 首曲目，随时从第一首开始。'
                  : '添加一个音乐文件夹，栖律只索引你选择的文件，不会移动原文件。',
              stats: [
                ('${library.tracks.length}', '首曲目'),
                ('${library.favorites.length}', '首收藏'),
              ],
              actionLabel: featurePlaylist != null
                  ? '播放歌单'
                  : hasTracks
                  ? '播放全部'
                  : '添加文件夹',
              actionIcon: featurePlaylist != null || hasTracks
                  ? Icons.play_arrow_rounded
                  : Icons.add_rounded,
              onAction: featurePlaylist != null
                  ? () => _playPlaylist(context, featurePlaylist.id)
                  : hasTracks
                  ? () => _playAll(context, library.tracks, shuffle: false)
                  : () => _addFolder(context, library),
            ),
            const SizedBox(height: 16),
            LibraryStatsRow(
              trackCount: library.tracks.length,
              favoriteCount: library.favorites.length,
              playlistCount: library.playlists.length,
            ),
          ],
          SizedBox(height: narrow ? 14 : 18),
          if (narrow) ...[
            _searchBar(context, library),
            const SizedBox(height: 8),
            _filters(context, library),
          ] else
            Row(
              children: [
                Expanded(child: _filters(context, library)),
                const SizedBox(width: 16),
                SizedBox(width: 300, child: _searchBar(context, library)),
              ],
            ),
          const SizedBox(height: 10),
          _listActions(context, library, tracks, narrow),
          if (library.error != null)
            QilvErrorBanner(
              message: library.error!,
              margin: const EdgeInsets.only(top: 10),
              onRetry: library.load,
            ),
          const SizedBox(height: 8),
        ];

        if (!library.loading && _playlistId != null) {
          final request = _playlistRequest;
          if (request != null) {
            return FutureBuilder<List<LocalTrack>>(
              future: request,
              builder: (context, snapshot) {
                final Widget sliver;
                if (snapshot.connectionState != ConnectionState.done) {
                  sliver = const SliverFillRemaining(
                    hasScrollBody: false,
                    child: QilvLoadingView(label: '正在打开歌单…'),
                  );
                } else if (snapshot.hasError) {
                  sliver = SliverPadding(
                    padding: EdgeInsets.fromLTRB(horizontal, 8, horizontal, 12),
                    sliver: SliverToBoxAdapter(
                      child: QilvErrorBanner(
                        message: '无法打开歌单：${snapshot.error}',
                        onRetry: () => setState(() {
                          _playlistRequest = context
                              .read<ApiClient>()
                              .playlistTracks(_playlistId!);
                        }),
                      ),
                    ),
                  );
                } else {
                  final playlistTracks = snapshot.data ?? const <LocalTrack>[];
                  sliver = playlistTracks.isEmpty
                      ? const SliverFillRemaining(
                          hasScrollBody: false,
                          child: QilvEmptyState(
                            icon: Icons.queue_music_rounded,
                            title: '这个歌单还是空的',
                            message: '回到全部歌曲，在曲目菜单中选择「加入歌单」。',
                          ),
                        )
                      : _trackListSliver(
                          context,
                          playlistTracks,
                          horizontal,
                          contentWidth,
                        );
                }
                return _pageScroll(top, sliver, horizontal, topPadding);
              },
            );
          }
        }

        final Widget content;
        if (library.loading) {
          content = const SliverFillRemaining(
            hasScrollBody: false,
            child: QilvLoadingView(label: '正在读取本地曲库…'),
          );
        } else if (_playlistId != null) {
          content = const SliverFillRemaining(
            hasScrollBody: false,
            child: QilvLoadingView(label: '正在打开歌单…'),
          );
        } else if (tracks.isEmpty) {
          content = SliverFillRemaining(
            hasScrollBody: false,
            child: _emptyState(context, library),
          );
        } else {
          content = _trackListSliver(context, tracks, horizontal, contentWidth);
        }
        return _pageScroll(top, content, horizontal, topPadding);
      },
    );
  }

  Widget _pageScroll(
    List<Widget> top,
    Widget content,
    double horizontal,
    double topPadding,
  ) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(horizontal, topPadding, horizontal, 0),
          sliver: SliverList.list(children: top),
        ),
        content,
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],
    );
  }

  String _statusText(LibraryController library, int found) {
    if (library.scanning) return '正在扫描音乐文件夹… 已发现 $found 首';
    if (library.roots.isEmpty) return '添加一个音乐文件夹，开始建立自己的曲库。';
    return '${library.roots.length} 个音乐文件夹 · ${library.tracks.length} 首曲目';
  }

  Widget _buildHeader(
    BuildContext context,
    LibraryController library,
    bool narrow,
  ) {
    return ValueListenableBuilder<int>(
      valueListenable: AndroidLibraryBridge.scanProgress,
      builder: (context, found, _) {
        final subtitle = _statusText(library, found);
        return narrow
            ? _narrowHeader(context, library, subtitle)
            : _desktopHeader(context, library, subtitle);
      },
    );
  }

  Widget _narrowHeader(
    BuildContext context,
    LibraryController library,
    String subtitle,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '本地曲库',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.5,
                ),
              ),
            ),
            _scanIconButton(context, library),
            _addIconButton(context, library),
            IconButton(
              tooltip: '新建歌单',
              onPressed: () => _createPlaylist(context, library),
              icon: const Icon(Icons.playlist_add_rounded),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
        ),
      ],
    );
  }

  Widget _desktopHeader(
    BuildContext context,
    LibraryController library,
    String subtitle,
  ) {
    final canCancel =
        library.scanning && const AndroidLibraryBridge().isAndroid;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: LibraryWelcome(subtitle: subtitle, scanning: library.scanning),
        ),
        const SizedBox(width: 12),
        OutlinedButton.icon(
          onPressed: library.scanning
              ? (canCancel ? () => _cancelScan(context, library) : null)
              : () => _scan(context, library),
          icon: library.scanning
              ? (canCancel
                    ? const Icon(Icons.stop_circle_outlined, size: 18)
                    : const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ))
              : const Icon(Icons.refresh_rounded, size: 18),
          label: Text(
            library.scanning ? (canCancel ? '取消扫描' : '正在扫描') : '重新扫描',
          ),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: library.scanning
              ? null
              : () => _addFolder(context, library),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('添加文件夹'),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          tooltip: '新建歌单',
          onPressed: () => _createPlaylist(context, library),
          icon: const Icon(Icons.playlist_add_rounded),
        ),
      ],
    );
  }

  Widget _scanIconButton(BuildContext context, LibraryController library) {
    final canCancel =
        library.scanning && const AndroidLibraryBridge().isAndroid;
    return IconButton(
      tooltip: library.scanning ? (canCancel ? '取消扫描' : '正在扫描') : '扫描',
      onPressed: library.scanning
          ? (canCancel ? () => _cancelScan(context, library) : null)
          : () => _scan(context, library),
      icon: library.scanning
          ? (canCancel
                ? const Icon(Icons.stop_circle_outlined)
                : const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ))
          : const Icon(Icons.refresh_rounded),
    );
  }

  Widget _addIconButton(BuildContext context, LibraryController library) {
    return IconButton(
      tooltip: '添加文件夹',
      onPressed: library.scanning ? null : () => _addFolder(context, library),
      icon: const Icon(Icons.add_rounded),
    );
  }

  Widget _searchBar(BuildContext context, LibraryController library) {
    return TextField(
      controller: _search,
      onChanged: library.setQuery,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        isDense: true,
        hintText: '搜索曲名、歌手、专辑或文件名',
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: '清空搜索',
                onPressed: () {
                  _search.clear();
                  library.setQuery('');
                },
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
      ),
    );
  }

  Widget _filters(BuildContext context, LibraryController library) {
    final selectedPlaylist = _playlistId == null
        ? null
        : library.playlists
              .where((playlist) => playlist.id == _playlistId)
              .firstOrNull;
    final tabs = <Widget>[
      _filterTab(
        context,
        label: '全部歌曲',
        count: library.tracks.length,
        selected: !_showFavorites && _playlistId == null,
        onTap: () => _applyFilter(),
      ),
      _filterTab(
        context,
        label: '我的收藏',
        count: library.favorites.length,
        selected: _showFavorites,
        onTap: () => _applyFilter(favorites: true),
      ),
      if (library.playlists.isNotEmpty)
        PopupMenuButton<int>(
          tooltip: '打开歌单',
          onSelected: (id) => _applyFilter(playlistId: id),
          itemBuilder: (context) => [
            for (final playlist in library.playlists)
              PopupMenuItem(
                value: playlist.id,
                child: Text('${playlist.name} · ${playlist.trackCount} 首'),
              ),
          ],
          child: _filterTab(
            context,
            label: selectedPlaylist?.name ?? '歌单',
            selected: _playlistId != null,
            trailing: Icons.expand_more_rounded,
            onTap: null,
          ),
        ),
    ];
    return SizedBox(
      height: 48,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: _withGaps(tabs, 20)),
      ),
    );
  }

  Widget _filterTab(
    BuildContext context, {
    required String label,
    required bool selected,
    VoidCallback? onTap,
    int? count,
    IconData? trailing,
  }) {
    final theme = Theme.of(context);
    final color = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    final child = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 4),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    color: selected
                        ? theme.colorScheme.primary.withValues(alpha: .8)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (trailing != null) ...[
                const SizedBox(width: 2),
                Icon(trailing, size: 16, color: color),
              ],
            ],
          ),
          const SizedBox(height: 6),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 2,
            width: selected ? 26 : 0,
            decoration: BoxDecoration(
              color: theme.colorScheme.secondary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return child;
    return Semantics(
      button: true,
      selected: selected,
      label: count == null ? label : '$label，$count 首',
      onTap: onTap,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: child,
        ),
      ),
    );
  }

  List<Widget> _withGaps(List<Widget> children, double gap) {
    final result = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) result.add(SizedBox(width: gap));
      result.add(children[i]);
    }
    return result;
  }

  String _listTitle(LibraryController library, String? selectedName) {
    if (library.query.trim().isNotEmpty) return '搜索结果';
    if (selectedName != null) return selectedName;
    if (_showFavorites) return '我的收藏';
    return '全部歌曲';
  }

  Widget _listActions(
    BuildContext context,
    LibraryController library,
    List<LocalTrack> tracks,
    bool narrow,
  ) {
    final theme = Theme.of(context);
    final selectedPlaylist = _playlistId == null
        ? null
        : library.playlists
              .where((playlist) => playlist.id == _playlistId)
              .firstOrNull;
    final query = library.query.trim();
    final meta = _playlistId != null
        ? '本地歌单'
        : query.isNotEmpty
        ? '${tracks.length} 首匹配'
        : '${tracks.length} 首歌曲';
    final hasPlayable = tracks.isNotEmpty && _playlistId == null;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _listTitle(library, selectedPlaylist?.name),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: narrow ? 20 : 15,
                  fontWeight: FontWeight.w600,
                  letterSpacing: narrow ? -.5 : -.1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                meta,
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
              ),
            ],
          ),
        ),
        if (hasPlayable) ...[
          FilledButton.icon(
            onPressed: () => _playAll(context, tracks, shuffle: false),
            style: FilledButton.styleFrom(
              minimumSize: Size(0, narrow ? 42 : 38),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: const Text('播放全部'),
          ),
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: '随机播放当前列表',
            onPressed: () => _playAll(context, tracks, shuffle: true),
            icon: const Icon(Icons.shuffle_rounded, size: 18),
            style: IconButton.styleFrom(
              minimumSize: Size.square(narrow ? 42 : 38),
              padding: EdgeInsets.zero,
            ),
          ),
        ],
      ],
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

  Future<void> _playPlaylist(BuildContext context, int id) async {
    try {
      final tracks = await context.read<ApiClient>().playlistTracks(id);
      if (!context.mounted) return;
      if (tracks.isEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('这个歌单还是空的')));
        return;
      }
      _playAll(context, tracks, shuffle: false);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('无法播放歌单：$error')));
      }
    }
  }

  Widget _emptyState(BuildContext context, LibraryController library) {
    final hasRoots = library.roots.isNotEmpty;
    final searching = library.query.trim().isNotEmpty;
    final favorites = _showFavorites;
    if (searching) {
      return QilvEmptyState(
        icon: Icons.search_off_rounded,
        title: '没有找到「${library.query.trim()}」',
        message: '试试其他关键词，或清空搜索查看全部曲目。',
        action: OutlinedButton.icon(
          onPressed: () {
            _search.clear();
            library.setQuery('');
          },
          icon: const Icon(Icons.close_rounded, size: 18),
          label: const Text('清空搜索'),
        ),
      );
    }
    if (favorites) {
      return const QilvEmptyState(
        icon: Icons.favorite_border_rounded,
        title: '还没有收藏歌曲',
        message: '在曲目菜单中选择「加入收藏」，喜欢的歌会出现在这里。',
      );
    }
    if (hasRoots) {
      return const QilvEmptyState(
        icon: Icons.album_rounded,
        title: '曲库中暂时没有可显示的曲目',
        message: '重新扫描音乐文件夹，或检查文件夹里是否有受支持的音频文件。',
      );
    }
    return QilvEmptyState(
      icon: Icons.album_rounded,
      title: '先把音乐带进来',
      message: '栖律只索引你选择的文件夹，不会移动音乐文件。',
      action: FilledButton.icon(
        onPressed: library.scanning ? null : () => _addFolder(context, library),
        icon: const Icon(Icons.folder_open_rounded, size: 18),
        label: const Text('选择音乐文件夹'),
      ),
    );
  }

  Widget _trackListSliver(
    BuildContext context,
    List<LocalTrack> tracks,
    double horizontal,
    double contentWidth,
  ) {
    final compact = contentWidth < 560;
    if (compact) {
      return SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: horizontal),
        sliver: SliverList.separated(
          itemCount: tracks.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) =>
              TrackRow(track: tracks[index], queue: tracks, index: index + 1),
        ),
      );
    }
    final theme = Theme.of(context);
    final showAlbum = contentWidth >= 620;
    final border = BorderSide(color: theme.dividerColor);
    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: horizontal),
      sliver: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(top: border, left: border, right: border),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(15),
                ),
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(15),
                ),
                child: _tableHeader(context, showAlbum),
              ),
            ),
          ),
          SliverList.builder(
            itemCount: tracks.length,
            itemBuilder: (context, index) {
              final isLast = index == tracks.length - 1;
              final radius = isLast
                  ? const BorderRadius.vertical(bottom: Radius.circular(15))
                  : BorderRadius.zero;
              return Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(left: border, right: border, bottom: border),
                  borderRadius: radius,
                ),
                child: ClipRRect(
                  borderRadius: radius,
                  child: TrackRow(
                    track: tracks[index],
                    queue: tracks,
                    index: index + 1,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _tableHeader(BuildContext context, bool showAlbum) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      fontSize: 10,
      color: theme.colorScheme.onSurfaceVariant.withValues(alpha: .85),
      fontWeight: FontWeight.w500,
    );
    return Container(
      height: 37,
      padding: const EdgeInsets.symmetric(horizontal: 13),
      child: Row(
        children: [
          const SizedBox(width: 82),
          Expanded(flex: 5, child: Text('曲目', style: style)),
          if (showAlbum) Expanded(flex: 3, child: Text('专辑', style: style)),
          const SizedBox(width: 12),
          SizedBox(
            width: 42,
            child: Text('时长', textAlign: TextAlign.right, style: style),
          ),
          const SizedBox(width: 34),
          const SizedBox(width: 34),
        ],
      ),
    );
  }

  Future<void> _addFolder(
    BuildContext context,
    LibraryController library,
  ) async {
    try {
      const androidBridge = AndroidLibraryBridge();
      if (androidBridge.isAndroid) {
        final count = await library.scanWith(
          androidBridge.pickAndScanMusicDirectory,
        );
        if (count == null || !context.mounted) return;
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('已索引 $count 首曲目')));
        }
        return;
      }
      const appleBridge = AppleLibraryBridge();
      if (appleBridge.isIOS) {
        final directory = await appleBridge.importAudioFiles();
        if (directory == null || !context.mounted) return;
        final count = await library.scan(directory);
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('已导入并索引 $count 首曲目')));
        }
        return;
      }
      final directory = await FilePicker.pickDirectory(dialogTitle: '选择音乐文件夹');
      if (directory == null || !context.mounted) return;
      if (directory.scheme != 'file') {
        throw const FormatException(
          '此平台返回的目录授权暂不支持扫描；当前支持桌面路径与 Android 系统目录授权。',
        );
      }
      final count = await library.scan(directory.toFilePath());
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('已索引 $count 首曲目')));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('添加文件夹失败：$error')));
      }
    }
  }

  Future<void> _cancelScan(
    BuildContext context,
    LibraryController library,
  ) async {
    try {
      await const AndroidLibraryBridge().cancelScan();
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('取消扫描失败：$error')));
      }
    }
  }

  Future<void> _scan(BuildContext context, LibraryController library) async {
    try {
      final androidBridge = const AndroidLibraryBridge();
      final count = androidBridge.isAndroid
          ? await library.scanWith(androidBridge.scanMusicRoots)
          : await library.scan('');
      if (count == null) return;
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('扫描完成，检查了 $count 首曲目')));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('扫描失败：$error')));
      }
    }
  }

  Future<void> _createPlaylist(
    BuildContext context,
    LibraryController library,
  ) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => const _CreatePlaylistDialog(),
    );
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    try {
      await library.createPlaylist(name);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('歌单「$name」已创建')));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('创建歌单失败：$error')));
      }
    }
  }
}

class _CreatePlaylistDialog extends StatefulWidget {
  const _CreatePlaylistDialog();

  @override
  State<_CreatePlaylistDialog> createState() => _CreatePlaylistDialogState();
}

class _CreatePlaylistDialogState extends State<_CreatePlaylistDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('新建歌单'),
    content: TextField(
      controller: _name,
      autofocus: true,
      maxLength: 60,
      decoration: const InputDecoration(hintText: '例如：夜晚慢听'),
      onSubmitted: (value) => Navigator.pop(context, value),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _name.text),
        child: const Text('创建'),
      ),
    ],
  );
}
