import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/music_playlist.dart';
import '../../core/online_controller.dart';
import '../../core/playback_source.dart';
import '../../core/player_controller.dart';
import '../discover/discover_widgets.dart';
import '../online/remote_collection_page.dart';
import '../shared/cover_art.dart';
import '../shared/playlist_detail_widgets.dart';
import '../shared/playlist_header_actions.dart';
import '../shared/playlist_locate.dart';
import '../shared/state_views.dart';
import '../shell/player_bar.dart';
import 'track_row.dart';

/// Searches albums by name across enabled online sources while keeping local
/// library tracks from the same album available at the top of the page.
Future<void> openAlbumSearchPage(BuildContext context, LocalTrack seedTrack) {
  final album = seedTrack.album.trim();
  if (album.isEmpty) return Future.value();
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 210),
      pageBuilder: (_, _, _) =>
          AlbumSearchPage(seedTrack: seedTrack, album: album),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, .035),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

class AlbumSearchPage extends StatefulWidget {
  const AlbumSearchPage({
    super.key,
    required this.seedTrack,
    required this.album,
  });

  final LocalTrack seedTrack;
  final String album;

  @override
  State<AlbumSearchPage> createState() => _AlbumSearchPageState();
}

class _AlbumSearchPageState extends State<AlbumSearchPage> {
  final _locator = PlaylistRowLocator();
  List<LocalTrack> _localTracks = const [];
  List<MusicSource> _sources = const [];
  final Map<String, List<RemotePlaylist>> _albumsBySource = {};
  final Map<String, String> _errors = {};
  String _sourceFilter = 'all';
  bool _loading = true;
  String? _localError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _locator.dispose();
    super.dispose();
  }

  String get _album => widget.album.trim();
  String get _query => _album.trim();

  OnlineController? _maybeOnline() {
    try {
      return context.read<OnlineController>();
    } catch (_) {
      return null;
    }
  }

  String _sourceName(String sourceId) {
    for (final source in _sources) {
      if (source.id == sourceId) return source.name;
    }
    return _maybeOnline()?.sourceById(sourceId)?.name ?? sourceId;
  }

  List<RemotePlaylist> get _allAlbums => [
    for (final source in _sources) ...(_albumsBySource[source.id] ?? const []),
  ];

  List<LocalTrack> get _visibleLocalTracks =>
      _sourceFilter == 'all' || _sourceFilter == discoverLocalSourceId
      ? _localTracks
      : const [];

  List<RemotePlaylist> get _visibleAlbums {
    if (_sourceFilter == discoverLocalSourceId) return const [];
    return _sourceFilter == 'all'
        ? _allAlbums
        : (_albumsBySource[_sourceFilter] ?? const []);
  }

  List<MusicSource> get _resultSources => [
    for (final source in _sources)
      if ((_albumsBySource[source.id] ?? const []).isNotEmpty) source,
  ];

  String _normalize(String value) => value.trim().toLowerCase();

  Object? _currentRowKey(PlayerController player) {
    final current = player.current;
    if (current == null) return null;
    for (var i = 0; i < _localTracks.length; i++) {
      if (samePlaybackTrack(current, _localTracks[i]) &&
          _visibleLocalTracks.isNotEmpty) {
        return 'local:$i';
      }
    }
    return null;
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      if (_localTracks.isEmpty && _allAlbums.isEmpty) _loading = true;
      _localError = null;
      _errors.clear();
    });
    final api = context.read<ApiClient>();
    final online = _maybeOnline();
    final query = _query;
    final seed = widget.seedTrack;
    var onlineSources = const <MusicSource>[];
    if (online != null && online.online.enabled) {
      final candidates = [
        for (final source in online.activeSources)
          if (source.supportsSearchKind(SearchKind.album) &&
              (source.capabilities?.previewOnly != true ||
                  source.id == seed.remoteSource))
            source,
      ];
      if (seed.isRemote && seed.remoteSource.isNotEmpty) {
        candidates.sort((a, b) {
          if (a.id == seed.remoteSource) return -1;
          if (b.id == seed.remoteSource) return 1;
          return 0;
        });
      }
      onlineSources = candidates;
    }

    List<LocalTrack> local = const [];
    String? localError;
    try {
      final all = await api.tracks(query: query);
      local = all
          .where(
            (track) =>
                !track.isRemote &&
                _normalize(track.album).contains(_normalize(query)),
          )
          .toList();
    } catch (error) {
      localError = friendlyError(error);
    }

    final albumsBySource = <String, List<RemotePlaylist>>{};
    final errors = <String, String>{};
    if (online != null && onlineSources.isNotEmpty) {
      try {
        final result = await online.api.searchOnlineCollections(
          SearchKind.album,
          query,
          [for (final source in onlineSources) source.id],
          credentials: online.nonEmptyCredentials,
        );
        final rawGroups = result['groups'];
        if (rawGroups is List) {
          for (final raw in rawGroups.whereType<Map>()) {
            final group = Map<String, dynamic>.from(raw);
            final sourceId = '${group['source'] ?? ''}';
            final message = '${group['error'] ?? ''}'.trim();
            if (message.isNotEmpty) errors[sourceId] = message;
            final items = group['playlists'];
            if (items is! List) continue;
            final albums = <RemotePlaylist>[];
            for (final item in items.whereType<Map>()) {
              final map = Map<String, dynamic>.from(item);
              if ('${map['source'] ?? ''}'.trim().isEmpty) {
                map['source'] = sourceId;
              }
              final album = RemotePlaylist.fromJson(map);
              if (album.name.trim().isNotEmpty) albums.add(album);
            }
            if (albums.isNotEmpty) albumsBySource[sourceId] = albums;
          }
        }
      } on ApiException catch (error) {
        errors[''] = error.friendlyMessage;
      } catch (error) {
        errors[''] = friendlyError(error);
      }
    }
    if (!mounted) return;
    setState(() {
      _localTracks = local;
      _sources = onlineSources;
      _albumsBySource
        ..clear()
        ..addAll(albumsBySource);
      _errors
        ..clear()
        ..addAll(errors);
      _sourceFilter = 'all';
      _localError = localError;
      _loading = false;
    });
  }

  void _playLocal({required bool shuffle, int startIndex = 0}) {
    final local = _visibleLocalTracks;
    if (local.isEmpty) return;
    final playlist = MusicPlaylist(
      id: 'local-album:${_normalize(_album)}',
      title: _album,
      kind: PlaylistKind.album,
      sourceId: 'local',
      trackCount: local.length,
      tracks: local,
      seedTrack: widget.seedTrack,
      loaded: true,
    );
    context.read<PlayerController>().playPlaylist(
      playlist,
      shuffle: shuffle,
      startIndex: startIndex,
    );
  }

  void _openAlbum(RemotePlaylist album) {
    final source = album.source.trim().isNotEmpty
        ? album.source.trim()
        : (_sourceFilter != 'all' ? _sourceFilter : '');
    if (source.isEmpty) return;
    openMusicPlaylistPage(
      context,
      MusicPlaylist.fromRemotePlaylist(album, sourceId: source, album: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seed = widget.seedTrack;
    final seedKey = seed.isRemote
        ? '${seed.remoteSource}:${seed.remoteId}'
        : seed.path;
    final coverUrl = trackCoverUrl(seed);
    final albums = _allAlbums;
    final resultSources = _resultSources;
    final localTracks = _visibleLocalTracks;
    final visibleAlbums = _visibleAlbums;
    final totalLocal = localTracks.length;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final artSize = wide ? 154.0 : 128.0;
    final seedSource = seed.isRemote ? seed.remoteSource : '';
    final seedSourceName = seedSource.isEmpty
        ? '本地曲库'
        : _sourceName(seedSource);
    final tags = <String>[
      if (totalLocal > 0) '$totalLocal 首本地',
      if (albums.isNotEmpty) '${albums.length} 个在线专辑',
      if (resultSources.length > 1) '${resultSources.length} 个音源',
    ];
    final generalError = _errors[''] ?? '';
    final hasSourceErrors = _errors.keys.any((key) => key.isNotEmpty);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: theme.colorScheme.surface,
        systemNavigationBarIconBrightness: theme.brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: theme.colorScheme.surface,
        bottomNavigationBar: SafeArea(top: false, child: const PlayerBar()),
        body: Stack(
          fit: StackFit.expand,
          children: [
            PlaylistDetailBackdrop(
              seed: seedKey,
              coverUrl: coverUrl,
              source: seed.remoteSource,
            ),
            SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: Column(
                    children: [
                      PlaylistDetailTopBar(
                        label: '专辑',
                        onBack: () => Navigator.of(context).maybePop(),
                      ),
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: RefreshIndicator(
                                onRefresh: _load,
                                child: ListView(
                                  controller: _locator.scroll,
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.only(bottom: 76),
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        20,
                                        8,
                                        20,
                                        0,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                decoration: BoxDecoration(
                                                  borderRadius:
                                                      BorderRadius.circular(24),
                                                  boxShadow: [
                                                    BoxShadow(
                                                      color: Colors.black
                                                          .withValues(
                                                            alpha: .34,
                                                          ),
                                                      blurRadius: 28,
                                                      offset: const Offset(
                                                        0,
                                                        14,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                child: QilvCoverArt(
                                                  seed: seedKey,
                                                  size: artSize,
                                                  radius: 24,
                                                  coverUrl: coverUrl,
                                                  source: seed.remoteSource,
                                                ),
                                              ),
                                              const SizedBox(width: 16),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 9,
                                                            vertical: 5,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: Colors.white
                                                            .withValues(
                                                              alpha: .15,
                                                            ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              12,
                                                            ),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          Icon(
                                                            Icons
                                                                .album_outlined,
                                                            size: 14,
                                                            color: Colors.white
                                                                .withValues(
                                                                  alpha: .9,
                                                                ),
                                                          ),
                                                          const SizedBox(
                                                            width: 5,
                                                          ),
                                                          Flexible(
                                                            child: Text(
                                                              '专辑 · $seedSourceName',
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                color: Colors
                                                                    .white
                                                                    .withValues(
                                                                      alpha:
                                                                          .88,
                                                                    ),
                                                                fontSize: 10.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    const SizedBox(height: 10),
                                                    Text(
                                                      _album,
                                                      maxLines: 3,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 23,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        height: 1.18,
                                                        letterSpacing: -.5,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (tags.isNotEmpty) ...[
                                            const SizedBox(height: 14),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 6,
                                              children: [
                                                for (final tag in tags)
                                                  _AlbumHeaderTag(label: tag),
                                              ],
                                            ),
                                          ],
                                          if (totalLocal > 0) ...[
                                            const SizedBox(height: 18),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: PlaylistPlayAllButton(
                                                    count: totalLocal,
                                                    onPressed: () => _playLocal(
                                                      shuffle: false,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                PlaylistHeaderAction(
                                                  icon: Icons.shuffle_rounded,
                                                  label: '随机',
                                                  showLabel: false,
                                                  onTap: () =>
                                                      _playLocal(shuffle: true),
                                                ),
                                              ],
                                            ),
                                          ],
                                          const SizedBox(height: 4),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      height: 32,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            theme.colorScheme.surface
                                                .withValues(alpha: 0),
                                            theme.colorScheme.surface,
                                          ],
                                        ),
                                      ),
                                    ),
                                    Container(
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.surface,
                                      ),
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        14,
                                        16,
                                        36,
                                      ),
                                      child: _body(
                                        context,
                                        theme,
                                        localTracks: localTracks,
                                        albums: albums,
                                        visibleAlbums: visibleAlbums,
                                        resultSources: resultSources,
                                        generalError: generalError,
                                        hasSourceErrors: hasSourceErrors,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (localTracks.isNotEmpty)
                              Positioned(
                                right: 16,
                                bottom: 16,
                                child: PlaylistLocateButton(
                                  keyForCurrent: _currentRowKey,
                                  onLocate: _locator.locate,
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
          ],
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    ThemeData theme, {
    required List<LocalTrack> localTracks,
    required List<RemotePlaylist> albums,
    required List<RemotePlaylist> visibleAlbums,
    required List<MusicSource> resultSources,
    required String generalError,
    required bool hasSourceErrors,
  }) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: QilvLoadingView(label: '正在查找专辑…'),
      );
    }
    final total = localTracks.length + albums.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '本地曲目与在线专辑',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.2,
                ),
              ),
            ),
            Text(
              '$total 项',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        if (resultSources.isNotEmpty &&
            (_localTracks.isNotEmpty || resultSources.length > 1)) ...[
          const SizedBox(height: 8),
          DiscoverSourceFilter(
            sources: resultSources,
            selectedSourceId: _sourceFilter,
            includeLocal: _localTracks.isNotEmpty,
            onSelected: (id) => setState(() => _sourceFilter = id),
          ),
        ],
        const SizedBox(height: 8),
        if (_localError != null)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: QilvErrorBanner(message: '本地曲库暂时无法读取，请稍后再试。'),
          ),
        if (generalError.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: QilvErrorBanner(message: '在线查找暂时不可用，请稍后再试。'),
          ),
        if (hasSourceErrors)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: QilvErrorBanner(message: '部分在线音源暂时无法搜索，请稍后再试。'),
          ),
        if (total == 0)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: QilvEmptyState(
              icon: Icons.album_outlined,
              title: '没有找到相关专辑',
              message: '可以尝试校准专辑信息，或稍后重试。',
            ),
          ),
        if (localTracks.isNotEmpty) ...[
          const SizedBox(height: 4),
          _AlbumGroupLabel(label: '本地曲库 · ${localTracks.length} 首'),
          const SizedBox(height: 4),
          for (var i = 0; i < localTracks.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 62,
                color: theme.dividerColor.withValues(alpha: .55),
              ),
            TrackRow(
              key: _locator.keyFor('local:$i'),
              track: localTracks[i],
              queue: localTracks,
              index: i + 1,
            ),
          ],
        ],
        if (visibleAlbums.isNotEmpty) ...[
          if (localTracks.isNotEmpty) const SizedBox(height: 14),
          _AlbumGroupLabel(
            label: _sourceFilter == 'all'
                ? '在线专辑 · ${visibleAlbums.length} 个'
                : '${_sourceName(_sourceFilter)} · ${visibleAlbums.length} 个',
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth < 380
                  ? 2
                  : (constraints.maxWidth < 700 ? 3 : 4);
              final cardWidth = (constraints.maxWidth - (cols - 1) * 10) / cols;
              return Wrap(
                spacing: 10,
                runSpacing: 14,
                children: [
                  for (final album in visibleAlbums)
                    SizedBox(
                      width: cardWidth,
                      child: RemotePlaylistCard(
                        playlist: album,
                        onTap: () => _openAlbum(album),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class _AlbumGroupLabel extends StatelessWidget {
  const _AlbumGroupLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _AlbumHeaderTag extends StatelessWidget {
  const _AlbumHeaderTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .13),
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
