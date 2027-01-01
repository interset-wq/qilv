import 'dart:ui' as ui;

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
import '../shared/playlist_locate.dart';
import '../shared/state_views.dart';
import '../shell/player_bar.dart';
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
        _error = '$error';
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
            _PlaylistBackdrop(seed: seed, coverUrl: coverUrl),
            SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: Column(
                    children: [
                      _TopBar(
                        label: '本地歌单',
                        onBack: () => Navigator.of(context).maybePop(),
                        onRename: () => renamePlaylistAction(context, playlist),
                        onDelete: () => _deletePlaylist(playlist),
                        action: PlaylistLocateButton(
                          keyForCurrent: _currentIndex,
                          onLocate: _locator.locate,
                        ),
                      ),
                      Expanded(
                        child: RefreshIndicator(
                          onRefresh: _load,
                          child: ListView(
                            controller: _locator.scroll,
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
                                                    Icon(
                                                      Icons
                                                          .library_music_rounded,
                                                      size: 14,
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha: .9,
                                                          ),
                                                    ),
                                                    const SizedBox(width: 5),
                                                    Flexible(
                                                      child: Text(
                                                        '本地歌单 · 曲库',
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
                                                playlist.name,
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
                                          _HeaderTag(label: tag),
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
                                              : '${_tracks.length} 首',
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
                                        padding: const EdgeInsets.symmetric(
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
                                          icon: Icons.queue_music_rounded,
                                          title: '这个歌单还是空的',
                                          message: '在曲目菜单中选择「加入歌单」，歌曲会出现在这里。',
                                        ),
                                      )
                                    else
                                      for (
                                        var i = 0;
                                        i < _tracks.length;
                                        i++
                                      ) ...[
                                        if (i > 0)
                                          Divider(
                                            height: 1,
                                            color: theme.dividerColor
                                                .withValues(alpha: .55),
                                          ),
                                        TrackRow(
                                          key: _locator.keyFor(i),
                                          track: _tracks[i],
                                          queue: _tracks,
                                          index: i + 1,
                                          onRemoveFromPlaylist: () =>
                                              _removeTrack(_tracks[i]),
                                        ),
                                      ],
                                  ],
                                ),
                              ),
                            ],
                          ),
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

  String _durationLabel(Duration total) {
    final seconds = total.inSeconds;
    if (seconds <= 0) return '';
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    if (hours > 0) return '约 $hours 小时 $minutes 分';
    return '约 ${minutes < 1 ? 1 : minutes} 分钟';
  }
}

class _PlaylistBackdrop extends StatelessWidget {
  const _PlaylistBackdrop({required this.seed, required this.coverUrl});

  final String seed;
  final String coverUrl;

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
  const _TopBar({
    required this.label,
    required this.onBack,
    required this.onRename,
    required this.onDelete,
    this.action,
  });

  final String label;
  final VoidCallback onBack;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          if (action != null) ...[action!, const SizedBox(width: 6)],
          PopupMenuButton<String>(
            tooltip: '歌单操作',
            color: theme.colorScheme.surface,
            position: PopupMenuPosition.under,
            onSelected: (value) {
              if (value == 'rename') onRename();
              if (value == 'delete') onDelete();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('重命名歌单')),
              PopupMenuItem(value: 'delete', child: Text('删除歌单')),
            ],
            child: Material(
              color: Colors.black.withValues(alpha: .28),
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: SizedBox.square(
                dimension: 42,
                child: Icon(
                  Icons.more_horiz_rounded,
                  size: 22,
                  color: Colors.white.withValues(alpha: .94),
                ),
              ),
            ),
          ),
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
    required this.tracks,
    required this.loading,
    required this.playlist,
  });

  final List<LocalTrack> tracks;
  final bool loading;
  final MusicPlaylist playlist;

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
          child: SizedBox(
            height: 46,
            child: FilledButton.icon(
              onPressed: enabled ? () => _play(context, shuffle: false) : null,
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
          icon: Icons.shuffle_rounded,
          label: '随机',
          onTap: enabled && caps.canShuffle
              ? () => _play(context, shuffle: true)
              : null,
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
