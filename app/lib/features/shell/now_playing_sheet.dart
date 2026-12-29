import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/player_controller.dart';
import '../../theme/qilv_art.dart';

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
class NowPlayingView extends StatelessWidget {
  const NowPlayingView({
    super.key,
    required this.onClose,
    required this.onOpenQueue,
  });

  final VoidCallback onClose;
  final VoidCallback onOpenQueue;

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerController>(
      builder: (context, player, _) {
        final track = player.current;
        if (track == null) {
          return const SizedBox.shrink();
        }
        final total = player.duration > Duration.zero
            ? player.duration
            : Duration(seconds: track.duration);
        final totalMs = total.inMilliseconds;
        final progress = totalMs <= 0
            ? 0.0
            : (player.position.inMilliseconds / totalMs).clamp(0.0, 1.0);
        return SizedBox.expand(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF1D3340),
                  Color(0xFF152530),
                  Color(0xFF0E1A22),
                ],
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: '收起播放器',
                          onPressed: onClose,
                          icon: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: Colors.white,
                            size: 30,
                          ),
                        ),
                        const Expanded(
                          child: Text(
                            '正在播放',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              letterSpacing: .4,
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, viewport) => SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(28, 10, 28, 20),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: (viewport.maxHeight - 30).clamp(
                              0.0,
                              double.infinity,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final size = (constraints.maxWidth).clamp(
                                    180.0,
                                    300.0,
                                  );
                                  return Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(30),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: .42,
                                          ),
                                          blurRadius: 40,
                                          offset: const Offset(0, 20),
                                        ),
                                      ],
                                    ),
                                    child: QilvCoverTile(
                                      seed: track.path.isNotEmpty
                                          ? track.path
                                          : track.title,
                                      size: size,
                                      radius: 28,
                                      icon: Icons.music_note_rounded,
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 26),
                              Text(
                                track.title,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -.4,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                track.subtitle.isEmpty
                                    ? (track.album.isNotEmpty
                                          ? track.album
                                          : '本地曲目')
                                    : track.subtitle,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: .66),
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 22),
                              SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 4,
                                  activeTrackColor: const Color(0xFF74D2BF),
                                  inactiveTrackColor: Colors.white.withValues(
                                    alpha: .18,
                                  ),
                                  thumbColor: Colors.white,
                                  overlayColor: Colors.white.withValues(
                                    alpha: .12,
                                  ),
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 6,
                                  ),
                                  overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 14,
                                  ),
                                ),
                                child: Slider(
                                  value: progress.toDouble(),
                                  onChanged: totalMs <= 0
                                      ? null
                                      : (value) => player.seek(
                                          Duration(
                                            milliseconds: (value * totalMs)
                                                .round(),
                                          ),
                                        ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      _duration(player.position),
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: .6,
                                        ),
                                        fontSize: 11.5,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      _duration(total),
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: .6,
                                        ),
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceEvenly,
                                children: [
                                  _SheetControl(
                                    icon: Icons.shuffle_rounded,
                                    tooltip: player.shuffle ? '关闭随机播放' : '随机播放',
                                    active: player.shuffle,
                                    onPressed: player.toggleShuffle,
                                  ),
                                  _SheetControl(
                                    icon: Icons.skip_previous_rounded,
                                    tooltip: '上一首',
                                    size: 34,
                                    onPressed: player.previous,
                                  ),
                                  _SheetPlayButton(player: player),
                                  _SheetControl(
                                    icon: Icons.skip_next_rounded,
                                    tooltip: '下一首',
                                    size: 34,
                                    onPressed: player.next,
                                  ),
                                  _SheetControl(
                                    icon: switch (player.repeat) {
                                      PlaybackRepeat.off =>
                                        Icons.repeat_rounded,
                                      PlaybackRepeat.all =>
                                        Icons.repeat_rounded,
                                      PlaybackRepeat.one =>
                                        Icons.repeat_one_rounded,
                                    },
                                    tooltip: '循环播放',
                                    active: player.repeat != PlaybackRepeat.off,
                                    onPressed: player.cycleRepeat,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 22),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  FilledButton.icon(
                                    onPressed: onOpenQueue,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.white.withValues(
                                        alpha: .11,
                                      ),
                                      foregroundColor: Colors.white,
                                      minimumSize: const Size(0, 42),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 18,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(21),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.queue_music_rounded,
                                      size: 19,
                                    ),
                                    label: Text(
                                      player.queue.isEmpty
                                          ? '播放队列'
                                          : '播放队列 · ${player.queue.length}',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static String _duration(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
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
  const _SheetPlayButton({required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    return IconButton.filled(
      tooltip: player.playing ? '暂停' : '播放',
      onPressed: player.toggle,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF172333),
        fixedSize: const Size.square(66),
      ),
      icon: Icon(
        player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
        size: 34,
      ),
    );
  }
}
