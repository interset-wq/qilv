import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/discovery_controller.dart';
import '../../core/discovery_feed.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../online/online_common.dart';
import '../shared/mobile_ui.dart';
import '../shared/playlist_index_label.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import '../shell/shell_navigation.dart';
import 'discover_mobile.dart';
import 'discover_offline.dart';
import 'discover_results.dart';
import 'discover_search_page.dart';
import 'discover_widgets.dart';
import 'online_dialogs.dart';

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  final _query = TextEditingController();
  bool _browseRequested = false;
  String _sourceSignature = '';
  bool _loadingHot = false;
  List<MusicSource> _hotSources = const [];
  Map<String, List<RemoteTrack>> _hotBySource = {};
  Map<String, String> _hotErrors = {};
  String _hotFilter = 'all';
  String? _hotGeneralError;
  bool _loadingRecommended = false;
  List<MusicSource> _recommendedSources = const [];
  Map<String, List<RemotePlaylist>> _recommendedBySource = {};
  Map<String, String> _recommendedErrors = {};
  String _recommendedFilter = 'all';
  String? _recommendedGeneralError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final online = context.watch<OnlineController>();
    if (!online.online.enabled || online.sources.isEmpty) return;
    final signature = online.activeSourceIds.join('|');
    if (_browseRequested && signature == _sourceSignature) return;
    _browseRequested = true;
    _sourceSignature = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadBrowse();
    });
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<MusicSource> _capableSources(
    DiscoveryController discovery,
    OnlineController online,
    bool Function(MusicSource source) test,
  ) {
    final ordered = <MusicSource>[];
    final seen = <String>{};
    void add(MusicSource source) {
      if (!test(source) || !seen.add(source.id)) return;
      ordered.add(source);
    }

    for (final source in online.activeSources) {
      if (discovery.selectedSourceIds.contains(source.id)) add(source);
    }
    if (ordered.isEmpty) {
      for (final source in online.activeSources) {
        if (source.capabilities?.previewOnly != true) add(source);
      }
    }
    return ordered;
  }

  String _effectiveFilter(String filter, List<MusicSource> sources) =>
      filter != 'all' && sources.any((source) => source.id == filter)
      ? filter
      : 'all';

  String _feedSourceLabel(
    OnlineController online,
    List<MusicSource> sources,
    String filter,
  ) {
    if (filter != 'all') {
      return online.sourceById(filter)?.name ?? filter;
    }
    if (sources.length == 1) return sources.first.name;
    if (sources.length > 1) return '${sources.length} 个来源';
    return '';
  }

  String _feedErrorText(
    List<MusicSource> sources,
    Map<String, String> errors,
    String filter,
  ) {
    final parts = <String>[];
    for (final source in sources) {
      if (filter != 'all' && source.id != filter) continue;
      final error = errors[source.id];
      if (error == null || error.isEmpty) continue;
      parts.add('${source.name}：$error');
    }
    return parts.join('；');
  }

  List<String> _feedSourceOrder(List<MusicSource> sources) => [
    for (final source in sources) source.id,
  ];

  bool _hasSearchActivity(DiscoveryController discovery) =>
      discovery.searching ||
      discovery.linkParsing ||
      discovery.parsedLink != null ||
      discovery.linkError != null ||
      discovery.groups.isNotEmpty ||
      discovery.collectionGroups.isNotEmpty;

  Future<void> _loadBrowse({bool refresh = false}) async {
    await Future.wait([
      _loadHotSongs(refresh: refresh),
      _loadRecommended(refresh: refresh),
    ]);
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

  Future<void> _loadHotSongs({bool refresh = false}) async {
    if (_loadingHot) return;
    final discovery = context.read<DiscoveryController>();
    final online = context.read<OnlineController>();
    final sources = _capableSources(
      discovery,
      online,
      (item) => item.supportsHotSongs,
    );
    if (sources.isEmpty) {
      if (!mounted) return;
      setState(() {
        _loadingHot = false;
        _hotSources = const [];
        _hotBySource = {};
        _hotErrors = {};
        _hotFilter = 'all';
        _hotGeneralError = online.activeSources.isEmpty
            ? '当前没有启用的音源，请先在设置中启用音源。'
            : '当前没有支持热门歌曲的音源。';
      });
      return;
    }
    setState(() {
      _loadingHot = true;
      _hotSources = sources;
      _hotErrors = {};
      _hotGeneralError = null;
      _hotFilter = _effectiveFilter(_hotFilter, sources);
    });
    await Future.wait(
      sources.map(
        (source) => _fetchHotSource(source, online, refresh: refresh),
      ),
    );
    if (!mounted) return;
    setState(() => _loadingHot = false);
  }

  Future<void> _fetchHotSource(
    MusicSource source,
    OnlineController online, {
    bool refresh = false,
  }) async {
    String? error;
    List<RemoteTrack> songs = const [];
    try {
      songs = await online.api
          .sourceHotSongs(
            source.id,
            cookie: online.cookieFor(source.id),
            limit: 10,
            refresh: refresh,
          )
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      error = '请求超时，稍后重试';
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
    } catch (exception) {
      error = friendlyError(exception);
    }
    if (!mounted) return;
    setState(() {
      if (error != null) {
        _hotErrors[source.id] = error;
      } else {
        _hotErrors.remove(source.id);
        _hotBySource[source.id] = songs;
      }
    });
  }

  Future<void> _loadRecommended({bool refresh = false}) async {
    if (_loadingRecommended) return;
    final discovery = context.read<DiscoveryController>();
    final online = context.read<OnlineController>();
    final sources = _capableSources(
      discovery,
      online,
      (item) => item.capabilities?.recommended == true,
    );
    if (sources.isEmpty) {
      if (!mounted) return;
      setState(() {
        _loadingRecommended = false;
        _recommendedSources = const [];
        _recommendedBySource = {};
        _recommendedErrors = {};
        _recommendedFilter = 'all';
        _recommendedGeneralError = online.activeSources.isEmpty
            ? '当前没有启用的音源，请先在设置中启用音源。'
            : '当前没有支持推荐歌单的音源。';
      });
      return;
    }
    setState(() {
      _loadingRecommended = true;
      _recommendedSources = sources;
      _recommendedErrors = {};
      _recommendedGeneralError = null;
      _recommendedFilter = _effectiveFilter(_recommendedFilter, sources);
    });
    await Future.wait(
      sources.map(
        (source) => _fetchRecommendedSource(source, online, refresh: refresh),
      ),
    );
    if (!mounted) return;
    setState(() => _loadingRecommended = false);
  }

  Future<void> _fetchRecommendedSource(
    MusicSource source,
    OnlineController online, {
    bool refresh = false,
  }) async {
    String? error;
    List<RemotePlaylist> items = const [];
    try {
      items = await online.api
          .sourceRecommendedPlaylists(
            source.id,
            limit: 12,
            cookie: online.cookieFor(source.id),
            refresh: refresh,
          )
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      error = '请求超时，稍后重试';
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
    } catch (exception) {
      error = friendlyError(exception);
    }
    if (!mounted) return;
    setState(() {
      if (error != null) {
        _recommendedErrors[source.id] = error;
      } else {
        _recommendedErrors.remove(source.id);
        _recommendedBySource[source.id] = items;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<DiscoveryController, OnlineController>(
      builder: (context, discovery, online, _) {
        final width = MediaQuery.sizeOf(context).width;
        final compact = width < 620;
        final horizontal = width > 900 ? 36.0 : (compact ? 16.0 : 24.0);
        final sources = online.sources.isNotEmpty
            ? online.activeSources.where((source) => source.search).toList()
            : discovery.sources;
        final eligibleSources = sources
            .where((source) => source.supportsSearchKind(discovery.searchKind))
            .toList();
        final showOfflineHome =
            !online.online.enabled && !_hasSearchActivity(discovery);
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
                  subtitle: '跨音源搜歌，也看看各平台为你推荐的歌单与此刻热歌；所有来源信息都会保留。',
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
              if (!compact && online.online.enabled)
                DiscoverOnlineBanner(
                  enabled: true,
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
                child: showOfflineHome
                    ? DiscoverOfflineView(
                        sources: online.orderedSources,
                        compact: compact,
                        onEnable: () =>
                            showOnlineConsentDialog(context, online),
                        onManageSources: () =>
                            ShellScope.of(context)
                                .navigate(ShellScreen.sources),
                        onOpenLibrary: () =>
                            ShellScope.of(context)
                                .navigate(ShellScreen.library),
                      )
                    : compact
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
    final recommendedFilter = _effectiveFilter(
      _recommendedFilter,
      _recommendedSources,
    );
    final hotFilter = _effectiveFilter(_hotFilter, _hotSources);
    final recommendedItems = selectFeedItems(
      bySource: _recommendedBySource,
      sourceOrder: _feedSourceOrder(_recommendedSources),
      sourceFilter: recommendedFilter,
      allLimit: 8,
      sourceLimit: 12,
    );
    final hotItems = selectFeedItems(
      bySource: _hotBySource,
      sourceOrder: _feedSourceOrder(_hotSources),
      sourceFilter: hotFilter,
      allLimit: 8,
      sourceLimit: 10,
    );
    final recommendedError =
        _recommendedGeneralError ??
        _feedErrorText(
          _recommendedSources,
          _recommendedErrors,
          recommendedFilter,
        );
    final hotError =
        _hotGeneralError ?? _feedErrorText(_hotSources, _hotErrors, hotFilter);
    final recommendedLabel = _feedSourceLabel(
      online,
      _recommendedSources,
      recommendedFilter,
    );
    final hotLabel = _feedSourceLabel(online, _hotSources, hotFilter);
    final sourceNames = {
      for (final source in online.sources) source.id: source.name,
    };
    final showRecommended =
        _loadingRecommended ||
        _recommendedSources.isNotEmpty ||
        _recommendedBySource.isNotEmpty ||
        _recommendedGeneralError != null;
    if (compact) {
      return DiscoverMobileFeed(
        recommendedSources: _recommendedSources,
        recommendedFilter: recommendedFilter,
        recommendedSourceLabel: recommendedLabel,
        recommended: recommendedItems,
        recommendedLoading: _loadingRecommended,
        recommendedError: recommendedError,
        onSelectRecommendedSource: (id) =>
            setState(() => _recommendedFilter = id),
        hotSources: _hotSources,
        hotFilter: hotFilter,
        hotSourceLabel: hotLabel,
        hotSongs: hotItems,
        hotLoading: _loadingHot,
        hotError: hotError,
        hotSourceNames: sourceNames,
        onSelectHotSource: (id) => setState(() => _hotFilter = id),
        onRefresh: () => _loadBrowse(refresh: true),
        onRefreshHot: () => _loadHotSongs(refresh: true),
        onRefreshRecommended: () => _loadRecommended(refresh: true),
        onOpenPlaylist: (playlist) => openRemotePlaylist(context, playlist),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        if (showRecommended) ...[
          QilvSectionHeading(
            title: '为你推荐',
            meta: recommendedLabel.isEmpty ? '在线歌单' : recommendedLabel,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: '刷新推荐歌单',
                  onPressed: _loadingRecommended
                      ? null
                      : () => _loadRecommended(refresh: true),
                  visualDensity: VisualDensity.compact,
                  icon: _loadingRecommended
                      ? const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 18),
                ),
                TextButton(
                  onPressed: () =>
                      ShellScope.of(context).navigate(ShellScreen.collections),
                  child: const Text('分类歌单'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (_recommendedSources.length > 1) ...[
            DiscoverSourceFilter(
              sources: _recommendedSources,
              selectedSourceId: recommendedFilter,
              onSelected: (id) => setState(() => _recommendedFilter = id),
            ),
            const SizedBox(height: 9),
          ],
          _recommendedSectionDesktop(
            context,
            recommendedItems,
            recommendedError,
          ),
          const SizedBox(height: 20),
        ],
        QilvSectionHeading(
          title: '此刻热听',
          meta: hotLabel.isEmpty ? '在线音源' : hotLabel,
          trailing: IconButton(
            tooltip: '刷新热歌',
            onPressed: online.online.enabled && !_loadingHot
                ? () => _loadHotSongs(refresh: true)
                : null,
            visualDensity: VisualDensity.compact,
            icon: _loadingHot
                ? const SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 18),
          ),
        ),
        const SizedBox(height: 8),
        if (_hotSources.length > 1) ...[
          DiscoverSourceFilter(
            sources: _hotSources,
            selectedSourceId: hotFilter,
            onSelected: (id) => setState(() => _hotFilter = id),
          ),
          const SizedBox(height: 9),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: _hotPanel(
              context,
              online,
              hotItems,
              hotError,
              sourceNames,
              showSource: _hotSources.length > 1 && hotFilter == 'all',
            ),
          ),
        ),
      ],
    );
  }

  Widget _recommendedSectionDesktop(
    BuildContext context,
    List<RemotePlaylist> items,
    String error,
  ) {
    final theme = Theme.of(context);
    if (items.isEmpty) {
      if (_loadingRecommended) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        );
      }
      if (error.isNotEmpty) {
        return Row(
          children: [
            Expanded(
              child: Text(
                '推荐歌单暂时不可用：$error',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  color: theme.colorScheme.error,
                ),
              ),
            ),
            TextButton(
              onPressed: _loadingRecommended
                  ? null
                  : () => _loadRecommended(refresh: true),
              child: const Text('重试'),
            ),
          ],
        );
      }
      return Text(
        '这个来源暂时没有返回推荐歌单，可以稍后刷新或切换来源。',
        style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _recommendedPlaylists(context, items),
        if (error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '部分来源加载失败：$error',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  Widget _hotPanel(
    BuildContext context,
    OnlineController online,
    List<RemoteTrack> songs,
    String error,
    Map<String, String> sourceNames, {
    required bool showSource,
  }) {
    final theme = Theme.of(context);
    return QilvPanel(
      padding: const EdgeInsets.fromLTRB(15, 12, 11, 10),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!online.online.enabled)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                '开启在线功能后加载当前热歌。',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
              ),
            )
          else if (songs.isEmpty && error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      error,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10.5,
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _loadingHot
                        ? null
                        : () => _loadHotSongs(refresh: true),
                    child: const Text('重试'),
                  ),
                ],
              ),
            )
          else if (songs.isEmpty && _loadingHot)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (songs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                '暂时没有热歌数据，可以稍后刷新或切换来源。',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
              ),
            )
          else ...[
            for (var i = 0; i < songs.length; i++)
              InkWell(
                onTap: () => playRemoteTracks(
                  context,
                  songs,
                  startIndex: i,
                  title: '此刻热听',
                ),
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
                      PlaylistIndexLabel(
                        value: i + 1,
                        pad: true,
                        width: 32,
                        alignment: Alignment.centerLeft,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: i < 2
                              ? const Color(0xFFBD796E)
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          [
                            songs[i].name,
                            songs[i].artist,
                            if (showSource)
                              sourceNames[songs[i].source] ?? songs[i].source,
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
            if (error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '部分来源加载失败：$error',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _recommendedPlaylists(
    BuildContext context,
    List<RemotePlaylist> items,
  ) {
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
