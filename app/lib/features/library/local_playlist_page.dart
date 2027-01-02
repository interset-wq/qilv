import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/music_playlist.dart';
import '../../core/playback_source.dart';
import '../../core/player_controller.dart';
import '../shared/cover_art.dart';
import '../shared/playlist_detail_widgets.dart';
import '../shared/playlist_header_actions.dart';
import '../shared/playlist_locate.dart';
import '../shared/state_views.dart';
import '../shell/player_bar.dart';
import 'local_tracks_batch_page.dart';
import 'playlist_actions.dart';
import 'track_row.dart';

/// Opens a local playlist in the same full-screen Stack detail layout used by
/// remote playlists, albums, and charts.
Future<void> openLocalPlaylistPage(
  BuildContext context,
  PlaylistInfo playlist,
) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 210),
      pageBuilder: (_, _, _) =>
          LocalPlaylistPage(playlistId: playlist.id, initialPlaylist: playlist),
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

class LocalPlaylistPage extends StatefulWidget {
  const LocalPlaylistPage({
    super.key,
    required this.playlistId,
    required this.initialPlaylist,
  });

  final int playlistId;
  final PlaylistInfo initialPlaylist;

  @override
  State<LocalPlaylistPage> createState() => _LocalPlaylistPageState();
}

class _LocalPlaylistPageState extends State<LocalPlaylistPage> {
  final _locator = PlaylistRowLocator();
  List<LocalTrack> _tracks = const [];
  String _filterQuery = '';
  bool _loading = true;
  String? _error;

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

  int? _currentIndex(PlayerController player) {
    final current = player.current;
    if (current == null) return null;
    final index = _tracks.indexWhere(
      (track) => samePlaybackTrack(current, track),
    );
    return index < 0 ? null : index;
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      if (_tracks.isEmpty) _loading = true;
      _error = null;
    });
    try {
      final tracks = await context.read<ApiClient>().playlistTracks(
        widget.playlistId,
      );
      if (!mounted) return;
      setState(() {
        _tracks = tracks;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(error);
        _loading = false;
      });
    }
  }

  Future<void> _removeTrack(LocalTrack track) async {
    final removed = await removeTrackFromPlaylistAction(
      context,
      widget.playlistId,
      track,
    );
    if (removed) await _load();
  }

  Future<void> _reorderTracks(int oldIndex, int newIndex) async {
    if (_filterQuery.trim().isNotEmpty) return;
    if (oldIndex == newIndex ||
        oldIndex < 0 ||
        oldIndex >= _tracks.length ||
        newIndex < 0 ||
        newIndex >= _tracks.length) {
      return;
    }
    final previous = List<LocalTrack>.from(_tracks);
    final reordered = List<LocalTrack>.from(_tracks);
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    setState(() => _tracks = reordered);
    try {
      await context.read<LibraryController>().reorderPlaylistTracks(
        widget.playlistId,
        reordered,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _tracks = previous);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('调整顺序失败：${friendlyError(error)}')),
        );
    }
  }

  Future<void> _openBatch(MusicPlaylist viewPlaylist) async {
    if (_tracks.isEmpty) return;
    final changed = await openLocalTracksBatchPage(
      context,
      playlist: viewPlaylist,
      tracks: _tracks,
    );
    if (changed == true) await _load();
  }

  Future<void> _deletePlaylist(PlaylistInfo playlist) async {
    final deleted = await deletePlaylistAction(context, playlist);
    if (deleted && mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final library = context.watch<LibraryController>();
    final playlist =
        library.playlists
            .where((item) => item.id == widget.playlistId)
            .firstOrNull ??
        widget.initialPlaylist;
    final viewPlaylist = MusicPlaylist.local(
      playlist,
      tracks: _tracks,
      loaded: !_loading,
    );
    final coverUrl = _tracks.isEmpty ? '' : trackCoverUrl(_tracks.first);
    final seed = '${viewPlaylist.id}-${viewPlaylist.title}';
    final count = viewPlaylist.effectiveTrackCount;
    final duration = _durationLabel(viewPlaylist.totalDuration);
    final tags = <String>[
      '${count > 0 ? count : 0} 首',
      if (duration.isNotEmpty) duration,
      '本地',
    ];
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final artSize = wide ? 154.0 : 128.0;
    final visibleTracks = <(int, LocalTrack)>[
      for (var i = 0; i < _tracks.length; i++)
        if (playlistTrackMatches(
          title: _tracks[i].title,
          artist: _tracks[i].artist,
          album: _tracks[i].album,
          extra: _tracks[i].filename,
          query: _filterQuery,
        ))
          (i, _tracks[i]),
    ];
    final contentWidth =
        MediaQuery.sizeOf(context).width.clamp(0.0, 860.0) - 32;
    final rowHeight = contentWidth < 560 ? 72.0 : 61.0;
    final filtering = _filterQuery.trim().isNotEmpty;
    final showStatusCard =
        _loading || _error != null || _tracks.isEmpty || visibleTracks.isEmpty;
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
            PlaylistDetailBackdrop(seed: seed, coverUrl: coverUrl),
            SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: Column(
                    children: [
                      PlaylistDetailTopBar(
                        label: '本地歌单',
                        onBack: () => Navigator.of(context).maybePop(),
                        searchHint: _tracks.isEmpty ? null : '在歌单中搜索歌曲、歌手或专辑',
                        onSearchChanged: (value) =>
                            setState(() => _filterQuery = value),
                        menuItems: const [
                          PopupMenuItem(value: 'rename', child: Text('重命名歌单')),
                          PopupMenuItem(value: 'delete', child: Text('删除歌单')),
                        ],
                        onMenuSelected: (value) {
                          if (value == 'rename') {
                            renamePlaylistAction(context, playlist);
                          }
                          if (value == 'delete') _deletePlaylist(playlist);
                        },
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
                                                            Icon(
                                                              Icons
                                                                  .library_music_rounded,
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
                                                                '本地歌单 · 曲库',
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
                                                        playlist.name,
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
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 14),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 6,
                                              children: [
                                                for (final tag in tags)
                                                  PlaylistHeaderTag(label: tag),
                                              ],
                                            ),
                                            const SizedBox(height: 13),
                                            Text(
                                              '歌单只保存本地曲目的引用，不会移动或复制音乐文件。',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: Colors.white.withValues(
                                                  alpha: .68,
                                                ),
                                                fontSize: 12.5,
                                                height: 1.55,
                                              ),
                                            ),
                                            const SizedBox(height: 18),
                                            _HeaderActions(
                                              tracks: _tracks,
                                              loading: _loading,
                                              playlist: viewPlaylist,
                                              onBatch: () =>
                                                  _openBatch(viewPlaylist),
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
                                                const Padding(
                                                  padding: EdgeInsets.symmetric(
                                                    vertical: 32,
                                                  ),
                                                  child: QilvLoadingView(
                                                    label: '正在打开歌单…',
                                                  ),
                                                )
                                              else if (_error != null)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 10,
                                                      ),
                                                  child: QilvErrorBanner(
                                                    message: '无法打开歌单：$_error',
                                                    onRetry: _load,
                                                  ),
                                                )
                                              else if (_tracks.isEmpty)
                                                const Padding(
                                                  padding: EdgeInsets.symmetric(
                                                    vertical: 28,
                                                  ),
                                                  child: QilvEmptyState(
                                                    icon: Icons
                                                        .queue_music_rounded,
                                                    title: '这个歌单还是空的',
                                                    message: '在曲目菜单中选择「加入歌单」，歌曲会出现在这里。',
                                                  ),
                                                )
                                              else if (visibleTracks.isEmpty)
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
                                              _tracks.isNotEmpty &&
                                              visibleTracks.isNotEmpty)
                                            SliverPadding(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                    16,
                                                    0,
                                                    16,
                                                    36,
                                                  ),
                                              sliver: SliverReorderableList(
                                                itemCount: visibleTracks.length,
                                                onReorderItem: _reorderTracks,
                                                itemBuilder: (context, v) {
                                                  final original =
                                                      visibleTracks[v].$1;
                                                  final track =
                                                      visibleTracks[v].$2;
                                                  final canReorder =
                                                      !filtering &&
                                                      _tracks.length > 1;
                                                  return Column(
                                                    key: _locator.keyFor(
                                                      original,
                                                    ),
                                                    children: [
                                                      if (v > 0)
                                                        Divider(
                                                          height: 1,
                                                          color: theme
                                                              .dividerColor
                                                              .withValues(
                                                                alpha: .55,
                                                              ),
                                                        ),
                                                      TrackRow(
                                                        track: track,
                                                        queue: _tracks,
                                                        index: original + 1,
                                                        onRemoveFromPlaylist:
                                                            () => _removeTrack(
                                                              track,
                                                            ),
                                                        reorderHandle:
                                                            canReorder
                                                            ? ReorderableDragStartListener(
                                                                index: v,
                                                                child: Padding(
                                                                  padding:
                                                                      const EdgeInsets.symmetric(
                                                                        horizontal:
                                                                            4,
                                                                      ),
                                                                  child: Icon(
                                                                    Icons
                                                                        .drag_handle_rounded,
                                                                    size: 20,
                                                                    color: theme
                                                                        .colorScheme
                                                                        .onSurfaceVariant,
                                                                  ),
                                                                ),
                                                              )
                                                            : null,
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
                                  return visibleTracks.any(
                                        (entry) => entry.$1 == index,
                                      )
                                      ? index
                                      : null;
                                },
                                onLocate: (key) {
                                  final visibleIndex = visibleTracks.indexWhere(
                                    (entry) => entry.$1 == key,
                                  );
                                  if (visibleIndex < 0) return;
                                  _locator.locateInList(
                                    key,
                                    index: visibleIndex,
                                    itemCount: visibleTracks.length,
                                    itemExtent: rowHeight,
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

  String _durationLabel(Duration total) {
    final seconds = total.inSeconds;
    if (seconds <= 0) return '';
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    if (hours > 0) return '约 $hours 小时 $minutes 分';
    return '约 ${minutes < 1 ? 1 : minutes} 分钟';
  }
}

class _HeaderActions extends StatelessWidget {
  const _HeaderActions({
    required this.tracks,
    required this.loading,
    required this.playlist,
    required this.onBatch,
  });

  final List<LocalTrack> tracks;
  final bool loading;
  final MusicPlaylist playlist;
  final VoidCallback onBatch;

  void _play(BuildContext context, {required bool shuffle}) {
    if (tracks.isEmpty) return;
    final player = context.read<PlayerController>();
    player.playPlaylist(
      playlist.copyWith(tracks: tracks, loaded: true),
      shuffle: shuffle,
    );
  }

  @override
  Widget build(BuildContext context) {
    final caps = playlist.capabilities;
    final enabled = !loading && tracks.isNotEmpty && caps.canPlay;
    return Row(
      children: [
        Expanded(
          child: PlaylistPlayAllButton(
            count: tracks.length,
            onPressed: enabled ? () => _play(context, shuffle: false) : null,
          ),
        ),
        const SizedBox(width: 10),
        PlaylistHeaderAction(
          icon: Icons.shuffle_rounded,
          label: '随机',
          showLabel: false,
          onTap: enabled && caps.canShuffle
              ? () => _play(context, shuffle: true)
              : null,
        ),
        PlaylistHeaderAction(
          icon: Icons.playlist_add_check_rounded,
          label: '批量操作',
          showLabel: false,
          onTap: enabled && (caps.canEnqueue || caps.canEdit) ? onBatch : null,
        ),
      ],
    );
  }
}
