import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../../theme/app_theme.dart';
import '../../theme/qilv_art.dart';
import '../library/related_tracks_page.dart';
import 'track_meta_link.dart';
import '../shared/state_views.dart';
import 'now_playing_sheet.dart';
import '../shared/cover_art.dart';

/// Opens the play queue sheet above the current shell content.
Future<void> showQueueSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useRootNavigator: true,
    builder: (_) => const _QueueSheet(),
  );
}

class PlayerBar extends StatelessWidget {
  const PlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerController>(
      builder: (context, player, _) {
        final track = player.current;
        if (track == null) return const SizedBox.shrink();
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (player.error != null) _errorBanner(context, player),
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 640) {
                  return _compactPlayer(context, player, track);
                }
                return Container(
                  height: 86,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    border: Border(
                      top: BorderSide(color: Theme.of(context).dividerColor),
                    ),
                  ),
                  child: _fullPlayer(context, player, track),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _compactPlayer(
    BuildContext context,
    PlayerController player,
    LocalTrack track,
  ) {
    final total = player.duration > Duration.zero
        ? player.duration
        : Duration(seconds: track.duration);
    final totalMs = total.inMilliseconds;
    final progress = totalMs <= 0
        ? 0.0
        : (player.position.inMilliseconds / totalMs).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      child: Material(
        color: QilvColors.ink,
        borderRadius: BorderRadius.circular(19),
        clipBehavior: Clip.antiAlias,
        elevation: 3,
        shadowColor: Colors.black.withValues(alpha: .28),
        child: Stack(
          children: [
            SizedBox(
              height: 60,
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => NowPlayingScope.maybeOf(context)?.open(),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
                        child: _compactTrackInfo(context, track),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: player.playing ? '暂停' : '播放',
                    onPressed: player.toggle,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: QilvColors.ink,
                      fixedSize: const Size.square(38),
                      padding: EdgeInsets.zero,
                    ),
                    icon: Icon(
                      player.playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Material(
                      color: Colors.white.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => showQueueSheet(context),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 7,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.queue_music_rounded,
                                size: 19,
                                color: Colors.white.withValues(alpha: .86),
                              ),
                              if (player.queue.isNotEmpty) ...[
                                const SizedBox(width: 3),
                                Text(
                                  '${player.queue.length}',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: .72),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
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
              child: LinearProgressIndicator(
                value: progress.toDouble(),
                minHeight: 2,
                backgroundColor: Colors.white.withValues(alpha: .1),
                color: const Color(0xFF73D0BE),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _compactTrackInfo(BuildContext context, LocalTrack track) {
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
                    style: const TextStyle(
                      color: Colors.white,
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
                      color: Colors.white.withValues(alpha: .62),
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

  Widget _fullPlayer(
    BuildContext context,
    PlayerController player,
    LocalTrack track,
  ) {
    final total = player.duration > Duration.zero
        ? player.duration
        : Duration(seconds: track.duration);
    final totalMs = total.inMilliseconds;
    final currentMs = player.position.inMilliseconds;
    final progress = totalMs <= 0 ? 0.0 : (currentMs / totalMs).clamp(0.0, 1.0);
    return Row(
      children: [
        Expanded(flex: 3, child: _trackInfo(context, track, compact: false)),
        const SizedBox(width: 16),
        Expanded(
          flex: 4,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _control(
                    context,
                    player,
                    player.toggleShuffle,
                    player.shuffle ? '关闭随机播放' : '随机播放',
                    icon: Icons.shuffle_rounded,
                    active: player.shuffle,
                  ),
                  const SizedBox(width: 4),
                  _control(
                    context,
                    player,
                    player.previous,
                    '上一首',
                    icon: Icons.skip_previous_rounded,
                    size: 21,
                  ),
                  const SizedBox(width: 6),
                  _playButton(context, player, size: 38),
                  const SizedBox(width: 6),
                  _control(
                    context,
                    player,
                    player.next,
                    '下一首',
                    icon: Icons.skip_next_rounded,
                    size: 21,
                  ),
                  const SizedBox(width: 4),
                  _control(
                    context,
                    player,
                    player.cycleRepeat,
                    _repeatTooltip(player.repeat),
                    icon: _repeatIcon(player.repeat),
                    active: player.repeat != PlaybackRepeat.off,
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  SizedBox(
                    width: 34,
                    child: Text(
                      _formatDuration(player.position),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Semantics(
                      label: '播放进度',
                      child: SizedBox(
                        height: 22,
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 5,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 9,
                            ),
                          ),
                          child: Slider(
                            value: progress.toDouble(),
                            padding: EdgeInsets.zero,
                            semanticFormatterCallback: (value) =>
                                _formatDuration(
                                  Duration(
                                    milliseconds: (value * totalMs).round(),
                                  ),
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
                    ),
                  ),
                  SizedBox(
                    width: 34,
                    child: Text(
                      _formatDuration(total),
                      textAlign: TextAlign.right,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        _queueButton(context, player, compact: false),
      ],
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

  Widget _trackInfo(
    BuildContext context,
    LocalTrack track, {
    required bool compact,
  }) {
    final theme = Theme.of(context);
    final artist = track.artist.trim();
    final album = track.album.trim();
    final linkStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: compact ? 11 : 10.5,
      color: theme.colorScheme.onSurfaceVariant,
    );
    final title = Text(
      track.title.isEmpty ? '未知曲目' : track.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontSize: compact ? 12 : 12.5,
        fontWeight: FontWeight.w600,
        color: theme.colorScheme.onSurface,
      ),
    );
    return Semantics(
      label:
          '当前播放：${track.title}'
          '${artist.isEmpty ? '' : '，$artist'}',
      child: ExcludeSemantics(
        child: Row(
          children: [
            Tooltip(
              message: '打开播放页',
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => NowPlayingScope.maybeOf(context)?.open(),
                  child: QilvTrackCover(track: track, size: compact ? 44 : 43),
                ),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Tooltip(
                    message: '打开播放页',
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(5),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => NowPlayingScope.maybeOf(context)?.open(),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 1),
                          child: title,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (artist.isEmpty && album.isEmpty)
                    Text(
                      track.isRemote ? '在线曲目' : '本地曲目',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: linkStyle,
                    )
                  else
                    Row(
                      children: [
                        if (artist.isNotEmpty)
                          Flexible(
                            child: TrackMetaLink(
                              tooltip: '查看歌手：$artist',
                              text: artist,
                              style: linkStyle,
                              onTap: () => openArtistTracksPage(context, track),
                            ),
                          ),
                        if (artist.isNotEmpty && album.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: Text('·', style: linkStyle),
                          ),
                        if (album.isNotEmpty)
                          Flexible(
                            child: TrackMetaLink(
                              tooltip: '查看专辑：$album',
                              text: album,
                              style: linkStyle,
                              onTap: () => openAlbumTracksPage(context, track),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _control(
    BuildContext context,
    PlayerController player,
    VoidCallback onPressed,
    String tooltip, {
    IconData? icon,
    bool active = false,
    double size = 18,
  }) {
    final theme = Theme.of(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: size),
      color: active
          ? theme.colorScheme.primary
          : theme.colorScheme.onSurfaceVariant,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
    );
  }

  Widget _playButton(
    BuildContext context,
    PlayerController player, {
    required double size,
  }) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return IconButton.filled(
      tooltip: player.playing ? '暂停' : '播放',
      onPressed: player.toggle,
      style: IconButton.styleFrom(
        backgroundColor: dark ? theme.colorScheme.primary : QilvColors.ink,
        foregroundColor: dark ? const Color(0xFF0D211E) : Colors.white,
        fixedSize: Size.square(size),
        minimumSize: Size.square(size),
        padding: EdgeInsets.zero,
      ),
      icon: Icon(
        player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
        size: size * .47,
      ),
    );
  }

  Widget _queueButton(
    BuildContext context,
    PlayerController player, {
    required bool compact,
  }) {
    final theme = Theme.of(context);
    final count = player.queue.length;
    return Tooltip(
      message: '播放队列',
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: theme.dividerColor),
        ),
        child: InkWell(
          onTap: () => showQueueSheet(context),
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: compact ? 40 : 36,
              minWidth: compact ? 42 : 38,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.queue_music_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 6),
                    Text(
                      '播放队列',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (count > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      constraints: const BoxConstraints(minWidth: 18),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '$count',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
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
        padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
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
        final maxHeight = MediaQuery.sizeOf(context).height * .78;
        final query = _query.trim().toLowerCase();
        final filtered = <int>[
          for (var i = 0; i < player.queue.length; i++)
            if (query.isEmpty ||
                player.queue[i].title.toLowerCase().contains(query) ||
                player.queue[i].artist.toLowerCase().contains(query) ||
                player.queue[i].album.toLowerCase().contains(query))
              i,
        ];
        final current = player.current;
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
                    padding: const EdgeInsets.fromLTRB(20, 0, 12, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '正在播放',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    '播放队列',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${player.queue.length} 首',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: player.shuffle ? '关闭随机播放' : '随机播放',
                          onPressed: player.toggleShuffle,
                          color: player.shuffle
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                          icon: const Icon(Icons.shuffle_rounded),
                        ),
                        IconButton(
                          tooltip: PlayerBar._repeatTooltip(player.repeat),
                          onPressed: player.cycleRepeat,
                          color: player.repeat == PlaybackRepeat.off
                              ? theme.colorScheme.onSurfaceVariant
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
                  if (current != null) _nowPlaying(context, current),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: TextField(
                      onChanged: (value) => setState(() => _query = value),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search_rounded, size: 19),
                        hintText: '在队列中搜索歌曲/歌手/专辑',
                        isDense: true,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Row(
                      children: [
                        Text(
                          '接下来',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '点击曲目切换播放',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (player.queue.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: QilvEmptyState(
                        icon: Icons.queue_music_rounded,
                        title: '播放队列为空',
                        message: '从曲库或发现页播放一首歌，队列会出现在这里。',
                      ),
                    )
                  else if (filtered.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: QilvEmptyState(
                        icon: Icons.search_off_rounded,
                        title: '队列中没有匹配的歌曲',
                      ),
                    )
                  else
                    Flexible(
                      child: ReorderableListView.builder(
                        shrinkWrap: true,
                        buildDefaultDragHandles: false,
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                        itemCount: filtered.length,
                        onReorderItem: (oldPosition, newPosition) {
                          if (query.isNotEmpty) return;
                          player.reorderQueue(oldPosition, newPosition);
                        },
                        itemBuilder: (context, listIndex) {
                          final position = filtered[listIndex];
                          final track = player.queue[position];
                          final selected = position == player.index;
                          return Container(
                            key: ValueKey('queue-$position-${track.path}'),
                            margin: const EdgeInsets.symmetric(vertical: 1),
                            decoration: BoxDecoration(
                              color: selected
                                  ? theme.colorScheme.primaryContainer
                                        .withValues(alpha: .65)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 2,
                              ),
                              leading: QilvTrackCover(
                                track: track,
                                size: 38,
                                radius: 10,
                              ),
                              title: Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: selected
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.onSurface,
                                ),
                              ),
                              subtitle: _subtitle(track),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (selected)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: Icon(
                                        Icons.graphic_eq_rounded,
                                        size: 16,
                                        color: theme.colorScheme.primary,
                                      ),
                                    ),
                                  Text(
                                    track.durationLabel,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontSize: 10,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  if (query.isEmpty)
                                    ReorderableDragStartListener(
                                      index: listIndex,
                                      child: Padding(
                                        padding: const EdgeInsets.only(left: 8),
                                        child: Icon(
                                          Icons.drag_handle_rounded,
                                          size: 20,
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              onTap: () => player.jumpTo(position),
                            ),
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

  Widget _nowPlaying(BuildContext context, LocalTrack track) {
    final theme = Theme.of(context);
    final subtitle = [
      if (track.artist.isNotEmpty) track.artist,
      if (track.album.isNotEmpty) track.album,
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: .62),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: QilvColors.jade.withValues(alpha: .25)),
      ),
      child: Row(
        children: [
          QilvTrackCover(track: track, size: 42, radius: 11),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '正在播放',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          const QilvWaveBars(bars: 6, height: 20),
        ],
      ),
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
      style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
    );
  }
}
