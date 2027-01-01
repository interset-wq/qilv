import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/music_playlist.dart';
import '../shared/playlist_batch_page.dart';
import 'online_common.dart';

/// Opens the batch selection page for a remote playlist, album, or chart.
Future<void> openCollectionBatchPage(
  BuildContext context, {
  required MusicPlaylist playlist,
  required List<RemoteTrack> songs,
}) async {
  await Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => CollectionBatchPage(playlist: playlist, songs: songs),
    ),
  );
}

/// Remote collection adapter over the shared checkbox batch selection page.
class CollectionBatchPage extends StatelessWidget {
  const CollectionBatchPage({
    super.key,
    required this.playlist,
    required this.songs,
  });

  final MusicPlaylist playlist;
  final List<RemoteTrack> songs;

  @override
  Widget build(BuildContext context) {
    return PlaylistBatchPage<RemoteTrack>(
      items: songs,
      describe: _describeTrack,
      actions: _actionsFor(playlist),
    );
  }
}

List<PlaylistBatchAction<RemoteTrack>> _actionsFor(MusicPlaylist playlist) {
  final caps = playlist.capabilities;
  return [
    if (caps.canEnqueue)
      PlaylistBatchAction(
        icon: Icons.queue_music_rounded,
        label: '入队',
        onRun: (actionContext, tracks) async {
          await enqueueRemoteTracks(actionContext, tracks);
          return false;
        },
      ),
    if (caps.canImport)
      PlaylistBatchAction(
        icon: Icons.playlist_add_rounded,
        label: '导入',
        onRun: (actionContext, tracks) async {
          await importRemoteCollection(
            actionContext,
            name: playlist.title,
            tracks: tracks,
          );
          return false;
        },
      ),
    if (caps.canDownload)
      PlaylistBatchAction(
        icon: Icons.download_rounded,
        label: '下载',
        onRun: (actionContext, tracks) async {
          await downloadRemoteTracks(actionContext, tracks);
          return false;
        },
      ),
  ];
}

PlaylistBatchItemData _describeTrack(RemoteTrack track) {
  final subtitle = [
    track.artist,
    track.album,
  ].where((value) => value.trim().isNotEmpty).join(' · ');
  return PlaylistBatchItemData(
    title: track.name,
    subtitle: subtitle,
    duration: _durationLabel(track.duration),
    coverSeed: track.id.isNotEmpty ? track.id : track.name,
    coverUrl: track.cover,
    source: track.source,
  );
}

String _durationLabel(int seconds) {
  if (seconds <= 0) return '';
  final minutes = seconds ~/ 60;
  final remain = seconds % 60;
  return '$minutes:${remain.toString().padLeft(2, '0')}';
}
