import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../core/playback_rate.dart';
import '../../core/player_controller.dart';
import '../library/track_actions.dart';
import '../library/track_metadata_actions.dart';
import 'now_playing_lyrics.dart';
import 'now_playing_metadata.dart';
import 'now_playing_more_sheet.dart';
import 'playback_actions.dart';
import 'playback_rate_sheet.dart';
import 'player_source_sheet.dart';
import 'sleep_timer_sheet.dart';
import '../shared/cover_art.dart';

/// State that affects the now-playing layout; intentionally excludes playback
/// position so progress ticks do not rebuild the whole player surface.
typedef _NowPlayingState = ({
  LocalTrack? track,
  bool playing,
  bool shuffle,
  PlaybackRepeat repeat,
  bool sleepActive,
  double playbackRate,
  Duration duration,
});

/// Exposes the shell-owned now-playing overlay to the mini player without
/// pushing a route or opening a modal sheet.
class NowPlayingScope extends InheritedWidget {
  const NowPlayingScope({
    super.key,
    required this.open,
    required this.isOpen,
    required super.child,
  });

  final VoidCallback open;
  final bool isOpen;

  static NowPlayingScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NowPlayingScope>();

  @override
  bool updateShouldNotify(NowPlayingScope oldWidget) =>
      isOpen != oldWidget.isOpen;
}

/// Full-screen now-playing view rendered in the shell [Stack].
class NowPlayingView extends StatefulWidget {
  const NowPlayingView({
    super.key,
    required this.onClose,
    required this.onOpenQueue,
  });

  final VoidCallback onClose;
  final VoidCallback onOpenQueue;

  @override
  State<NowPlayingView> createState() => _NowPlayingViewState();
}

class _NowPlayingViewState extends State<NowPlayingView> {
  bool _showLyrics = false;
  bool _lyricsOpened = false;

  void _toggleLyrics() => setState(() {
    _showLyrics = !_showLyrics;
    if (_showLyrics) _lyricsOpened = true;
  });

  @override
  Widget build(BuildContext context) {
    return Selector<PlayerController, _NowPlayingState?>(
      selector: (_, player) {
        final track = player.current;
        if (track == null) return null;
        return (
          track: track,
          playing: player.playing,
          shuffle: player.shuffle,
          repeat: player.repeat,
          sleepActive: player.sleepActive,
          playbackRate: player.playbackRate,
          duration: player.duration,
        );
      },
      builder: (context, state, _) {
        final track = state?.track;
        if (state == null || track == null) {
          return const SizedBox.shrink();
        }
        final player = context.read<PlayerController>();
        final total = state.duration > Duration.zero
            ? state.duration
            : Duration(seconds: track.duration);
        return Material(
          color: const Color(0xFF0E1A22),
          child: SizedBox.expand(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: Opacity(
                      opacity: .58,
                      child: ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(
                          sigmaX: 42,
                          sigmaY: 42,
                        ),
                        child: Transform.scale(
                          scale: 1.25,
                          child: QilvTrackCover(
                            track: track,
                            size: 520,
                            width: double.infinity,
                            radius: 0,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, .48, 1],
                      colors: [
                        const Color(0xFF1D3340).withValues(alpha: .62),
                        const Color(0xFF152530).withValues(alpha: .76),
                        const Color(0xFF0E1A22).withValues(alpha: .96),
                      ],
                    ),
                  ),
                ),
                SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: '收起播放器',
                              onPressed: widget.onClose,
                              icon: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: Colors.white,
                                size: 30,
                              ),
                            ),
                            Expanded(
                              child: Center(
                                child: PlaybackSourcePill(
                                  player: player,
                                  track: track,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: '更多',
                              onPressed: () =>
                                  showNowPlayingMoreSheet(context, track),
                              icon: const Icon(
                                Icons.more_horiz_rounded,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Builder(
                          builder: (context) {
                            final lyrics = NowPlayingLyrics(
                              key: ValueKey(
                                track.isRemote
                                    ? '${track.remoteSource}:${track.remoteId}'
                                    : track.path,
                              ),
                              track: track,
                            );
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                              child: Column(
                                children: [
                                  Expanded(
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        Offstage(
                                          offstage: _showLyrics,
                                          child: TickerMode(
                                            enabled: !_showLyrics,
                                            child: LayoutBuilder(
                                              builder: (context, contentViewport) {
                                                final minContentHeight =
                                                    (contentViewport.maxHeight -
                                                            10)
                                                        .clamp(
                                                          0.0,
                                                          double.infinity,
                                                        );
                                                return SingleChildScrollView(
                                                  padding:
                                                      const EdgeInsets.fromLTRB(
                                                        8,
                                                        0,
                                                        8,
                                                        10,
                                                      ),
                                                  child: ConstrainedBox(
                                                    constraints: BoxConstraints(
                                                      minHeight:
                                                          minContentHeight,
                                                    ),
                                                    child: Column(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        LayoutBuilder(
                                                          builder: (context, constraints) {
                                                            final size =
                                                                (constraints
                                                                        .maxWidth)
                                                                    .clamp(
                                                                      180.0,
                                                                      300.0,
                                                                    );
                                                            final needsCover =
                                                                !track
                                                                    .isRemote &&
                                                                trackCoverUrl(
                                                                      track,
                                                                    )
                                                                    .trim()
                                                                    .isEmpty;
                                                            final coverPreview = GestureDetector(
                                                              onTap:
                                                                  _toggleLyrics,
                                                              child: Container(
                                                                decoration: BoxDecoration(
                                                                  borderRadius:
                                                                      BorderRadius.circular(
                                                                        30,
                                                                      ),
                                                                  boxShadow: [
                                                                    BoxShadow(
                                                                      color: Colors
                                                                          .black
                                                                          .withValues(
                                                                            alpha:
                                                                                .42,
                                                                          ),
                                                                      blurRadius:
                                                                          40,
                                                                      offset:
                                                                          const Offset(
                                                                            0,
                                                                            20,
                                                                          ),
                                                                    ),
                                                                  ],
                                                                ),
                                                                child:
                                                                    QilvTrackCover(
                                                                      track:
                                                                          track,
                                                                      size:
                                                                          size,
                                                                      radius:
                                                                          28,
                                                                    ),
                                                              ),
                                                            );
                                                            return Stack(
                                                              clipBehavior:
                                                                  Clip.none,
                                                              children: [
                                                                coverPreview,
                                                                if (needsCover)
                                                                  Positioned(
                                                                    right: 12,
                                                                    bottom: 12,
                                                                    child: Tooltip(
                                                                      message: '快速补全封面',
                                                                      child: Material(
                                                                        color: Colors
                                                                            .black
                                                                            .withValues(
                                                                              alpha: .64,
                                                                            ),
                                                                        shape:
                                                                            const StadiumBorder(),
                                                                        clipBehavior:
                                                                            Clip.antiAlias,
                                                                        child: InkWell(
                                                                          onTap: () => editLocalTrackMetadata(
                                                                            context,
                                                                            track,
                                                                            startOnlineMatch:
                                                                                true,
                                                                          ),
                                                                          child: Padding(
                                                                            padding: const EdgeInsets.symmetric(
                                                                              horizontal: 11,
                                                                              vertical: 7,
                                                                            ),
                                                                            child: Row(
                                                                              mainAxisSize: MainAxisSize.min,
                                                                              children: [
                                                                                const Icon(Icons.add_photo_alternate_outlined, size: 16, color: Colors.white),
                                                                                const SizedBox(width: 5),
                                                                                const Text(
                                                                                  '补封面',
                                                                                  style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                                                                                ),
                                                                              ],
                                                                            ),
                                                                          ),
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ),
                                                              ],
                                                            );
                                                          },
                                                        ),
                                                        const SizedBox(
                                                          height: 24,
                                                        ),
                                                        NowPlayingMetadata(
                                                          track: track,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                        if (_lyricsOpened)
                                          Offstage(
                                            offstage: !_showLyrics,
                                            child: TickerMode(
                                              enabled: _showLyrics,
                                              child: lyrics,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  _bottomControls(
                                    context,
                                    player,
                                    track,
                                    total,
                                    state,
                                  ),
                                ],
                              ),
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
        );
      },
    );
  }

  Widget _bottomControls(
    BuildContext context,
    PlayerController player,
    LocalTrack track,
    Duration total,
    _NowPlayingState state,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _NowPlayingProgress(total: total),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _SheetControl(
              icon: Icons.shuffle_rounded,
              tooltip: state.shuffle ? '关闭随机播放' : '随机播放',
              active: state.shuffle,
              onPressed: player.toggleShuffle,
            ),
            _SheetControl(
              icon: Icons.skip_previous_rounded,
              tooltip: '上一首',
              size: 34,
              onPressed: player.previous,
            ),
            _SheetPlayButton(playing: state.playing, onPressed: player.toggle),
            _SheetControl(
              icon: Icons.skip_next_rounded,
              tooltip: '下一首',
              size: 34,
              onPressed: player.next,
            ),
            _SheetControl(
              icon: switch (state.repeat) {
                PlaybackRepeat.off => Icons.repeat_rounded,
                PlaybackRepeat.all => Icons.repeat_rounded,
                PlaybackRepeat.one => Icons.repeat_one_rounded,
              },
              tooltip: '循环播放',
              active: state.repeat != PlaybackRepeat.off,
              onPressed: player.cycleRepeat,
            ),
          ],
        ),
        const SizedBox(height: 16),
        _NowPlayingActions(
          track: track,
          showLyrics: _showLyrics,
          sleepActive: state.sleepActive,
          playbackRate: state.playbackRate,
          onToggleLyrics: _toggleLyrics,
          onOpenQueue: widget.onOpenQueue,
        ),
      ],
    );
  }
}

class _NowPlayingProgress extends StatelessWidget {
  const _NowPlayingProgress({required this.total});

  final Duration total;

  @override
  Widget build(BuildContext context) {
    final totalMs = total.inMilliseconds;
    return Selector<PlayerController, Duration>(
      selector: (_, player) => player.position,
      builder: (context, position, _) {
        final player = context.read<PlayerController>();
        final progress = totalMs <= 0
            ? 0.0
            : (position.inMilliseconds / totalMs).clamp(0.0, 1.0);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                activeTrackColor: const Color(0xFF74D2BF),
                inactiveTrackColor: Colors.white.withValues(alpha: .18),
                thumbColor: Colors.white,
                overlayColor: Colors.white.withValues(alpha: .12),
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: progress.toDouble(),
                onChanged: totalMs <= 0
                    ? null
                    : (value) => player.seek(
                        Duration(milliseconds: (value * totalMs).round()),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  Text(
                    _playbackDuration(position),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .6),
                      fontSize: 11.5,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _playbackDuration(total),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .6),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

String _playbackDuration(Duration value) {
  final minutes = value.inMinutes;
  final seconds = value.inSeconds % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

class _SheetControl extends StatelessWidget {
  const _SheetControl({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 24,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final double size;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: size),
      color: active
          ? const Color(0xFF7CD5C2)
          : Colors.white.withValues(alpha: .86),
    );
  }
}

class _SheetPlayButton extends StatelessWidget {
  const _SheetPlayButton({required this.playing, required this.onPressed});

  final bool playing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton.filled(
      tooltip: playing ? '暂停' : '播放',
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF172333),
        fixedSize: const Size.square(66),
      ),
      icon: Icon(
        playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
        size: 34,
      ),
    );
  }
}

class _NowPlayingActions extends StatelessWidget {
  const _NowPlayingActions({
    required this.track,
    required this.showLyrics,
    required this.sleepActive,
    required this.playbackRate,
    required this.onToggleLyrics,
    required this.onOpenQueue,
  });

  final LocalTrack track;
  final bool showLyrics;
  final bool sleepActive;
  final double playbackRate;
  final VoidCallback onToggleLyrics;
  final VoidCallback onOpenQueue;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    OnlineController? online;
    try {
      online = context.watch<OnlineController>();
    } catch (_) {
      online = null;
    }
    final canDownload =
        online != null && canDownloadPlaybackTrack(online, track);
    final downloadJob = online?.downloadForTrack(track);
    final showDownload = canDownload || downloadJob != null;
    final downloadCompleted = downloadJob?.isCompleted ?? false;
    final downloadActive = downloadJob?.isActive ?? false;
    final downloadPaused = downloadJob?.isPaused ?? false;
    final downloadFailed = downloadJob?.isFailed ?? false;
    final downloadLabel = downloadCompleted
        ? '已下载'
        : downloadActive
        ? '下载中'
        : downloadPaused
        ? '已暂停'
        : downloadFailed
        ? '重试'
        : '下载';
    final downloadIcon = downloadCompleted
        ? Icons.download_done_rounded
        : downloadActive
        ? Icons.downloading_rounded
        : downloadPaused
        ? Icons.pause_circle_outline_rounded
        : Icons.download_rounded;
    final isFavorite =
        !track.isRemote && library.favorites.any((t) => t.path == track.path);
    return Wrap(
      alignment: WrapAlignment.spaceEvenly,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      runSpacing: 4,
      children: [
        if (!track.isRemote)
          _SheetAction(
            icon: isFavorite
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            label: isFavorite ? '已喜欢' : '喜欢',
            active: isFavorite,
            activeColor: const Color(0xFFE88996),
            onPressed: () => library.toggleFavorite(track),
          ),
        if (!track.isRemote)
          _SheetAction(
            icon: Icons.playlist_add_rounded,
            label: '歌单',
            onPressed: () => addTrackToPlaylist(context, track),
          ),
        if (showDownload)
          _SheetAction(
            icon: downloadIcon,
            label: downloadLabel,
            active: downloadCompleted || downloadActive,
            onPressed: () =>
                handlePlaybackDownload(context, track, downloadJob),
          ),
        _SheetAction(
          icon: showLyrics ? Icons.album_outlined : Icons.lyrics_outlined,
          label: showLyrics ? '封面' : '歌词',
          active: showLyrics,
          onPressed: onToggleLyrics,
        ),
        _SheetAction(
          icon: Icons.speed_rounded,
          label: (playbackRate - 1.0).abs() < 0.001
              ? '倍速'
              : formatPlaybackRate(playbackRate),
          active: (playbackRate - 1.0).abs() > 0.001,
          onPressed: () => showPlaybackRateSheet(context),
        ),
        _SheetAction(
          icon: Icons.bedtime_outlined,
          label: '定时',
          active: sleepActive,
          onPressed: () => showSleepTimerSheet(context),
        ),
        _SheetAction(
          icon: Icons.queue_music_rounded,
          label: '队列',
          onPressed: onOpenQueue,
        ),
      ],
    );
  }
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.active = false,
    this.activeColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool active;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final color = active
        ? (activeColor ?? const Color(0xFF7CD5C2))
        : Colors.white.withValues(alpha: .84);
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 24, color: color),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: active ? color : Colors.white.withValues(alpha: .64),
                  fontSize: 11.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
