import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../shared/cover_art.dart';

/// Floating mobile mini player with swipe-to-switch-track gestures.
class MiniPlayer extends StatefulWidget {
  const MiniPlayer({
    super.key,
    required this.track,
    required this.playing,
    required this.position,
    required this.duration,
    required this.onToggle,
    required this.onNext,
    required this.onPrevious,
    required this.onOpen,
    required this.onOpenQueue,
    this.progressBar,
  });

  final LocalTrack track;
  final bool playing;
  final Duration position;
  final Duration duration;
  final Future<void> Function() onToggle;
  final Future<void> Function() onNext;
  final Future<void> Function() onPrevious;
  final VoidCallback onOpen;
  final VoidCallback onOpenQueue;

  /// Optional live progress widget so the rest of the mini player does not
  /// rebuild on every playback position update.
  final Widget? progressBar;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  double _dragDx = 0;
  bool _dragging = false;

  void _startDrag(DragStartDetails details) {
    setState(() {
      _dragging = true;
      _dragDx = 0;
    });
  }

  void _updateDrag(DragUpdateDetails details) {
    setState(() {
      _dragDx = (_dragDx + details.delta.dx).clamp(-72.0, 72.0);
    });
  }

  void _resetDrag() {
    if (_dragDx == 0 && !_dragging) return;
    setState(() {
      _dragging = false;
      _dragDx = 0;
    });
  }

  void _endDrag(DragEndDetails details) {
    final width = context.size?.width ?? 320;
    final velocity = details.primaryVelocity ?? 0;
    final distanceThreshold = width * .18;
    final flingThreshold = 360.0;
    final toNext =
        velocity < -flingThreshold ||
        (velocity.abs() < flingThreshold && _dragDx < -distanceThreshold);
    final toPrevious =
        velocity > flingThreshold ||
        (velocity.abs() < flingThreshold && _dragDx > distanceThreshold);
    _resetDrag();
    if (toNext) {
      HapticFeedback.selectionClick();
      widget.onNext();
    } else if (toPrevious) {
      HapticFeedback.selectionClick();
      widget.onPrevious();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final track = widget.track;
    final total = widget.duration > Duration.zero
        ? widget.duration
        : Duration(seconds: track.duration);
    final totalMs = total.inMilliseconds;
    final progress = totalMs <= 0
        ? 0.0
        : (widget.position.inMilliseconds / totalMs).clamp(0.0, 1.0);
    final visualDx = _dragDx.clamp(-24.0, 24.0);
    final cardColor = dark
        ? theme.colorScheme.surfaceContainer
        : theme.colorScheme.surface;
    final foreground = dark ? Colors.white : theme.colorScheme.onSurface;
    final secondary = dark
        ? Colors.white.withValues(alpha: .62)
        : theme.colorScheme.onSurfaceVariant;
    final queueBackground = dark
        ? Colors.white.withValues(alpha: .12)
        : theme.colorScheme.surfaceContainerHigh;
    final queueForeground = dark
        ? Colors.white.withValues(alpha: .86)
        : theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: _startDrag,
        onHorizontalDragUpdate: _updateDrag,
        onHorizontalDragEnd: _endDrag,
        onHorizontalDragCancel: _resetDrag,
        child: AnimatedContainer(
          duration: _dragging
              ? Duration.zero
              : const Duration(milliseconds: 170),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(visualDx, 0, 0),
          child: Material(
            color: cardColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(19),
              side: dark
                  ? BorderSide.none
                  : BorderSide(color: theme.dividerColor),
            ),
            clipBehavior: Clip.antiAlias,
            elevation: dark ? 3 : 1,
            shadowColor: Colors.black.withValues(alpha: dark ? .28 : .10),
            child: Stack(
              children: [
                SizedBox(
                  height: 60,
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: widget.onOpen,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
                            child: _trackInfo(
                              context,
                              track,
                              foreground: foreground,
                              secondary: secondary,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: widget.playing ? '暂停' : '播放',
                        onPressed: widget.onToggle,
                        style: IconButton.styleFrom(
                          backgroundColor: theme.colorScheme.primary,
                          foregroundColor: theme.colorScheme.onPrimary,
                          fixedSize: const Size.square(38),
                          padding: EdgeInsets.zero,
                        ),
                        icon: Icon(
                          widget.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: '下一首',
                        onPressed: widget.onNext,
                        style: IconButton.styleFrom(
                          foregroundColor: foreground.withValues(alpha: .9),
                          fixedSize: const Size.square(36),
                          minimumSize: const Size.square(36),
                          padding: EdgeInsets.zero,
                        ),
                        icon: const Icon(Icons.skip_next_rounded, size: 23),
                      ),
                      const SizedBox(width: 2),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Material(
                          color: queueBackground,
                          borderRadius: BorderRadius.circular(14),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: widget.onOpenQueue,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 7,
                              ),
                              child: Icon(
                                Icons.queue_music_rounded,
                                size: 19,
                                color: queueForeground,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child:
                      widget.progressBar ??
                      LinearProgressIndicator(
                        value: progress.toDouble(),
                        minHeight: 2,
                        backgroundColor: dark
                            ? Colors.white.withValues(alpha: .1)
                            : theme.colorScheme.outlineVariant.withValues(
                                alpha: .45,
                              ),
                        color: dark
                            ? const Color(0xFF73D0BE)
                            : theme.colorScheme.primary,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _trackInfo(
    BuildContext context,
    LocalTrack track, {
    required Color foreground,
    required Color secondary,
  }) {
    return Semantics(
      label:
          '当前播放：${track.title}'
          '${track.artist.isEmpty ? '' : '，${track.artist}'}',
      child: ExcludeSemantics(
        child: Row(
          children: [
            QilvTrackCover(track: track, size: 44, radius: 12),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _subtitleFor(track),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: secondary,
                      fontSize: 11.5,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }

  String _subtitleFor(LocalTrack track) {
    final values = [
      track.artist.trim(),
      track.album.trim(),
    ].where((value) => value.isNotEmpty);
    final joined = values.join(' · ');
    return joined.isEmpty ? (track.isRemote ? '在线曲目' : '本地曲目') : joined;
  }
}
