import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../library/track_metadata_actions.dart';
import '../shared/cover_art.dart';

/// Opens a compact song-information sheet for the current playback track.
Future<void> showTrackInfoSheet(BuildContext context, LocalTrack track) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _TrackInfoSheet(track: track, hostContext: context),
  );
}

class _TrackInfoSheet extends StatelessWidget {
  const _TrackInfoSheet({required this.track, required this.hostContext});

  final LocalTrack track;
  final BuildContext hostContext;

  String _sourceName(BuildContext context) {
    if (!track.isRemote) return '本地曲库';
    final sourceId = track.remoteSource.trim();
    if (sourceId.isEmpty) return '在线音源';
    try {
      return context.read<OnlineController>().sourceById(sourceId)?.name ??
          sourceId;
    } catch (_) {
      return sourceId;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final source = _sourceName(context);
    final artist = track.artist.trim();
    final album = track.album.trim();
    final format = track.format.trim().isEmpty
        ? (track.isRemote ? '在线流' : '未知格式')
        : track.format.trim().toUpperCase();
    final details = <(String, String)>[
      ('歌手', artist.isEmpty ? '未知歌手' : artist),
      ('专辑', album.isEmpty ? '未知专辑' : album),
      ('来源', source),
      ('格式', format),
      ('时长', track.duration > 0 ? track.durationLabel : '未知'),
      if (track.size > 0) ('文件大小', track.sizeLabel),
      if (track.isRemote && track.remoteId.isNotEmpty)
        ('在线曲目 ID', track.remoteId)
      else if (!track.isRemote && track.filename.isNotEmpty)
        ('文件名', track.filename),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                QilvTrackCover(track: track, size: 70, radius: 18),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title.trim().isEmpty ? '未知曲目' : track.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        [
                          if (artist.isNotEmpty) artist,
                          if (album.isNotEmpty) album,
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: theme.dividerColor),
            const SizedBox(height: 6),
            for (final item in details)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 78,
                      child: Text(
                        item.$1,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      child: SelectableText(
                        item.$2,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                if (!track.isRemote)
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (hostContext.mounted) {
                          editLocalTrackMetadata(hostContext, track);
                        }
                      });
                    },
                    icon: const Icon(Icons.edit_note_rounded, size: 18),
                    label: const Text('补全封面与校准信息'),
                  ),
                TextButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('关闭'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
