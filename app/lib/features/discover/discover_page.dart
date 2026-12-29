import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/discovery_controller.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../theme/qilv_art.dart';
import '../online/online_common.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import '../shell/shell_navigation.dart';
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
  bool _browseRequested = false;
  bool _loadingHot = false;
  String? _hotError;
  String? _hotSource;
  List<RemoteTrack> _hotSongs = const [];
  bool _loadingRecommended = false;
  List<RemotePlaylist> _recommended = const [];
  String? _recommendedError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final online = context.watch<OnlineController>();
    if (_browseRequested || !online.online.enabled || online.sources.isEmpty) {
      return;
    }
    _browseRequested = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadBrowse();
    });
  }

  @override
  void dispose() {
    _query.dispose();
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

  Future<void> _loadBrowse() async {
    await Future.wait([_loadHotSongs(), _loadRecommended()]);
  }

  Future<void> _loadHotSongs({String? source}) async {
    if (_loadingHot) return;
    final discovery = context.read<DiscoveryController>();
    final online = context.read<OnlineController>();
    final picked =
        source ??
        _pickCapableSource(discovery, (item) => item.supportsHotSongs);
    if (picked == null) {
      if (mounted) {
        setState(() => _hotError = '当前没有支持热门歌曲的音源。');
      }
      return;
    }
    setState(() {
      _loadingHot = true;
      _hotError = null;
      _hotSource = picked;
    });
    try {
      final songs = await online.api.sourceHotSongs(
        picked,
        cookie: online.cookieFor(picked),
        limit: 8,
      );
      if (!mounted) return;
      setState(() => _hotSongs = songs);
    } on ApiException catch (exception) {
      if (mounted) setState(() => _hotError = exception.friendlyMessage);
    } catch (exception) {
      if (mounted) setState(() => _hotError = '$exception');
    } finally {
      if (mounted) setState(() => _loadingHot = false);
    }
  }

  Future<void> _loadRecommended() async {
    if (_loadingRecommended) return;
    final discovery = context.read<DiscoveryController>();
    final online = context.read<OnlineController>();
    final picked = _pickCapableSource(
      discovery,
      (item) => item.capabilities?.recommended == true,
    );
    if (picked == null) return;
    setState(() {
      _loadingRecommended = true;
      _recommendedError = null;
    });
    try {
      final items = await online.api.sourceRecommendedPlaylists(
        picked,
        limit: 8,
        cookie: online.cookieFor(picked),
      );
      if (!mounted) return;
      setState(() => _recommended = items);
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() => _recommendedError = exception.friendlyMessage);
      }
    } catch (exception) {
      if (mounted) setState(() => _recommendedError = '$exception');
    } finally {
      if (mounted) setState(() => _loadingRecommended = false);
    }
  }

  Future<void> _openRemotePlaylist(
    RemotePlaylist playlist, {
    bool album = false,
  }) async {
    final online = context.read<OnlineController>();
    final discovery = context.read<DiscoveryController>();
    final source = playlist.source.isNotEmpty
        ? playlist.source
        : (discovery.selectedSourceIds.isNotEmpty
              ? discovery.selectedSourceIds.first
              : (online.sources.isNotEmpty ? online.sources.first.id : ''));
    if (source.isEmpty) return;
    final navigator = Navigator.of(context, rootNavigator: true);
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
      navigator.pop();
      if (songs.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(album ? '这个专辑是空的' : '这个歌单是空的')));
        return;
      }
      await showRemoteCollectionSheet(
        context,
        title: playlist.name.isEmpty ? '远程歌单' : playlist.name,
        sourceId: source,
        tracks: songs,
        playlist: playlist,
        album: album,
      );
    } catch (exception) {
      if (!mounted) return;
      navigator.pop();
      final message = exception is ApiException
          ? exception.friendlyMessage
          : '$exception';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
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
            compact ? 14 : 24,
            horizontal,
            8,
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
              SizedBox(height: compact ? 12 : 18),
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
                showLinkImport: false,
                sources: eligibleSources,
                selectedSourceIds: discovery.selectedSourceIds,
                onToggleSource: discovery.toggleSource,
                compact: compact,
              ),
              const SizedBox(height: 10),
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
              SizedBox(height: compact ? 12 : 16),
              Expanded(child: _results(context, discovery, online)),
            ],
          ),
        );
      },
    );
  }

  Widget _results(
    BuildContext context,
    DiscoveryController discovery,
    OnlineController online,
  ) {
    final collectionMode = discovery.searchKind != SearchKind.song;
    final hasResults = collectionMode
        ? discovery.collectionGroups.isNotEmpty
        : discovery.groups.isNotEmpty;
    if (discovery.searching && !hasResults) {
      return const QilvLoadingView(label: '正在跨源搜索…');
    }
    if (!hasResults) {
      return _browseSection(context, discovery, online);
    }
    if (collectionMode) return _collectionResults(context, discovery);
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
    return _maybeAside(list);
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
    return _maybeAside(list);
  }

  Widget _maybeAside(Widget list) {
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

  Widget _browseSection(
    BuildContext context,
    DiscoveryController discovery,
    OnlineController online,
  ) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 620;
    final hotSourceName = _hotSource == null
        ? null
        : online.sourceById(_hotSource!)?.name;
    final chartSource =
        hotSourceName ??
        (online.sources.isNotEmpty ? online.sources.first.name : '在线音源');
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        _overview(context, chartSource, online),
        const SizedBox(height: 18),
        const QilvSectionHeading(title: '快速入口', meta: '按你的节奏继续'),
        const SizedBox(height: 9),
        _shortcuts(context, width),
        if (_loadingRecommended || _recommended.isNotEmpty) ...[
          const SizedBox(height: 20),
          QilvSectionHeading(
            title: '为你找到的歌单',
            trailing: TextButton(
              onPressed: () =>
                  ShellScope.of(context).navigate(ShellScreen.collections),
              child: const Text('浏览更多'),
            ),
          ),
          const SizedBox(height: 9),
          _recommendedPlaylists(context, compact),
        ] else if (_recommendedError != null) ...[
          const SizedBox(height: 12),
          Text(
            '推荐歌单暂时不可用：$_recommendedError',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontSize: 11),
          ),
        ],
      ],
    );
  }

  Widget _overview(
    BuildContext context,
    String chartSource,
    OnlineController online,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        final chart = _chartFeature(context, chartSource);
        final hot = _hotPanel(context, online);
        if (!wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [chart, const SizedBox(height: 10), hot],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 15, child: chart),
            const SizedBox(width: 14),
            Expanded(flex: 8, child: hot),
          ],
        );
      },
    );
  }

  Widget _chartFeature(BuildContext context, String sourceName) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 620;
    final dark = compact || theme.brightness == Brightness.dark;
    return Container(
      constraints: const BoxConstraints(minHeight: 150),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: .08)
              : theme.dividerColor,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF172333), Color(0xFF203A43), Color(0xFF315951)]
              : const [Colors.white, Color(0xFFF2F8F5), Color(0xFFE8F2ED)],
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: compact ? 8 : 20,
            top: 0,
            bottom: 0,
            child: Center(child: GrooveArt(size: compact ? 118 : 146)),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 17, compact ? 112 : 150, 17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$sourceName · 实时目录',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: dark
                        ? const Color(0xFF8BD1C0)
                        : theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '榜单与热歌',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: compact ? 18 : 20,
                    fontWeight: FontWeight.w700,
                    color: dark ? Colors.white : theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '从正在上升的旋律开始。榜单保留来源排序与更新信息。',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    color: dark
                        ? Colors.white.withValues(alpha: .72)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.tonal(
                  onPressed: () =>
                      ShellScope.of(context).navigate(ShellScreen.rankings),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    backgroundColor: dark
                        ? Colors.white.withValues(alpha: .12)
                        : theme.colorScheme.primaryContainer,
                    foregroundColor: dark
                        ? Colors.white
                        : theme.colorScheme.onPrimaryContainer,
                  ),
                  child: const Text('打开榜单'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _hotPanel(BuildContext context, OnlineController online) {
    final theme = Theme.of(context);
    final sourceName = _hotSource == null
        ? null
        : online.sourceById(_hotSource!)?.name;
    return QilvPanel(
      padding: const EdgeInsets.fromLTRB(15, 12, 11, 10),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '此刻热听',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                sourceName ?? '跨音源分组',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
              ),
              IconButton(
                tooltip: '刷新热歌',
                onPressed: online.online.enabled && !_loadingHot
                    ? () => _loadHotSongs()
                    : null,
                icon: _loadingHot
                    ? const SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 17),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 30,
                  height: 30,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          if (!online.online.enabled)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                '开启在线功能后加载当前热歌。',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
              ),
            )
          else if (_hotError != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _hotError!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10.5,
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _loadingHot ? null : () => _loadHotSongs(),
                    child: const Text('重试'),
                  ),
                ],
              ),
            )
          else if (_hotSongs.isEmpty && _loadingHot)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (_hotSongs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                '暂时没有热歌数据，可以稍后刷新。',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
              ),
            )
          else
            for (var i = 0; i < _hotSongs.length && i < 5; i++)
              InkWell(
                onTap: () => showRemoteTrackSheet(context, _hotSongs[i]),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 32),
                  decoration: BoxDecoration(
                    border: i == 0
                        ? null
                        : Border(
                            top: BorderSide(
                              color: theme.dividerColor.withValues(alpha: .55),
                            ),
                          ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text(
                          (i + 1).toString().padLeft(2, '0'),
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: i < 2
                                ? const Color(0xFFBD796E)
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          [
                            _hotSongs[i].name,
                            _hotSongs[i].artist,
                          ].where((v) => v.isNotEmpty).join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _shortcuts(BuildContext context, double width) {
    final items = <(IconData, String, String, ShellScreen)>[
      (Icons.leaderboard_outlined, '榜单与热歌', '按音源查看排序', ShellScreen.rankings),
      (Icons.album_outlined, '歌单与专辑', '浏览、播放或导入', ShellScreen.collections),
      (Icons.link_rounded, '粘贴分享链接', '先解析，再确认操作', ShellScreen.linkImport),
      (Icons.podcasts_outlined, '音源与账号', '能力、登录与状态', ShellScreen.sources),
      (Icons.lyrics_outlined, '同步歌词', '原文、翻译与罗马音', ShellScreen.lyrics),
    ];
    final cols = width >= 1050
        ? 5
        : width >= 680
        ? 3
        : 2;
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final itemWidth = (constraints.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (icon, title, subtitle, screen) in items)
              SizedBox(
                width: itemWidth,
                child: _OnlineShortcut(
                  icon: icon,
                  title: title,
                  subtitle: subtitle,
                  onTap: () => ShellScope.of(context).navigate(screen),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _recommendedPlaylists(BuildContext context, bool compact) {
    if (_loadingRecommended && _recommended.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    final items = _recommended.take(8).toList();
    if (compact) {
      return SizedBox(
        height: 186,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: 9),
          itemBuilder: (_, index) => SizedBox(
            width: 150,
            child: RemotePlaylistCard(
              playlist: items[index],
              onTap: () => _openRemotePlaylist(items[index]),
            ),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth < 600
            ? 2
            : (constraints.maxWidth < 900 ? 3 : 4);
        final cardWidth = (constraints.maxWidth - (cols - 1) * 10) / cols;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final item in items)
              SizedBox(
                width: cardWidth,
                child: RemotePlaylistCard(
                  playlist: item,
                  onTap: () => _openRemotePlaylist(item),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _OnlineShortcut extends StatelessWidget {
  const _OnlineShortcut({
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
    return Material(
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: theme.dividerColor),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 61),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 17, color: theme.colorScheme.primary),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9.5,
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
