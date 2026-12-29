import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/discovery_controller.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'discover_widgets.dart';
import 'online_dialogs.dart';
import 'remote_track_sheet.dart';

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  final _query = TextEditingController();
  final _link = TextEditingController();
  bool _importingLink = false;
  String? _linkError;
  bool _loadingHot = false;
  String? _hotError;
  List<RemoteTrack> _hotSongs = const [];
  String? _hotSource;
  bool _loadingCategories = false;
  String? _categoryError;
  List<PlaylistCategory> _categories = const [];
  PlaylistCategory? _selectedCategory;
  bool _loadingPlaylists = false;
  String? _playlistError;
  List<RemotePlaylist> _playlists = const [];

  @override
  void dispose() {
    _query.dispose();
    _link.dispose();
    super.dispose();
  }

  String? _pickCapableSource(
    DiscoveryController discovery,
    bool Function(MusicSource source) test,
  ) {
    for (final id in discovery.selectedSourceIds) {
      for (final source in discovery.sources) {
        if (source.id == id && test(source)) return source.id;
      }
    }
    for (final source in discovery.sources) {
      if (test(source)) return source.id;
    }
    return null;
  }

  Future<void> _loadHotSongs({String? source}) async {
    final discovery = context.read<DiscoveryController>();
    final online = context.read<OnlineController>();
    final picked =
        source ??
        _pickCapableSource(discovery, (item) => item.supportsHotSongs);
    if (picked == null) {
      if (mounted) {
        setState(() => _hotError = '当前音源列表中没有支持热门歌曲的音源。');
      }
      return;
    }
    if (_loadingHot) return;
    setState(() {
      _loadingHot = true;
      _hotError = null;
      _hotSource = picked;
    });
    try {
      final songs = await online.api.sourceHotSongs(
        picked,
        cookie: online.cookieFor(picked),
      );
      if (!mounted) return;
      setState(() => _hotSongs = songs);
    } catch (e) {
      if (!mounted) return;
      setState(() => _hotError = e.toString());
    } finally {
      if (mounted) setState(() => _loadingHot = false);
    }
  }

  String? _pickSource(DiscoveryController discovery) {
    if (discovery.selectedSourceIds.isNotEmpty) {
      return discovery.selectedSourceIds.first;
    }
    if (discovery.sources.isNotEmpty) {
      return discovery.sources.first.id;
    }
    return null;
  }

  Future<void> _loadCategories({String? source}) async {
    final discovery = context.read<DiscoveryController>();
    final online = context.read<OnlineController>();
    final picked =
        source ??
        _pickCapableSource(discovery, (item) => item.supportsCategory);
    if (picked == null) {
      if (mounted) {
        setState(() => _categoryError = '当前音源列表中没有支持歌单分类的音源。');
      }
      return;
    }
    if (_loadingCategories) return;
    setState(() {
      _loadingCategories = true;
      _categoryError = null;
      _hotSource = picked;
    });
    try {
      final items = await online.api.sourcePlaylistCategories(
        picked,
        cookie: online.cookieFor(picked),
      );
      if (!mounted) return;
      setState(() {
        _categories = items;
        _selectedCategory = items.isNotEmpty ? items.first : null;
      });
      if (items.isNotEmpty) {
        await _loadCategoryPlaylists(category: items.first, source: picked);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _categoryError = e.toString());
    } finally {
      if (mounted) setState(() => _loadingCategories = false);
    }
  }

  Future<void> _loadCategoryPlaylists({
    PlaylistCategory? category,
    String? source,
  }) async {
    final discovery = context.read<DiscoveryController>();
    final online = context.read<OnlineController>();
    final picked = source ?? _pickSource(discovery);
    if (picked == null || _loadingPlaylists) return;
    setState(() {
      _loadingPlaylists = true;
      _playlistError = null;
      _selectedCategory = category ?? _selectedCategory;
    });
    try {
      final items = await online.api.sourceCategoryPlaylists(
        picked,
        categoryId: (category ?? _selectedCategory)?.id ?? '',
        cookie: online.cookieFor(picked),
      );
      if (!mounted) return;
      setState(() => _playlists = items);
    } catch (e) {
      if (!mounted) return;
      setState(() => _playlistError = e.toString());
    } finally {
      if (mounted) setState(() => _loadingPlaylists = false);
    }
  }

  Future<void> _saveRemotePlaylist(
    RemotePlaylist playlist,
    List<RemoteTrack> tracks, {
    bool album = false,
  }) async {
    final online = context.read<OnlineController>();
    final messenger = ScaffoldMessenger.of(context);
    final kindLabel = album ? '专辑' : '歌单';
    final name = playlist.name.trim().isEmpty
        ? '导入的$kindLabel'
        : playlist.name.trim();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('导入为本地歌单？'),
        content: Text(
          '将创建本地歌单「$name」，并把 ${tracks.length} 首曲目加入下载队列。'
          '只会下载你有权访问的内容。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('保存并下载'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await online.api.createPlaylist(name);
      await _downloadTracks(tracks);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('歌单「$name」已保存')));
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('保存歌单失败：$e')));
    }
  }

  Future<void> _downloadTracks(List<RemoteTrack> tracks) async {
    final online = context.read<OnlineController>();
    final messenger = ScaffoldMessenger.of(context);
    int ok = 0;
    int fail = 0;
    for (final track in tracks.take(50)) {
      try {
        await online.api.createDownload(
          source: track.source,
          track: track,
          quality: 'standard',
          cookie: online.cookieFor(track.source),
        );
        ok++;
      } catch (_) {
        fail++;
      }
    }
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(content: Text('已加入下载队列：$ok 首${fail > 0 ? '，失败 $fail 首' : ''}')),
    );
  }

  Future<void> _openRemotePlaylist(
    RemotePlaylist playlist, {
    bool album = false,
  }) async {
    final online = context.read<OnlineController>();
    final source = playlist.source.isNotEmpty
        ? playlist.source
        : (_pickSource(context.read<DiscoveryController>()) ?? '');
    if (source.isEmpty) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final songs = album
          ? await online.api.sourceAlbumSongs(
              source,
              playlist.id,
              cookie: online.cookieFor(source),
            )
          : await online.api.sourcePlaylistSongs(
              source,
              playlist.id,
              cookie: online.cookieFor(source),
            );
      if (!mounted) return;
      Navigator.of(context).pop();
      if (songs.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(album ? '这个专辑是空的' : '这个歌单是空的')));
        return;
      }
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.7,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          playlist.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(sheetContext).textTheme.titleMedium,
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          Navigator.of(sheetContext).pop();
                          await _saveRemotePlaylist(
                            playlist,
                            songs,
                            album: album,
                          );
                        },
                        child: const Text('保存'),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          Navigator.of(sheetContext).pop();
                          await _downloadTracks(songs);
                        },
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('下载'),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${songs.length}',
                        style: Theme.of(sheetContext).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.only(bottom: 12),
                    itemCount: songs.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, indent: 62),
                    itemBuilder: (_, index) {
                      final track = songs[index];
                      return RemoteTrackRow(
                        track: track,
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          showRemoteTrackSheet(context, track);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _importLink() async {
    final link = _link.text.trim();
    if (link.isEmpty || _importingLink) return;
    setState(() {
      _importingLink = true;
      _linkError = null;
    });
    try {
      final online = context.read<OnlineController>();
      final tracks = await online.parseSourceLink(link);
      if (!mounted) return;
      if (tracks.isEmpty) {
        setState(() => _linkError = '这个链接里没有找到可用的曲目。');
      } else if (tracks.length == 1) {
        await showRemoteTrackSheet(context, tracks.first);
      } else {
        await showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (sheetContext) => SafeArea(
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.7,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 12, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '已解析 ${tracks.length} 首曲目',
                            style: Theme.of(sheetContext).textTheme.titleMedium,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            Navigator.of(sheetContext).pop();
                            await _downloadTracks(tracks);
                          },
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: const Text('全部下载'),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.only(bottom: 12),
                      itemCount: tracks.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, indent: 62),
                      itemBuilder: (_, index) {
                        final track = tracks[index];
                        return RemoteTrackRow(
                          track: track,
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            showRemoteTrackSheet(context, track);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _linkError = e.toString());
    } finally {
      if (mounted) setState(() => _importingLink = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<DiscoveryController, OnlineController>(
      builder: (context, discovery, online, _) {
        final width = MediaQuery.sizeOf(context).width;
        final compact = width < 620;
        final horizontal = width > 900 ? 36.0 : (compact ? 16.0 : 24.0);
        final sources = online.sources.isNotEmpty
            ? online.sources.where((source) => source.search).toList()
            : discovery.sources;
        final eligibleSources = sources
            .where((source) => source.supportsSearchKind(discovery.searchKind))
            .toList();
        return Padding(
          padding: EdgeInsets.fromLTRB(
            horizontal,
            compact ? 18 : 26,
            horizontal,
            12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (compact)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '去别处听听。',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.5,
                        ),
                      ),
                    ),
                    IconButton.outlined(
                      tooltip: '音源设置',
                      onPressed: () => showSourceSettingsSheet(context),
                      icon: const Icon(Icons.cloud_outlined, size: 20),
                    ),
                  ],
                )
              else
                QilvPageHeader(
                  eyebrow: '走出熟悉的旋律',
                  title: '去别处听听。',
                  subtitle: '跨音源搜歌，也看看此刻正在发生什么。搜索结果会保留来源信息与能力说明。',
                  trailing: OutlinedButton.icon(
                    onPressed: () => showSourceSettingsSheet(context),
                    icon: const Icon(Icons.cloud_outlined, size: 18),
                    label: const Text('音源设置'),
                  ),
                ),
              SizedBox(height: compact ? 14 : 20),
              DiscoverSearchPanel(
                query: _query,
                searching: discovery.searching,
                onSearch: () => discovery.search(_query.text),
                searchKind: discovery.searchKind,
                onSearchKindChanged: (kind) => discovery.setSearchKind(kind),
                recentQueries: discovery.recentQueries,
                onPickRecent: (value) {
                  _query.text = value;
                  discovery.search(value);
                },
                link: _link,
                importingLink: _importingLink,
                linkError: _linkError,
                onImportLink: _importLink,
                sources: eligibleSources,
                selectedSourceIds: discovery.selectedSourceIds,
                onToggleSource: discovery.toggleSource,
                compact: compact,
              ),
              const SizedBox(height: 12),
              DiscoverOnlineBanner(
                enabled: online.online.enabled,
                onManage: () => showSourceSettingsSheet(context),
                onEnable: () => showOnlineConsentDialog(context, online),
              ),
              if (discovery.error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: QilvErrorBanner(
                    message: discovery.error!,
                    onRetry: discovery.load,
                  ),
                ),
              if (online.error != null && !online.online.enabled)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: QilvErrorBanner(message: online.error!),
                ),
              SizedBox(height: compact ? 14 : 18),
              Expanded(child: _results(context, discovery)),
            ],
          ),
        );
      },
    );
  }

  Widget _browseSection(BuildContext context, DiscoveryController discovery) {
    final theme = Theme.of(context);
    final sourceName =
        _hotSource ??
        (discovery.selectedSourceIds.isNotEmpty
            ? discovery.selectedSourceIds.first
            : null);
    return ListView(
      children: [
        QilvSectionHeading(
          title: '热门歌曲与榜单',
          meta: sourceName == null ? null : '当前音源：$sourceName',
          trailing: TextButton.icon(
            onPressed: _loadingHot ? null : () => _loadHotSongs(),
            icon: _loadingHot
                ? const SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 17),
            label: Text(_hotSongs.isEmpty ? '加载' : '刷新'),
          ),
        ),
        const SizedBox(height: 6),
        if (_hotError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: QilvErrorBanner(message: _hotError!, onRetry: _loadHotSongs),
          ),
        if (_loadingHot && _hotSongs.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: QilvLoadingView(label: '正在加载热门歌曲…'),
          )
        else if (_hotSongs.isEmpty && _hotError == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: QilvEmptyState(
              icon: Icons.local_fire_department_outlined,
              title: '还没有加载热门歌曲',
              message: '选择音源后加载热门歌曲，或直接在上方搜索。',
              action: OutlinedButton.icon(
                onPressed: _loadHotSongs,
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('加载热门歌曲'),
              ),
            ),
          )
        else if (_hotSongs.isNotEmpty)
          QilvPanel(
            padding: EdgeInsets.zero,
            radius: 15,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Column(
                children: [
                  for (var i = 0; i < _hotSongs.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    RemoteTrackRow(
                      track: _hotSongs[i],
                      onTap: () => showRemoteTrackSheet(context, _hotSongs[i]),
                    ),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 22),
        QilvSectionHeading(
          title: '歌单与分类',
          trailing: TextButton.icon(
            onPressed: _loadingCategories ? null : () => _loadCategories(),
            icon: _loadingCategories
                ? const SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.grid_view_rounded, size: 17),
            label: Text(_categories.isEmpty ? '加载' : '刷新'),
          ),
        ),
        const SizedBox(height: 6),
        if (_categoryError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: QilvErrorBanner(
              message: _categoryError!,
              onRetry: _loadCategories,
            ),
          ),
        if (_categories.isNotEmpty) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < _categories.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(_categories[i].name),
                    selected: _selectedCategory?.id == _categories[i].id,
                    onSelected: (_) =>
                        _loadCategoryPlaylists(category: _categories[i]),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (_playlistError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: QilvErrorBanner(
              message: _playlistError!,
              onRetry: _loadCategoryPlaylists,
            ),
          ),
        if (_loadingPlaylists)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: QilvLoadingView(label: '正在加载歌单…'),
          )
        else if (_playlists.isNotEmpty)
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth < 460
                  ? 2
                  : (constraints.maxWidth < 800 ? 3 : 4);
              final cardWidth = (constraints.maxWidth - (cols - 1) * 10) / cols;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final playlist in _playlists.take(20))
                    SizedBox(
                      width: cardWidth,
                      child: RemotePlaylistCard(
                        playlist: playlist,
                        onTap: () => _openRemotePlaylist(playlist),
                      ),
                    ),
                ],
              );
            },
          )
        else if (_categories.isNotEmpty && !_loadingCategories)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text('这个分类下暂时没有歌单。', style: theme.textTheme.bodySmall),
          ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _results(BuildContext context, DiscoveryController discovery) {
    final collectionMode = discovery.searchKind != SearchKind.song;
    final hasResults = collectionMode
        ? discovery.collectionGroups.isNotEmpty
        : discovery.groups.isNotEmpty;
    if (discovery.searching && !hasResults) {
      return const QilvLoadingView(label: '正在跨源搜索…');
    }
    if (!hasResults) {
      return _browseSection(context, discovery);
    }
    if (collectionMode) {
      return _collectionResults(context, discovery);
    }
    final list = ListView(
      children: [
        QilvSectionHeading(
          title: '为你找到的旋律',
          meta: '${discovery.groups.length} 个来源',
        ),
        const SizedBox(height: 10),
        for (final group in discovery.groups)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _resultGroup(context, group),
          ),
        const SizedBox(height: 12),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 980) return list;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: list),
            const SizedBox(width: 20),
            const SizedBox(width: 245, child: DiscoverResultAside()),
          ],
        );
      },
    );
  }

  Widget _collectionResults(
    BuildContext context,
    DiscoveryController discovery,
  ) {
    final album = discovery.searchKind == SearchKind.album;
    final list = ListView(
      children: [
        QilvSectionHeading(
          title: album ? '为你找到的专辑' : '为你找到的歌单',
          meta: '${discovery.collectionGroups.length} 个来源',
        ),
        const SizedBox(height: 10),
        for (final group in discovery.collectionGroups)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _collectionGroup(context, group, album: album),
          ),
        const SizedBox(height: 12),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 980) return list;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: list),
            const SizedBox(width: 20),
            const SizedBox(width: 245, child: DiscoverResultAside()),
          ],
        );
      },
    );
  }

  Widget _collectionGroup(
    BuildContext context,
    SourceCollectionResults group, {
    required bool album,
  }) {
    final theme = Theme.of(context);
    return QilvPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      radius: 15,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SourceMark(label: group.name),
              const SizedBox(width: 9),
              Text(
                group.name,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  group.error.isNotEmpty
                      ? group.error
                      : group.skipped
                      ? (group.skipReason.isNotEmpty
                            ? group.skipReason
                            : '该音源不支持此搜索类型')
                      : '${group.playlists.length} 个${album ? '专辑' : '歌单'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    color: group.error.isNotEmpty
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          if (!group.skipped && group.error.isEmpty && group.playlists.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('这个音源没有匹配结果', style: theme.textTheme.bodySmall),
            ),
          if (group.playlists.isNotEmpty) ...[
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth < 380
                    ? 2
                    : (constraints.maxWidth < 700 ? 3 : 4);
                final cardWidth =
                    (constraints.maxWidth - (cols - 1) * 10) / cols;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final playlist in group.playlists.take(24))
                      SizedBox(
                        width: cardWidth,
                        child: RemotePlaylistCard(
                          playlist: playlist,
                          onTap: () =>
                              _openRemotePlaylist(playlist, album: album),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _resultGroup(BuildContext context, SourceResults group) {
    final theme = Theme.of(context);
    return QilvPanel(
      padding: EdgeInsets.zero,
      radius: 15,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  SourceMark(label: group.name),
                  const SizedBox(width: 9),
                  Text(
                    group.name,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      group.error.isNotEmpty
                          ? group.error
                          : '${group.tracks.length} 首',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10.5,
                        color: group.error.isNotEmpty
                            ? theme.colorScheme.error
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (group.tracks.isEmpty && group.error.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('这个音源没有匹配结果'),
                ),
              ),
            if (group.tracks.isNotEmpty) ...[
              const Divider(height: 1),
              for (var i = 0; i < group.tracks.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                RemoteTrackRow(
                  track: group.tracks[i],
                  onTap: () => showRemoteTrackSheet(context, group.tracks[i]),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
