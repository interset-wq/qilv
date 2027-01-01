import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/music_playlist.dart';
import '../../core/online_controller.dart';
import '../../core/playback_source.dart';
import '../../core/player_controller.dart';
import '../../theme/qilv_art.dart';
import '../discover/discover_widgets.dart';
import '../online/online_common.dart';
import '../shared/cover_art.dart';
import '../shared/playlist_detail_widgets.dart';
import '../shared/playlist_locate.dart';
import '../shared/state_views.dart';
import '../shell/player_bar.dart';
import 'album_search_page.dart';
import 'track_row.dart';

class _RelatedKindExt {
  static IconData iconFor(PlaylistKind kind) => switch (kind) {
    PlaylistKind.artist => Icons.person_rounded,
    _ => Icons.search_rounded,
  };

  static String labelFor(PlaylistKind kind) => switch (kind) {
    PlaylistKind.artist => '歌手',
    _ => '歌曲',
  };

  static String barLabelFor(PlaylistKind kind) => switch (kind) {
    PlaylistKind.artist => '歌手',
    _ => '同名歌曲',
  };
}

Future<void> openArtistTracksPage(
  BuildContext context,
  LocalTrack track, {
  String? artist,
}) {
  final name = (artist ?? track.artist).trim();
  if (name.isEmpty) return Future.value();
  return _openRelatedTracksPage(
    context,
    playlist: MusicPlaylist.artist(name, seedTrack: track),
  );
}

Future<void> openAlbumTracksPage(BuildContext context, LocalTrack track) =>
    openAlbumSearchPage(context, track);

Future<void> openTitleTracksPage(BuildContext context, LocalTrack track) {
  final title = track.title.trim();
  if (title.isEmpty) return Future.value();
  return _openRelatedTracksPage(
    context,
    playlist: MusicPlaylist.songSearch(title, seedTrack: track),
  );
}

Future<void> _openRelatedTracksPage(
  BuildContext context, {
  required MusicPlaylist playlist,
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 210),
      pageBuilder: (_, _, _) => _RelatedTracksPage(playlist: playlist),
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

class _RelatedTracksPage extends StatefulWidget {
  const _RelatedTracksPage({required this.playlist});

  final MusicPlaylist playlist;

  @override
  State<_RelatedTracksPage> createState() => _RelatedTracksPageState();
}

class _RelatedTracksPageState extends State<_RelatedTracksPage> {
  static const _maxPerSource = 12;

  final _locator = PlaylistRowLocator();
  List<LocalTrack> _localTracks = const [];
  List<MusicSource> _onlineSources = const [];
  final Map<String, List<RemoteTrack>> _remoteBySource = {};
  final Map<String, String> _remoteErrors = {};
  String _sourceFilter = 'all';
  bool _loading = true;
  String? _localError;

  List<RemoteTrack> get _allRemoteTracks => [
    for (final source in _onlineSources)
      ...(_remoteBySource[source.id] ?? const []),
  ];

  List<LocalTrack> get _visibleLocalTracks =>
      _sourceFilter == 'all' || _sourceFilter == discoverLocalSourceId
      ? _localTracks
      : const [];

  List<RemoteTrack> get _visibleRemoteTracks {
    if (_sourceFilter == discoverLocalSourceId) return const [];
    return _sourceFilter == 'all'
        ? _allRemoteTracks
        : (_remoteBySource[_sourceFilter] ?? const []);
  }

  List<MusicSource> get _resultSources => [
    for (final source in _onlineSources)
      if ((_remoteBySource[source.id] ?? const []).isNotEmpty) source,
  ];

  OnlineController? _maybeOnline() {
    try {
      return context.read<OnlineController>();
    } catch (_) {
      return null;
    }
  }

  String _sourceName(String sourceId) {
    for (final source in _onlineSources) {
      if (source.id == sourceId) return source.name;
    }
    return _maybeOnline()?.sourceById(sourceId)?.name ?? sourceId;
  }

  String get _query {
    final query = widget.playlist.sourceRef.query.trim();
    return query.isNotEmpty ? query : widget.playlist.title;
  }

  LocalTrack get _seedTrack =>
      widget.playlist.seedTrack ??
      LocalTrack(
        path: '',
        title: widget.playlist.title,
        artist: widget.playlist.kind == PlaylistKind.artist ? _query : '',
        album: '',
        format: '',
        size: 0,
        duration: 0,
        favorite: false,
      );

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

  Object? _currentRowKey(PlayerController player) {
    final current = player.current;
    if (current == null) return null;
    for (var i = 0; i < _localTracks.length; i++) {
      if (samePlaybackTrack(current, _localTracks[i]) &&
          _visibleLocalTracks.isNotEmpty) {
        return 'local:$i';
      }
    }
    final remote = _visibleRemoteTracks;
    final remoteIndex = findCurrentRemoteIndex(remote, current);
    if (remoteIndex >= 0) return 'remote:$remoteIndex';
    return null;
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      if (_localTracks.isEmpty && _allRemoteTracks.isEmpty) _loading = true;
      _localError = null;
      _remoteErrors.clear();
    });
    final api = context.read<ApiClient>();
    final seed = _seedTrack;
    final query = _query;
    final online = _maybeOnline();
    var onlineSources = const <MusicSource>[];
    if (online != null && online.online.enabled) {
      final candidates = [
        for (final source in online.activeSources)
          if (source.supportsSearchKind(SearchKind.song) &&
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
          .where((track) => !track.isRemote && _matchesLocal(track))
          .toList();
    } catch (error) {
      localError = '$error';
    }

    final remoteBySource = <String, List<RemoteTrack>>{};
    final remoteErrors = <String, String>{};
    if (online != null && onlineSources.isNotEmpty) {
      try {
        final result = await online.api.searchOnline(query, [
          for (final source in onlineSources) source.id,
        ], credentials: online.nonEmptyCredentials);
        final rawGroups = result['groups'];
        if (rawGroups is List) {
          for (final raw in rawGroups.whereType<Map>()) {
            final group = Map<String, dynamic>.from(raw);
            final sourceId = '${group['source'] ?? ''}';
            final message = '${group['error'] ?? ''}'.trim();
            if (message.isNotEmpty) remoteErrors[sourceId] = message;
            final songs = group['songs'];
            if (songs is! List) continue;
            final matches = songs
                .whereType<Map>()
                .map(
                  (song) => RemoteTrack.fromJson(
                    Map<String, dynamic>.from(song),
                    fallbackSource: sourceId,
                  ),
                )
                .where(_matchesRemote)
                .take(_maxPerSource)
                .toList();
            if (matches.isNotEmpty) remoteBySource[sourceId] = matches;
          }
        }
      } on ApiException catch (error) {
        remoteErrors[''] = error.friendlyMessage;
      } catch (error) {
        remoteErrors[''] = '$error';
      }
    }
    if (!mounted) return;
    setState(() {
      _localTracks = local;
      _onlineSources = onlineSources;
      _remoteBySource
        ..clear()
        ..addAll(remoteBySource);
      _remoteErrors
        ..clear()
        ..addAll(remoteErrors);
      _sourceFilter = 'all';
      _localError = localError;
      _loading = false;
    });
  }

  String _normalize(String value) => value.trim().toLowerCase();

  bool _matchesLocal(LocalTrack track) {
    final query = _normalize(_query);
    final field = switch (widget.playlist.kind) {
      PlaylistKind.artist => track.artist,
      _ => track.title,
    };
    return query.isNotEmpty && _normalize(field).contains(query);
  }

  bool _matchesRemote(RemoteTrack track) {
    final query = _normalize(_query);
    final field = switch (widget.playlist.kind) {
      PlaylistKind.artist => track.artist,
      _ => track.name,
    };
    return query.isNotEmpty && _normalize(field).contains(query);
  }

  List<LocalTrack> get _playQueue => [
    ..._visibleLocalTracks,
    for (final song in _visibleRemoteTracks) remoteQueueTrack(song),
  ];

  void _play({required bool shuffle, int startIndex = 0}) {
    final queue = _playQueue;
    if (queue.isEmpty) return;
    final player = context.read<PlayerController>();
    final playlist = widget.playlist.copyWith(
      tracks: queue,
      trackCount: queue.length,
      loaded: true,
    );
    player.playPlaylist(playlist, shuffle: shuffle, startIndex: startIndex);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kind = widget.playlist.kind;
    final kindIcon = _RelatedKindExt.iconFor(kind);
    final barLabel = _RelatedKindExt.barLabelFor(kind);
    final seed = _seedTrack;
    final seedKey = seed.isRemote
        ? '${seed.remoteSource}:${seed.remoteId}'
        : seed.path;
    final coverUrl = trackCoverUrl(seed);
    final sourceId = seed.isRemote ? seed.remoteSource : '';
    final sourceName = sourceId.isEmpty ? '' : _sourceName(sourceId);
    final remoteTracks = _allRemoteTracks;
    final resultSources = _resultSources;
    final originLabel = sourceId.isEmpty
        ? (resultSources.isNotEmpty ? '本地曲库 · 在线音源' : '本地曲库')
        : (resultSources.length > 1
              ? '${resultSources.length} 个在线音源'
              : sourceName);
    final total = _localTracks.length + remoteTracks.length;
    final tags = <String>[
      if (total > 0) '$total 首',
      if (_localTracks.isNotEmpty) '${_localTracks.length} 首本地',
      if (remoteTracks.isNotEmpty) '${remoteTracks.length} 首在线',
      if (resultSources.length > 1) '${resultSources.length} 个音源',
    ];
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final isArtist = kind == PlaylistKind.artist;
    final artSize = isArtist ? (wide ? 56.0 : 52.0) : (wide ? 154.0 : 128.0);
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
                      _TopBar(
                        label: barLabel,
                        onBack: () => Navigator.of(context).maybePop(),
                      ),
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: RefreshIndicator(
                                onRefresh: _load,
                                child: CustomScrollView(
                                  controller: _locator.scroll,
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  slivers: [
                                    SliverToBoxAdapter(
                                      child: Padding(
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
                                              crossAxisAlignment: isArtist
                                                  ? CrossAxisAlignment.center
                                                  : CrossAxisAlignment.start,
                                              children: [
                                                if (isArtist)
                                                  QilvArtistAvatar(
                                                    name: widget.playlist.title,
                                                    size: artSize,
                                                  )
                                                else
                                                  Container(
                                                    decoration: BoxDecoration(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            24,
                                                          ),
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
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      if (!isArtist) ...[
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
                                                                MainAxisSize
                                                                    .min,
                                                            children: [
                                                              Icon(
                                                                kindIcon,
                                                                size: 14,
                                                                color: Colors
                                                                    .white
                                                                    .withValues(
                                                                      alpha: .9,
                                                                    ),
                                                              ),
                                                              const SizedBox(
                                                                width: 5,
                                                              ),
                                                              Flexible(
                                                                child: Text(
                                                                  '$barLabel · $originLabel',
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
                                                                    fontSize:
                                                                        10.5,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          height: 10,
                                                        ),
                                                      ],
                                                      Text(
                                                        widget.playlist.title,
                                                        maxLines: 3,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          color: Colors.white,
                                                          fontSize: isArtist
                                                              ? 26
                                                              : 23,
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
                                            if (!isArtist &&
                                                tags.isNotEmpty) ...[
                                              const SizedBox(height: 14),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 6,
                                                children: [
                                                  for (final tag in tags)
                                                    _HeaderTag(label: tag),
                                                ],
                                              ),
                                            ],
                                            if (widget.playlist.description
                                                .trim()
                                                .isNotEmpty) ...[
                                              const SizedBox(height: 13),
                                              Text(
                                                widget.playlist.description,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: Colors.white
                                                      .withValues(alpha: .68),
                                                  fontSize: 12.5,
                                                  height: 1.55,
                                                ),
                                              ),
                                            ],
                                            const SizedBox(height: 18),
                                            _HeaderActions(
                                              enabled: !_loading && total > 0,
                                              onPlay: () =>
                                                  _play(shuffle: false),
                                              onShuffle: () =>
                                                  _play(shuffle: true),
                                            ),
                                            const SizedBox(height: 22),
                                          ],
                                        ),
                                      ),
                                    ),
                                    SliverToBoxAdapter(
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme.surface,
                                          borderRadius:
                                              const BorderRadius.vertical(
                                                top: Radius.circular(28),
                                              ),
                                        ),
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          18,
                                          16,
                                          8,
                                        ),
                                        child: _songsHeader(context, theme),
                                      ),
                                    ),
                                    DecoratedSliver(
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.surface,
                                      ),
                                      sliver: SliverMainAxisGroup(
                                        slivers: [
                                          ..._songsSlivers(context, theme),
                                          const SliverToBoxAdapter(
                                            child: SizedBox(height: 76),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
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
                      SafeArea(top: false, child: const PlayerBar()),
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

  Widget _songsHeader(BuildContext context, ThemeData theme) {
    if (_loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: QilvLoadingView(
          label:
              '正在查找${widget.playlist.kind == PlaylistKind.search ? '同名' : _RelatedKindExt.labelFor(widget.playlist.kind)}曲目…',
        ),
      );
    }
    final resultSources = _resultSources;
    final total = _localTracks.length + _allRemoteTracks.length;
    final generalError = _remoteErrors[''] ?? '';
    final hasSourceErrors = _remoteErrors.keys.any((key) => key.isNotEmpty);
    final hasRemoteError = generalError.isNotEmpty || hasSourceErrors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '曲目',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.2,
                ),
              ),
            ),
            Text(
              '$total 首',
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
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: QilvEmptyState(
              icon: _RelatedKindExt.iconFor(widget.playlist.kind),
              title: '没有找到相关曲目',
              message: _localError != null || hasRemoteError
                  ? '部分来源暂时不可用，可以稍后重试。'
                  : null,
            ),
          ),
      ],
    );
  }

  List<Widget> _songsSlivers(BuildContext context, ThemeData theme) {
    if (_loading) return const [];
    final remote = _visibleRemoteTracks;
    final local = _visibleLocalTracks;
    return [
      if (local.isNotEmpty) ...[
        if (remote.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: _GroupLabel(label: '本地曲库 · ${local.length} 首'),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.builder(
            itemCount: local.length,
            itemBuilder: (context, i) => Column(
              key: _locator.keyFor('local:$i'),
              children: [
                if (i > 0)
                  Divider(
                    height: 1,
                    indent: 62,
                    color: theme.dividerColor.withValues(alpha: .55),
                  ),
                TrackRow(track: local[i], queue: local, index: i + 1),
              ],
            ),
          ),
        ),
      ],
      if (remote.isNotEmpty) ...[
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, local.isNotEmpty ? 14 : 0, 16, 0),
          sliver: SliverToBoxAdapter(
            child: _GroupLabel(
              label: _sourceFilter == 'all'
                  ? '在线音源 · ${remote.length} 首'
                  : '${_sourceName(_sourceFilter)} · ${remote.length} 首',
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 36),
          sliver: SliverList.builder(
            itemCount: remote.length,
            itemBuilder: (context, i) => RemoteTrackRow(
              key: _locator.keyFor('remote:$i'),
              track: remote[i],
              sourceLabel: _sourceName(remote[i].source),
              onTap: () => _play(shuffle: false, startIndex: local.length + i),
            ),
          ),
        ),
      ],
    ];
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel({required this.label});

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

class _TopBar extends StatelessWidget {
  const _TopBar({required this.label, required this.onBack});

  final String label;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
      child: Row(
        children: [
          _GlassIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: '返回',
            onTap: onBack,
          ),
          Expanded(
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .94),
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .2,
                ),
              ),
            ),
          ),
          const SizedBox(width: 42),
        ],
      ),
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  const _GlassIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: .28),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: 42,
            child: Icon(
              icon,
              size: 22,
              color: Colors.white.withValues(alpha: .94),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderTag extends StatelessWidget {
  const _HeaderTag({required this.label});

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

class _HeaderActions extends StatelessWidget {
  const _HeaderActions({
    required this.enabled,
    required this.onPlay,
    required this.onShuffle,
  });

  final bool enabled;
  final VoidCallback onPlay;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 46,
            child: FilledButton.icon(
              onPressed: enabled ? onPlay : null,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF152530),
                disabledBackgroundColor: Colors.white.withValues(alpha: .35),
                disabledForegroundColor: Colors.white.withValues(alpha: .65),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              icon: const Icon(Icons.play_arrow_rounded, size: 24),
              label: const Text(
                '播放全部',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 47,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Material(
                color: Colors.white.withValues(alpha: .16),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: enabled ? onShuffle : null,
                  child: SizedBox.square(
                    dimension: 44,
                    child: Icon(
                      Icons.shuffle_rounded,
                      size: 21,
                      color: Colors.white.withValues(
                        alpha: enabled ? .94 : .34,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '随机',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: enabled ? .76 : .38),
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
