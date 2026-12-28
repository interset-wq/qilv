import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../../theme/app_theme.dart';

class TrackRow extends StatelessWidget {
  const TrackRow({required this.track, required this.queue, super.key});

  final LocalTrack track;
  final List<LocalTrack> queue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final player = context.read<PlayerController>();
    final library = context.read<LibraryController>();
    return InkWell(
      onDoubleTap: () => player.playTrack(track, from: queue),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              height: 40,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: QilvColors.jade.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.graphic_eq_rounded,
                  color: QilvColors.jade.withValues(alpha: .9),
                  size: 19,
                ),
              ),
            ),
            const SizedBox(width: 13),
            IconButton(
              tooltip: '播放 ${track.title}',
              onPressed: () => player.playTrack(track, from: queue),
              icon: const Icon(Icons.play_arrow_rounded),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 3),
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    track.subtitle.isEmpty ? track.filename : track.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (MediaQuery.sizeOf(context).width > 650) ...[
              SizedBox(
                width: 70,
                child: Text(
                  track.format.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    letterSpacing: .08,
                  ),
                ),
              ),
              SizedBox(
                width: 76,
                child: Text(
                  track.sizeLabel,
                  textAlign: TextAlign.right,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            PopupMenuButton<int>(
              tooltip: '更多操作',
              icon: const Icon(Icons.more_horiz_rounded),
              onSelected: (value) async {
                if (value == 1) {
                  await library.toggleFavorite(track);
                } else if (value == 2) {
                  _choosePlaylist(context, track);
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 1,
                  child: Text(track.favorite ? '取消收藏' : '加入收藏'),
                ),
                const PopupMenuItem(value: 2, child: Text('加入歌单')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _choosePlaylist(BuildContext context, LocalTrack track) async {
    final library = context.read<LibraryController>();
    if (library.playlists.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('先创建一个歌单')));
      return;
    }
    final selected = await showModalBottomSheet<PlaylistInfo>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('添加到歌单')),
            for (final playlist in library.playlists)
              ListTile(
                leading: const Icon(Icons.queue_music_rounded),
                title: Text(playlist.name),
                subtitle: Text('${playlist.trackCount} 首曲目'),
                onTap: () => Navigator.pop(context, playlist),
              ),
          ],
        ),
      ),
    );
    if (selected == null || !context.mounted) return;
    await library.addToPlaylist(selected, track);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已加入「${selected.name}」')));
    }
  }
}
