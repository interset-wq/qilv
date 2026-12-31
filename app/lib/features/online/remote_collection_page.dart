import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/music_playlist.dart';
import '../../core/online_controller.dart';
import '../discover/discover_widgets.dart';
import '../discover/remote_track_sheet.dart';
import '../shared/cover_art.dart';
import '../shared/source_logo.dart';
import '../shared/state_views.dart';
import 'online_common.dart';

/// Opens a full-screen remote playlist/album detail page above the shell.
Future<void> openRemoteCollectionPage(
  BuildContext context, {
  required String title,
  required String sourceId,
  List<RemoteTrack>? tracks,
  RemotePlaylist? playlist,
  RemoteTopList? topList,
  bool album = false,
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 210),
      pageBuilder: (_, _, _) => RemoteCollectionPage(
        title: title,
        sourceId: sourceId,
        initialTracks: tracks,
        playlist: playlist,
        topList: topList,
        album: album,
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
  return openRemoteCollectionPage(
    context,
    title: topList.name.isEmpty ? '榜单' : topList.name,
    sourceId: source,
    topList: topList,
  );
}

/// Full-screen playlist/album detail with an immersive blurred cover header,
/// floating top bar, primary actions, and a clean track surface.
class RemoteCollectionPage extends StatefulWidget {
  const RemoteCollectionPage({
    super.key,
    required this.title,
    required this.sourceId,
    this.initialTracks,
    this.playlist,
    this.topList,
    this.album = false,
  });

  final String title;
  final String sourceId;
  final List<RemoteTrack>? initialTracks;
  final RemotePlaylist? playlist;
  final RemoteTopList? topList;
  final bool album;

  @override
  State<RemoteCollectionPage> createState() => _RemoteCollectionPageState();
}

class _RemoteCollectionPageState extends State<RemoteCollectionPage> {
  late List<RemoteTrack> _songs;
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

  Future<void> _load() async {
    final playlist = widget.playlist;
    final topList = widget.topList;
    final collectionId = topList?.id ?? playlist?.id ?? '';
    if (collectionId.isEmpty || widget.sourceId.isEmpty) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = widget.initialTracks == null ? '无法读取歌单内容' : null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final online = context.read<OnlineController>();
    try {
      final cookie = online.cookieFor(widget.sourceId);
      final songs = topList != null
          ? await online.api.sourceTopListSongs(
              widget.sourceId,
              topList.id,
              cookie: cookie,
            )
          : widget.album
          ? await online.api.sourceAlbumSongs(
              widget.sourceId,
              collectionId,
              cookie: cookie,
            )
          : await online.api.sourcePlaylistSongs(
              widget.sourceId,
              collectionId,
              cookie: cookie,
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
        _error = '$exception';
        _loading = false;
      });
    }
  }

  Future<void> _refresh() async {
    if (widget.playlist == null && widget.topList == null) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final online = context.watch<OnlineController>();
    final source = online.sourceById(widget.sourceId);
    final sourceName = source?.name ?? widget.sourceId;
    final playlist = widget.playlist;
    final topList = widget.topList;
    final ranking = topList != null;
    final label = ranking ? '榜单' : (widget.album ? '专辑' : '歌单');
    final icon = ranking
        ? Icons.leaderboard_rounded
        : (widget.album ? Icons.album_rounded : Icons.queue_music_rounded);
    final title = widget.title.trim().isEmpty
        ? (ranking ? '未命名榜单' : (widget.album ? '未命名专辑' : '未命名歌单'))
        : widget.title.trim();
    final creator = (playlist?.creator ?? '').trim();
    final description = (topList?.description ?? playlist?.description ?? '')
        .trim();
    final seed = ranking
        ? (topList.id.isNotEmpty ? topList.id : title)
        : ((playlist?.id ?? '').isNotEmpty ? playlist!.id : title);
    final coverUrl = topList?.cover ?? playlist?.cover ?? '';
    final coverSource = (topList?.source.isNotEmpty ?? false)
        ? topList!.source
        : ((playlist?.source.isNotEmpty ?? false)
              ? playlist!.source
              : widget.sourceId);
    final count = (topList?.trackCount ?? playlist?.trackCount ?? 0) > 0
        ? (topList?.trackCount ?? playlist!.trackCount)
        : _songs.length;
    final playCount = topList?.playCount ?? playlist?.playCount ?? 0;
    final updateFrequency = (topList?.updateFrequency ?? '').trim();
    final duration = _durationLabel(_songs);
    final tags = <String>[
      if (ranking && updateFrequency.isNotEmpty) updateFrequency,
      if (count > 0) '$count 首',
      if (duration.isNotEmpty) duration,
      if (playCount > 0) '播放 $playCount',
    ];
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final artSize = wide ? 154.0 : 128.0;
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
        backgroundColor: theme.colorScheme.surface,
        body: Stack(
          fit: StackFit.expand,
          children: [
            _CollectionBackdrop(
              seed: seed,
              coverUrl: coverUrl,
              source: coverSource,
              icon: icon,
            ),
            SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: Column(
                    children: [
                      _TopBar(
                        label: label,
                        onBack: () => Navigator.of(context).maybePop(),
                      ),
                      Expanded(
                        child: RefreshIndicator(
                          onRefresh: _refresh,
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.zero,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  8,
                                  20,
                                  0,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              24,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black.withValues(
                                                  alpha: .34,
                                                ),
                                                blurRadius: 28,
                                                offset: const Offset(0, 14),
                                              ),
                                            ],
                                          ),
                                          child: QilvCoverArt(
                                            seed: seed,
                                            size: artSize,
                                            radius: 24,
                                            coverUrl: coverUrl,
                                            source: coverSource,
                                            icon: icon,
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
                                                      .withValues(alpha: .15),
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    QilvSourceLogo(
                                                      source: coverSource,
                                                      size: 14,
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha: .9,
                                                          ),
                                                    ),
                                                    const SizedBox(width: 5),
                                                    Flexible(
                                                      child: Text(
                                                        '$sourceName · $label',
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          color: Colors.white
                                                              .withValues(
                                                                alpha: .88,
                                                              ),
                                                          fontSize: 10.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(height: 10),
                                              Text(
                                                title,
                                                maxLines: 3,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 23,
                                                  fontWeight: FontWeight.w800,
                                                  height: 1.18,
                                                  letterSpacing: -.5,
                                                ),
                                              ),
                                              if (creator.isNotEmpty) ...[
                                                const SizedBox(height: 7),
                                                Text(
                                                  creator,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: Colors.white
                                                        .withValues(alpha: .74),
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w500,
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
                                            _HeaderTag(label: tag),
                                        ],
                                      ),
                                    ],
                                    if (description.isNotEmpty) ...[
                                      const SizedBox(height: 13),
                                      Text(
                                        description,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: .68,
                                          ),
                                          fontSize: 12.5,
                                          height: 1.55,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 18),
                                    _HeaderActions(
                                      songs: _songs,
                                      loading: _loading,
                                      title: title,
                                      sourceId: widget.sourceId,
                                      kind: ranking
                                          ? PlaylistKind.chart
                                          : widget.album
                                          ? PlaylistKind.album
                                          : PlaylistKind.remotePlaylist,
                                    ),
                                    const SizedBox(height: 22),
                                  ],
                                ),
                              ),
                              Container(
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surface,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(28),
                                  ),
                                ),
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  18,
                                  16,
                                  36,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '歌曲',
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                                  fontSize: 17,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: -.2,
                                                ),
                                          ),
                                        ),
                                        Text(
                                          _loading
                                              ? '正在读取…'
                                              : '${_songs.length} 首',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                fontSize: 11.5,
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    if (_loading)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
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
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 10,
                                        ),
                                        child: QilvErrorBanner(
                                          message: _error!,
                                          onRetry: _load,
                                        ),
                                      )
                                    else if (_songs.isEmpty)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 28,
                                        ),
                                        child: QilvEmptyState(
                                          icon: Icons.music_off_rounded,
                                          title: ranking
                                              ? '这个榜单暂时没有曲目'
                                              : '这个歌单没有可显示的曲目',
                                        ),
                                      )
                                    else
                                      for (
                                        var i = 0;
                                        i < _songs.length;
                                        i++
                                      ) ...[
                                        if (i > 0)
                                          Divider(
                                            height: 1,
                                            indent: 62,
                                            color: theme.dividerColor
                                                .withValues(alpha: .55),
                                          ),
                                        if (ranking)
                                          Row(
                                            children: [
                                              SizedBox(
                                                width: 28,
                                                child: Text(
                                                  '${i + 1}',
                                                  textAlign: TextAlign.center,
                                                  style: theme.textTheme.titleMedium?.copyWith(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w800,
                                                    color: i == 0
                                                        ? theme
                                                              .colorScheme
                                                              .primary
                                                        : (i < 3
                                                              ? const Color(
                                                                  0xFFC97E62,
                                                                )
                                                              : theme
                                                                    .colorScheme
                                                                    .onSurfaceVariant
                                                                    .withValues(
                                                                      alpha:
                                                                          .68,
                                                                    )),
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                child: RemoteTrackRow(
                                                  track: _songs[i],
                                                  onTap: () =>
                                                      showRemoteTrackSheet(
                                                        context,
                                                        _songs[i],
                                                      ),
                                                ),
                                              ),
                                            ],
                                          )
                                        else
                                          RemoteTrackRow(
                                            track: _songs[i],
                                            onTap: () => showRemoteTrackSheet(
                                              context,
                                              _songs[i],
                                            ),
                                          ),
                                      ],
                                  ],
                                ),
                              ),
                            ],
                          ),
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

class _CollectionBackdrop extends StatelessWidget {
  const _CollectionBackdrop({
    required this.seed,
    required this.coverUrl,
    required this.source,
    required this.icon,
  });

  final String seed;
  final String coverUrl;
  final String source;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: surface),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 440,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: .78,
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: 38, sigmaY: 38),
                  child: Transform.scale(
                    scale: 1.22,
                    child: QilvCoverArt(
                      seed: seed,
                      size: 440,
                      width: double.infinity,
                      radius: 0,
                      coverUrl: coverUrl,
                      source: source,
                      icon: icon,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, .5, 1],
                    colors: [
                      Colors.black.withValues(alpha: .30),
                      Colors.black.withValues(alpha: .48),
                      surface,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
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
    required this.songs,
    required this.loading,
    required this.title,
    required this.sourceId,
    required this.kind,
  });

  final List<RemoteTrack> songs;
  final bool loading;
  final String title;
  final String sourceId;
  final PlaylistKind kind;

  @override
  Widget build(BuildContext context) {
    final enabled = !loading && songs.isNotEmpty;
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 46,
            child: FilledButton.icon(
              onPressed: enabled
                  ? () => playRemoteTracks(
                      context,
                      songs,
                      title: title,
                      sourceId: sourceId,
                      kind: kind,
                    )
                  : null,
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
        _HeaderAction(
          icon: Icons.queue_music_rounded,
          label: '入队',
          onTap: enabled ? () => enqueueRemoteTracks(context, songs) : null,
        ),
        _HeaderAction(
          icon: Icons.playlist_add_rounded,
          label: '导入',
          onTap: enabled
              ? () =>
                    importRemoteCollection(context, name: title, tracks: songs)
              : null,
        ),
        _HeaderAction(
          icon: Icons.download_rounded,
          label: '下载',
          onTap: enabled ? () => downloadRemoteTracks(context, songs) : null,
        ),
      ],
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 47,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.white.withValues(alpha: .16),
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox.square(
                dimension: 44,
                child: Icon(
                  icon,
                  size: 21,
                  color: Colors.white.withValues(
                    alpha: onTap == null ? .34 : .94,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: onTap == null ? .38 : .76),
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}
