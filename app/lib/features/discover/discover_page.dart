import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/discovery_controller.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../theme/qilv_art.dart';
import '../shared/mobile_ui.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import '../shell/shell_navigation.dart';
import 'discover_mobile.dart';
import 'discover_results.dart';
import 'discover_search_page.dart';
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
    List<MusicSource> sources,
    bool Function(MusicSource source) test,
  ) {
    for (final id in discovery.selectedSourceIds) {
      for (final source in sources) {
        if (source.id == id && test(source)) return source.id;
      }
    }
    for (final source in sources) {
      if (test(source)) return source.id;
    }
    return null;
  }

  Future<void> _loadBrowse() async {
    await Future.wait([_loadHotSongs(), _loadRecommended()]);
  }

  void _submitSearch() {
    FocusScope.of(context).unfocus();
    context.read<DiscoveryController>().search(_query.text);
  }

  void _openSearchPage() {
    FocusScope.of(context).unfocus();
    context.read<DiscoveryController>().resetSearch();
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const DiscoverSearchPage()));
  }

  Future<void> _loadHotSongs({String? source}) async {
    if (_loadingHot) return;
    final discovery = context.read<DiscoveryController>();
    final online = context.read<OnlineController>();
    final picked =
        source ??
        _pickCapableSource(
          discovery,
          online.sources,
          (item) => item.supportsHotSongs,
        );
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
      online.sources,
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
              if (!compact)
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
              SizedBox(height: compact ? 4 : 18),
              if (compact)
                QilvTaobaoSearchBox(
                  controller: _query,
                  readOnly: true,
                  hintText: '搜索歌曲，或粘贴分享链接',
                  onTap: _openSearchPage,
                )
              else
                DiscoverSearchPanel(
                  query: _query,
                  searching: discovery.searching || discovery.linkParsing,
                  onSearch: _submitSearch,
                  searchKind: discovery.searchKind,
                  onSearchKindChanged: (kind) => discovery.setSearchKind(kind),
                  recentQueries: discovery.recentQueries,
                  onPickRecent: (value) {
                    _query.text = value;
                    _submitSearch();
                  },
                  sources: eligibleSources,
                  selectedSourceIds: discovery.selectedSourceIds,
                  onToggleSource: discovery.toggleSource,
                  compact: compact,
                ),
              const SizedBox(height: 10),
              if (!compact || !online.online.enabled)
                DiscoverOnlineBanner(
                  enabled: online.online.enabled,
                  onManage: () => showSourceSettingsSheet(context),
                  onEnable: () => showOnlineConsentDialog(context, online),
                ),
              if (!compact && discovery.error != null)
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
              Expanded(
                child: compact
                    ? _browseSection(context, discovery, online)
                    : DiscoverResultsView(
                        discovery: discovery,
                        online: online,
                        onRetryLink: _submitSearch,
                        emptyBuilder: (_) =>
                            _browseSection(context, discovery, online),
                      ),
              ),
            ],
          ),
        );
      },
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
    if (compact) {
      return DiscoverMobileFeed(
        chartSource: chartSource,
        hotSongs: _hotSongs,
        hotSourceName: hotSourceName,
        hotLoading: _loadingHot,
        hotError: _hotError,
        recommended: _recommended,
        recommendedLoading: _loadingRecommended,
        recommendedError: _recommendedError,
        onRefreshHot: _loadHotSongs,
        onOpenPlaylist: (playlist) => openRemotePlaylist(context, playlist),
      );
    }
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
      (Icons.podcasts_outlined, '音源与账号', '能力、登录与状态', ShellScreen.sources),
      (Icons.lyrics_outlined, '同步歌词', '原文、翻译与罗马音', ShellScreen.lyrics),
    ];
    final cols = width >= 900
        ? 4
        : width >= 620
        ? 2
        : 1;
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
                child: OnlineShortcutCard(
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
              onTap: () => openRemotePlaylist(context, items[index]),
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
                  onTap: () => openRemotePlaylist(context, item),
                ),
              ),
          ],
        );
      },
    );
  }
}
