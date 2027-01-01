import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/music_playlist.dart';
import '../../core/player_controller.dart';
import '../shared/cover_art.dart';
import '../shared/playlist_batch_page.dart';
import 'playlist_actions.dart';

/// Opens the shared checkbox batch page for a local playlist.
Future<bool?> openLocalPlaylistBatchPage(
  BuildContext context, {
  required PlaylistInfo playlist,
  required MusicPlaylist viewPlaylist,
  required List<LocalTrack> tracks,
}) {
  return Navigator.of(context, rootNavigator: true).push<bool>(
    MaterialPageRoute<bool>(
      builder: (_) => LocalPlaylistBatchPage(
        playlist: playlist,
        viewPlaylist: viewPlaylist,
        tracks: tracks,
      ),
    ),
  );
}

/// Local playlist adapter over the shared checkbox batch selection page.
class LocalPlaylistBatchPage extends StatelessWidget {
  const LocalPlaylistBatchPage({
    super.key,
    required this.playlist,
    required this.viewPlaylist,
    required this.tracks,
  });

  final PlaylistInfo playlist;
  final MusicPlaylist viewPlaylist;
  final List<LocalTrack> tracks;

  @override
  Widget build(BuildContext context) {
    return PlaylistBatchPage<LocalTrack>(
      items: tracks,
      describe: _describeTrack,
      actions: _actionsFor(playlist, viewPlaylist),
    );
  }
}

List<PlaylistBatchAction<LocalTrack>> _actionsFor(
  PlaylistInfo playlist,
  MusicPlaylist viewPlaylist,
) {
  final caps = viewPlaylist.capabilities;
  return [
    if (caps.canEnqueue)
      PlaylistBatchAction(
        icon: Icons.queue_music_rounded,
        label: '入队',
        onRun: (actionContext, tracks) async {
          await actionContext.read<PlayerController>().addToQueue(tracks);
          if (actionContext.mounted) {
            _toast(actionContext, '已加入播放队列：${tracks.length} 首');
          }
          return false;
        },
      ),
    if (caps.canEdit)
      PlaylistBatchAction(
        icon: Icons.playlist_add_rounded,
        label: '加歌单',
        onRun: (actionContext, tracks) async {
          await addTracksToPlaylistAction(
            actionContext,
            tracks: tracks,
            excludePlaylistId: playlist.id,
          );
          return false;
        },
      ),
    if (caps.canEdit)
      PlaylistBatchAction(
        icon: Icons.playlist_remove_rounded,
        label: '移出',
        onRun: (actionContext, tracks) async {
          try {
            final removed = await actionContext
                .read<LibraryController>()
                .removeTracksFromPlaylist(playlist.id, tracks);
            if (actionContext.mounted) {
              _toast(
                actionContext,
                removed > 0 ? '已从歌单移出 $removed 首曲目' : '所选曲目已不在歌单中',
              );
            }
            return removed > 0;
          } catch (error) {
            if (actionContext.mounted) {
              _toast(actionContext, '移出歌单失败：$error');
            }
            return false;
          }
        },
      ),
  ];
}

PlaylistBatchItemData _describeTrack(LocalTrack track) {
  return PlaylistBatchItemData(
    title: track.title,
    subtitle: track.subtitle.isEmpty ? track.filename : track.subtitle,
    duration: track.duration > 0 ? track.durationLabel : '',
    coverSeed: track.path.isNotEmpty ? track.path : track.title,
    coverUrl: trackCoverUrl(track),
  );
}

void _toast(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
