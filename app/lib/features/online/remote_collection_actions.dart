import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/music_playlist.dart';
import 'online_common.dart';

/// Formats large play counts into compact Chinese 万/亿 units.
String formatCompactCount(int value) {
  if (value <= 0) return '0';
  if (value < 10000) return '$value';
  if (value < 100000000) return '${_trimDecimal(value / 10000)}万';
  return '${_trimDecimal(value / 100000000)}亿';
}

String _trimDecimal(double value) {
  final formatted = value.toStringAsFixed(1);
  return formatted.endsWith('.0')
      ? formatted.substring(0, formatted.length - 2)
      : formatted;
}

/// Opens the batch action sheet for a remote playlist, album, or chart.
Future<void> showRemoteCollectionBatchActions(
  BuildContext context, {
  required MusicPlaylist playlist,
  required List<RemoteTrack> songs,
}) async {
  if (songs.isEmpty) return;
  final caps = playlist.capabilities;
  if (!caps.canEnqueue && !caps.canImport && !caps.canDownload) return;
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '批量操作',
                    style: Theme.of(sheetContext).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '共 ${songs.length} 首曲目',
                    style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                      color: Theme.of(sheetContext)
                          .colorScheme
                          .onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (caps.canEnqueue)
              ListTile(
                leading: const Icon(Icons.queue_music_rounded),
                title: const Text('加入播放队列'),
                subtitle: const Text('保留当前播放，继续追加这些曲目'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  enqueueRemoteTracks(context, songs);
                },
              ),
            if (caps.canImport)
              ListTile(
                leading: const Icon(Icons.playlist_add_rounded),
                title: const Text('导入为本地歌单'),
                subtitle: const Text('创建本地歌单并按音源能力下载曲目'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  importRemoteCollection(
                    context,
                    name: playlist.title,
                    tracks: songs,
                  );
                },
              ),
            if (caps.canDownload)
              ListTile(
                leading: const Icon(Icons.download_rounded),
                title: const Text('下载全部'),
                subtitle: const Text('将全部曲目加入下载队列'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  downloadRemoteTracks(context, songs);
                },
              ),
          ],
        ),
      ),
    ),
  );
}
