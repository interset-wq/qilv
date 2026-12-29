import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../../theme/app_theme.dart';

class PlayerBar extends StatelessWidget {
  const PlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerController>(
      builder: (context, player, _) {
        final track = player.current;
        if (track == null) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final width = MediaQuery.sizeOf(context).width;
        final compact = width < 640;
        final showSlider = width > 760;
        final totalMs = player.duration.inMilliseconds;
        final currentMs = player.position.inMilliseconds;
        final progress = totalMs <= 0
            ? 0.0
            : (currentMs / totalMs).clamp(0.0, 1.0);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (player.error != null) _errorBanner(context, player),
            Container(
              height: compact ? 72 : 82,
              padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 22),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(top: BorderSide(color: theme.dividerColor)),
              ),
              child: Row(
                children: [
                  if (!compact) ...[
                    Container(
                      width: 46,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: QilvColors.jade.withValues(alpha: .15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.graphic_eq_rounded,
                        color: QilvColors.jade,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    flex: 3,
                    child: Semantics(
                      label:
                          '当前播放：${track.title}'
                          '${track.artist.isEmpty ? '' : '，${track.artist}'}',
                      child: ExcludeSemantics(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              track.artist.isEmpty ? track.album : track.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (!compact) ...[
                    IconButton(
                      tooltip: player.shuffle ? '关闭随机播放' : '随机播放',
                      onPressed: player.toggleShuffle,
                      color: player.shuffle ? theme.colorScheme.primary : null,
                      icon: const Icon(Icons.shuffle_rounded),
                    ),
                    IconButton(
                      tooltip: _repeatTooltip(player.repeat),
                      onPressed: player.cycleRepeat,
                      color: player.repeat == PlaybackRepeat.off
                          ? null
                          : theme.colorScheme.primary,
                      icon: Icon(_repeatIcon(player.repeat)),
                    ),
                  ],
                  IconButton(
                    tooltip: '上一首',
                    onPressed: player.previous,
                    icon: const Icon(Icons.skip_previous_rounded),
                  ),
                  IconButton.filled(
                    tooltip: player.playing ? '暂停' : '播放',
                    onPressed: player.toggle,
                    icon: Icon(
                      player.playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ),
                  IconButton(
                    tooltip: '下一首',
                    onPressed: player.next,
                    icon: const Icon(Icons.skip_next_rounded),
                  ),
                  IconButton(
                    tooltip: '播放队列',
                    onPressed: () => _showQueue(context),
                    icon: const Icon(Icons.queue_music_rounded),
                  ),
                  if (showSlider) ...[
                    const SizedBox(width: 8),
                    Text(
                      _formatDuration(player.position),
                      style: theme.textTheme.labelSmall,
                    ),
                    Expanded(
                      flex: 4,
                      child: Semantics(
                        label: '播放进度',
                        child: Slider(
                          value: progress.toDouble(),
                          semanticFormatterCallback: (value) => _formatDuration(
                            Duration(milliseconds: (value * totalMs).round()),
                          ),
                          onChanged: totalMs <= 0
                              ? null
                              : (value) => player.seek(
                                  Duration(
                                    milliseconds: (value * totalMs).round(),
                                  ),
                                ),
                        ),
                      ),
                    ),
                    Text(
                      _formatDuration(
                        player.duration > Duration.zero
                            ? player.duration
                            : Duration(seconds: track.duration),
                      ),
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _errorBanner(BuildContext context, PlayerController player) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      label: '播放失败：${player.error}',
      child: Container(
        width: double.infinity,
        color: theme.colorScheme.errorContainer,
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        child: Row(
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 18,
              color: theme.colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '播放失败：${player.error}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
            TextButton(onPressed: player.retry, child: const Text('重试')),
            IconButton(
              tooltip: '关闭提示',
              onPressed: player.clearError,
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }

  void _showQueue(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const _QueueSheet(),
    );
  }

  static String _formatDuration(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  static IconData _repeatIcon(PlaybackRepeat mode) => switch (mode) {
    PlaybackRepeat.off => Icons.repeat_rounded,
    PlaybackRepeat.all => Icons.repeat_rounded,
    PlaybackRepeat.one => Icons.repeat_one_rounded,
  };

  static String _repeatTooltip(PlaybackRepeat mode) => switch (mode) {
    PlaybackRepeat.off => '循环播放：关闭',
    PlaybackRepeat.all => '循环播放：列表循环',
    PlaybackRepeat.one => '循环播放：单曲循环',
  };
}

class _QueueSheet extends StatefulWidget {
  const _QueueSheet();

  @override
  State<_QueueSheet> createState() => _QueueSheetState();
}

class _QueueSheetState extends State<_QueueSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerController>(
      builder: (context, player, _) {
        final theme = Theme.of(context);
        final maxHeight = MediaQuery.sizeOf(context).height * 0.72;
        final query = _query.trim().toLowerCase();
        final filtered = <int>[
          for (var i = 0; i < player.queue.length; i++)
            if (query.isEmpty ||
                player.queue[i].title.toLowerCase().contains(query) ||
                player.queue[i].artist.toLowerCase().contains(query) ||
                player.queue[i].album.toLowerCase().contains(query))
              i,
        ];
        return Semantics(
          label: '播放队列',
          container: true,
          child: SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
                    child: Row(
                      children: [
                        Text('播放队列', style: theme.textTheme.titleLarge),
                        const SizedBox(width: 8),
                        Text(
                          '${player.queue.length} 首',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: player.shuffle ? '关闭随机播放' : '随机播放',
                          onPressed: player.toggleShuffle,
                          color: player.shuffle
                              ? theme.colorScheme.primary
                              : null,
                          icon: const Icon(Icons.shuffle_rounded),
                        ),
                        IconButton(
                          tooltip: PlayerBar._repeatTooltip(player.repeat),
                          onPressed: player.cycleRepeat,
                          color: player.repeat == PlaybackRepeat.off
                              ? null
                              : theme.colorScheme.primary,
                          icon: Icon(PlayerBar._repeatIcon(player.repeat)),
                        ),
                        IconButton(
                          tooltip: '关闭队列',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: TextField(
                      onChanged: (value) => setState(() => _query = value),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search_rounded),
                        hintText: '在队列中搜索歌曲/歌手/专辑',
                        isDense: true,
                      ),
                    ),
                  ),
                  if (player.queue.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(28),
                      child: Text('播放队列为空'),
                    )
                  else if (filtered.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(28),
                      child: Text('队列中没有匹配的歌曲'),
                    )
                  else
                    Flexible(
                      child: ReorderableListView.builder(
                        shrinkWrap: true,
                        buildDefaultDragHandles: false,
                        itemCount: filtered.length,
                        onReorderItem: (oldPosition, newPosition) {
                          if (query.isNotEmpty) return;
                          player.reorderQueue(oldPosition, newPosition);
                        },
                        itemBuilder: (context, listIndex) {
                          final position = filtered[listIndex];
                          final track = player.queue[position];
                          final selected = position == player.index;
                          return ListTile(
                            key: ValueKey('queue-$position-${track.path}'),
                            selected: selected,
                            leading: Icon(
                              selected
                                  ? Icons.graphic_eq_rounded
                                  : Icons.music_note_outlined,
                            ),
                            title: Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: _subtitle(track),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  track.durationLabel,
                                  style: theme.textTheme.labelSmall,
                                ),
                                ReorderableDragStartListener(
                                  index: listIndex,
                                  enabled: query.isEmpty,
                                  child: const Padding(
                                    padding: EdgeInsets.only(left: 8),
                                    child: Icon(
                                      Icons.drag_handle_rounded,
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            onTap: () => player.jumpTo(position),
                          );
                        },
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

  Widget? _subtitle(LocalTrack track) {
    final parts = [
      if (track.artist.isNotEmpty) track.artist,
      if (track.album.isNotEmpty) track.album,
    ];
    if (parts.isEmpty) return null;
    return Text(
      parts.join(' · '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
