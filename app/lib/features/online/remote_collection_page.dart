import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/description_text.dart';
import '../../core/models.dart';
import '../../core/music_playlist.dart';
import '../../core/online_controller.dart';
import '../../core/playback_source.dart';
import '../../core/player_controller.dart';
import '../discover/discover_widgets.dart';
import '../shared/cover_art.dart';
import '../shared/expandable_description.dart';
import '../shared/playlist_detail_widgets.dart';
import '../shared/playlist_header_actions.dart';
import '../shared/playlist_index_label.dart';
import '../shared/playlist_locate.dart';
import '../shared/source_logo.dart';
import '../shared/state_views.dart';
import '../shell/player_bar.dart';
import 'collection_batch_page.dart';
import 'collection_format.dart';
import 'online_common.dart';

/// Opens a full-screen playlist detail page for local or remote collections.
Future<void> openMusicPlaylistPage(
  BuildContext context,
  MusicPlaylist playlist, {
  List<RemoteTrack>? initialTracks,
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 210),
      pageBuilder: (_, _, _) => RemoteCollectionPage(
        playlist: playlist,
        initialTracks: initialTracks,
      ),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        final offset = Tween<Offset>(
          begin: const Offset(0, .035),
          end: Offset.zero,
        ).animate(curved);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(position: offset, child: child),
        );
      },
    ),
  );
}

/// Opens a provider chart in the same full-screen detail page as playlists.
Future<void> openRemoteTopList(
  BuildContext context,
  RemoteTopList topList, {
  String? sourceId,
}) {
  final preferred = sourceId?.trim() ?? '';
  final source = preferred.isNotEmpty ? preferred : topList.source;
  if (source.isEmpty) return Future.value();
  return openMusicPlaylistPage(
    context,
    MusicPlaylist.fromTopList(topList, sourceId: source),
  );
}

/// Full-screen playlist/album/chart detail with an immersive blurred cover
/// header, floating top bar, primary actions, and a clean track surface.
class RemoteCollectionPage extends StatefulWidget {
  const RemoteCollectionPage({
    super.key,
    required this.playlist,
    this.initialTracks,
  });

  final MusicPlaylist playlist;
  final List<RemoteTrack>? initialTracks;

  @override
  State<RemoteCollectionPage> createState() => _RemoteCollectionPageState();
}

class _RemoteCollectionPageState extends State<RemoteCollectionPage> {
  final _locator = PlaylistRowLocator();
  late List<RemoteTrack> _songs;
  String _filterQuery = '';
  late bool _loading;
  String? _error;

  @override
  void initState() {
    super.initState();
    _songs = widget.initialTracks ?? const [];
    _loading = widget.initialTracks == null;
    if (_loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  @override
  void dispose() {
    _locator.dispose();
    super.dispose();
  }

  int? _currentIndex(PlayerController player) {
    final index = findCurrentRemoteIndex(_songs, player.current);
    return index < 0 ? null : index;
  }

  Future<void> _load({bool refresh = false}) async {
    final playlist = widget.playlist;
    final ref = playlist.sourceRef;
    final collectionId = ref.collectionId.trim();
    final sourceId = ref.sourceId.trim();
    if (collectionId.isEmpty || sourceId.isEmpty) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = widget.initialTracks == null
            ? '无法读取${playlist.kind.label}内容'
            : null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final online = context.read<OnlineController>();
    try {
      final cookie = online.cookieFor(sourceId);
      final songs = playlist.kind == PlaylistKind.chart
          ? await online.api.sourceTopListSongs(
              sourceId,
              collectionId,
              cookie: cookie,
              refresh: refresh,
            )
          : playlist.kind == PlaylistKind.album || ref.album
          ? await online.api.sourceAlbumSongs(
              sourceId,
              collectionId,
              cookie: cookie,
              refresh: refresh,
            )
          : await online.api.sourcePlaylistSongs(
              sourceId,
              collectionId,
              cookie: cookie,
              refresh: refresh,
            );
      if (!mounted) return;
      setState(() {
        _songs = songs;
        _loading = false;
      });
    } on ApiException catch (exception) {
      if (!mounted) return;
      setState(() {
        _error = exception.friendlyMessage;
        _loading = false;
      });
    } catch (exception) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(exception);
        _loading = false;
      });
    }
  }

  Future<void> _refresh() async {
    if (!widget.playlist.sourceRef.hasCollection) return;
    await _load(refresh: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final playlist = widget.playlist;
    final online = context.watch<OnlineController>();
    final sourceId = playlist.sourceId;
    final source = online.sourceById(sourceId);
    final sourceName = source?.name ?? (sourceId.isEmpty ? '在线音源' : sourceId);
    final ranking = playlist.kind == PlaylistKind.chart;
    final isAlbum = playlist.kind == PlaylistKind.album;
    final label = ranking ? '榜单' : (isAlbum ? '专辑' : '歌单');
    final title = playlist.title.trim().isEmpty
        ? (ranking ? '未命名榜单' : (isAlbum ? '未命名专辑' : '未命名歌单'))
        : playlist.title.trim();
    final creator = playlist.creator.trim();
    final description = cleanProviderDescription(playlist.description).trim();
    final seed = playlist.sourceRef.collectionId.isNotEmpty
        ? playlist.sourceRef.collectionId
        : (playlist.id.isNotEmpty ? playlist.id : title);
    final coverUrl = playlist.coverUrl;
    final coverSource = sourceId;
    final playCount = playlist.playCount;
    final updateFrequency = playlist.updateFrequency.trim();
    final duration = _durationLabel(_songs);
    final tags = <String>[
      if (ranking && updateFrequency.isNotEmpty) updateFrequency,
      if (duration.isNotEmpty) duration,
      if (playCount > 0) '播放 ${formatCompactCount(playCount)}',
    ];
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final artSize = wide ? 154.0 : 128.0;
    final visibleSongs = <(int, RemoteTrack)>[
      for (var i = 0; i < _songs.length; i++)
        if (playlistTrackMatches(
          title: _songs[i].name,
          artist: _songs[i].artist,
          album: _songs[i].album,
          query: _filterQuery,
        ))
          (i, _songs[i]),
    ];
    final showStatusCard =
        _loading || _error != null || _songs.isEmpty || visibleSongs.isEmpty;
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
              seed: seed,
              coverUrl: coverUrl,
              source: coverSource,
            ),
            SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: Column(
                    children: [
                      PlaylistDetailTopBar(
                        label: label,
                        onBack: () => Navigator.of(context).maybePop(),
                        searchHint: _songs.isEmpty ? null : '在歌单中搜索歌曲、歌手或专辑',
                        onSearchChanged: (value) =>
                            setState(() => _filterQuery = value),
                      ),
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: RefreshIndicator(
                                onRefresh: _refresh,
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
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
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
                                                    seed: seed,
                                                    size: artSize,
                                                    radius: 24,
                                                    coverUrl: coverUrl,
                                                    source: coverSource,
                                                  ),
                                                ),
                                                const SizedBox(width: 16),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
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
                                                            QilvSourceLogo(
                                                              source:
                                                                  coverSource,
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
                                                                '$sourceName · $label',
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
                                                      Text(
                                                        title,
                                                        maxLines: 3,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 23,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          height: 1.18,
                                                          letterSpacing: -.5,
                                                        ),
                                                      ),
                                                      if (creator
                                                          .isNotEmpty) ...[
                                                        const SizedBox(
                                                          height: 7,
                                                        ),
                                                        Text(
                                                          creator,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            color: Colors.white
                                                                .withValues(
                                                                  alpha: .74,
                                                                ),
                                                            fontSize: 12.5,
                                                            fontWeight:
                                                                FontWeight.w500,
                                                          ),
                                                        ),
                                                      ],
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
                                                    PlaylistHeaderTag(
                                                      label: tag,
                                                    ),
                                                ],
                                              ),
                                            ],
                                            if (description.isNotEmpty) ...[
                                              const SizedBox(height: 13),
                                              ExpandableDescription(
                                                text: description,
                                                style: TextStyle(
                                                  color: Colors.white
                                                      .withValues(alpha: .88),
                                                  fontSize: 12.5,
                                                  height: 1.55,
                                                ),
                                                expandedBackgroundColor: Colors
                                                    .black
                                                    .withValues(alpha: .62),
                                              ),
                                            ],
                                            const SizedBox(height: 18),
                                            _HeaderActions(
                                              songs: _songs,
                                              loading: _loading,
                                              playlist: playlist,
                                            ),
                                            const SizedBox(height: 22),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (showStatusCard)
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
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              if (_loading)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 32,
                                                      ),
                                                  child: QilvLoadingView(
                                                    label: ranking
                                                        ? '正在读取榜单曲目…'
                                                        : '正在读取歌单曲目…',
                                                  ),
                                                )
                                              else if (_error != null)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 10,
                                                      ),
                                                  child: QilvErrorBanner(
                                                    message: _error!,
                                                    onRetry: _load,
                                                  ),
                                                )
                                              else if (_songs.isEmpty)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 28,
                                                      ),
                                                  child: QilvEmptyState(
                                                    icon:
                                                        Icons.music_off_rounded,
                                                    title: ranking
                                                        ? '这个榜单暂时没有曲目'
                                                        : '这个歌单没有可显示的曲目',
                                                  ),
                                                )
                                              else if (visibleSongs.isEmpty)
                                                const Padding(
                                                  padding: EdgeInsets.symmetric(
                                                    vertical: 28,
                                                  ),
                                                  child: QilvEmptyState(
                                                    icon: Icons
                                                        .search_off_rounded,
                                                    title: '没有匹配的歌曲',
                                                    message: '换个关键词试试，或清空歌单搜索。',
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    DecoratedSliver(
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.surface,
                                        borderRadius: showStatusCard
                                            ? null
                                            : const BorderRadius.vertical(
                                                top: Radius.circular(28),
                                              ),
                                      ),
                                      sliver: SliverMainAxisGroup(
                                        slivers: [
                                          if (!_loading &&
                                              _error == null &&
                                              _songs.isNotEmpty &&
                                              visibleSongs.isNotEmpty)
                                            SliverPadding(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                    16,
                                                    0,
                                                    16,
                                                    36,
                                                  ),
                                              sliver: SliverList.builder(
                                                itemCount: visibleSongs.length,
                                                itemBuilder: (context, v) {
                                                  final entry = visibleSongs[v];
                                                  final index = entry.$1;
                                                  final song = entry.$2;
                                                  return Column(
                                                    key: _locator.keyFor(index),
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .stretch,
                                                    children: [
                                                      if (v > 0)
                                                        Divider(
                                                          height: 1,
                                                          indent: 62,
                                                          color: theme
                                                              .dividerColor
                                                              .withValues(
                                                                alpha: .55,
                                                              ),
                                                        ),
                                                      if (ranking)
                                                        Row(
                                                          children: [
                                                            PlaylistIndexLabel(
                                                              value: index + 1,
                                                              width: 36,
                                                              style: theme.textTheme.titleMedium?.copyWith(
                                                                fontSize: 14,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w800,
                                                                color:
                                                                    index == 0
                                                                    ? theme
                                                                          .colorScheme
                                                                          .primary
                                                                    : (index < 3
                                                                          ? const Color(
                                                                              0xFFC97E62,
                                                                            )
                                                                          : theme.colorScheme.onSurfaceVariant.withValues(
                                                                              alpha: .68,
                                                                            )),
                                                              ),
                                                            ),
                                                            Expanded(
                                                              child: RemoteTrackRow(
                                                                track: song,
                                                                onTap: () =>
                                                                    playRemoteTracks(
                                                                      context,
                                                                      _songs,
                                                                      startIndex:
                                                                          index,
                                                                      title:
                                                                          title,
                                                                      sourceId:
                                                                          sourceId,
                                                                      kind: playlist
                                                                          .kind,
                                                                    ),
                                                              ),
                                                            ),
                                                          ],
                                                        )
                                                      else
                                                        RemoteTrackRow(
                                                          track: song,
                                                          onTap: () =>
                                                              playRemoteTracks(
                                                                context,
                                                                _songs,
                                                                startIndex:
                                                                    index,
                                                                title: title,
                                                                sourceId:
                                                                    sourceId,
                                                                kind: playlist
                                                                    .kind,
                                                              ),
                                                        ),
                                                    ],
                                                  );
                                                },
                                              ),
                                            ),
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
                                keyForCurrent: (player) {
                                  final index = _currentIndex(player);
                                  if (index == null) return null;
                                  return visibleSongs.any(
                                        (entry) => entry.$1 == index,
                                      )
                                      ? index
                                      : null;
                                },
                                onLocate: (key) {
                                  final visibleIndex = visibleSongs.indexWhere(
                                    (entry) => entry.$1 == key,
                                  );
                                  if (visibleIndex < 0) return;
                                  _locator.locateInList(
                                    key,
                                    index: visibleIndex,
                                    itemCount: visibleSongs.length,
                                    itemExtent: 60,
                                    separatorExtent: 1,
                                    trailingExtent: 112,
                                  );
                                },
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

  String _durationLabel(List<RemoteTrack> tracks) {
    final seconds = tracks.fold<int>(0, (sum, track) => sum + track.duration);
    if (seconds <= 0) return '';
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    if (hours > 0) return '约 $hours 小时 $minutes 分';
    return '约 ${minutes < 1 ? 1 : minutes} 分钟';
  }
}

class _HeaderActions extends StatelessWidget {
  const _HeaderActions({
    required this.songs,
    required this.loading,
    required this.playlist,
  });

  final List<RemoteTrack> songs;
  final bool loading;
  final MusicPlaylist playlist;

  @override
  Widget build(BuildContext context) {
    final caps = playlist.capabilities;
    final enabled = !loading && songs.isNotEmpty;
    return Row(
      children: [
        if (caps.canPlay) ...[
          Expanded(
            child: PlaylistPlayAllButton(
              count: songs.length,
              onPressed: enabled
                  ? () => playRemoteTracks(
                      context,
                      songs,
                      title: playlist.title,
                      sourceId: playlist.sourceId,
                      kind: playlist.kind,
                    )
                  : null,
            ),
          ),
          const SizedBox(width: 10),
        ],
        if (caps.canEnqueue || caps.canImport || caps.canDownload)
          PlaylistHeaderAction(
            icon: Icons.playlist_add_check_rounded,
            label: '批量操作',
            showLabel: false,
            onTap: enabled
                ? () => openCollectionBatchPage(
                    context,
                    playlist: playlist,
                    songs: songs,
                  )
                : null,
          ),
      ],
    );
  }
}
