import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/music_playlist.dart';
import '../../core/player_controller.dart';
import '../shared/cover_art.dart';
import '../shared/playlist_batch_page.dart';
import 'playlist_actions.dart';
import 'track_metadata_batch_actions.dart';
import 'track_organize_actions.dart';
import 'track_tag_actions.dart';
import '../../core/user_error.dart';

/// Opens the shared checkbox batch page for any local playlist-like view
/// (local playlist, favorites, recent, all songs, search results, queue).
Future<bool?> openLocalTracksBatchPage(
  BuildContext context, {
  required MusicPlaylist playlist,
  required List<LocalTrack> tracks,
}) {
  return Navigator.of(context, rootNavigator: true).push<bool>(
    MaterialPageRoute<bool>(
      builder: (_) => LocalTracksBatchPage(playlist: playlist, tracks: tracks),
    ),
  );
}

/// Opens the shared batch page for a local library list (all songs, favorites,
/// recent, or search results) using the same playlist semantics as detail pages.
Future<void> openLocalLibraryBatchPage(
  BuildContext context, {
  required List<LocalTrack> tracks,
  bool favorites = false,
  bool recent = false,
  String query = '',
}) async {
  if (tracks.isEmpty) return;
  final trimmed = query.trim();
  final MusicPlaylist playlist;
  if (trimmed.isNotEmpty) {
    playlist = MusicPlaylist.allTracks(tracks).copyWith(
      id: 'local:search:$trimmed',
      title: '搜索结果',
      sourceRef: PlaylistSourceRef(query: trimmed),
    );
  } else if (recent) {
    playlist = MusicPlaylist.recent(tracks);
  } else if (favorites) {
    playlist = MusicPlaylist.favorites(tracks);
  } else {
    playlist = MusicPlaylist.allTracks(tracks);
  }
  await openLocalTracksBatchPage(context, playlist: playlist, tracks: tracks);
}

/// Local playlist/collection adapter over the shared batch selection page.
class LocalTracksBatchPage extends StatelessWidget {
  const LocalTracksBatchPage({
    super.key,
    required this.playlist,
    required this.tracks,
  });

  final MusicPlaylist playlist;
  final List<LocalTrack> tracks;

  @override
  Widget build(BuildContext context) {
    return PlaylistBatchPage<LocalTrack>(
      items: tracks,
      describe: _describeTrack,
      actions: _actionsFor(playlist, tracks),
    );
  }
}

List<PlaylistBatchAction<LocalTrack>> _actionsFor(
  MusicPlaylist playlist,
  List<LocalTrack> tracks,
) {
  final caps = playlist.capabilities;
  final kind = playlist.kind;
  final localCollection = kind.isLocal;
  final favoritesView = kind == PlaylistKind.favorites;
  final playlistId = kind == PlaylistKind.local
      ? int.tryParse(playlist.sourceRef.collectionId)
      : null;
  final hasEditableMetadata = tracks.any(
    (track) => !track.isRemote && track.path.trim().isNotEmpty,
  );
  final hasWritableTracks = tracks.any(supportsLocalTagWriting);
  final hasOrganizableTracks = tracks.any(supportsLocalFileOrganize);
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
    if (localCollection)
      PlaylistBatchAction(
        icon: Icons.playlist_add_rounded,
        label: '加歌单',
        onRun: (actionContext, tracks) async {
          final localTracks = _localTracks(tracks);
          if (localTracks.isEmpty) {
            _toast(actionContext, '所选曲目没有本地文件，无法加入歌单');
            return false;
          }
          await addTracksToPlaylistAction(
            actionContext,
            tracks: localTracks,
            excludePlaylistId: playlistId,
          );
          return false;
        },
      ),
    if (localCollection)
      PlaylistBatchAction(
        icon: favoritesView
            ? Icons.favorite_border_rounded
            : Icons.favorite_rounded,
        label: favoritesView ? '取消收藏' : '收藏',
        onRun: (actionContext, tracks) async {
          final localTracks = _localTracks(tracks);
          if (localTracks.isEmpty) {
            _toast(actionContext, '所选曲目没有本地文件，无法收藏');
            return false;
          }
          try {
            final updated = await actionContext
                .read<LibraryController>()
                .setFavoriteTracks(localTracks, favorite: !favoritesView);
            if (actionContext.mounted) {
              _toast(
                actionContext,
                favoritesView ? '已取消收藏 $updated 首曲目' : '已收藏 $updated 首曲目',
              );
            }
            return favoritesView && updated > 0;
          } catch (error) {
            if (actionContext.mounted) {
              _toast(actionContext, '更新收藏失败：${friendlyError(error)}');
            }
            return false;
          }
        },
      ),
    if (localCollection && hasEditableMetadata)
      PlaylistBatchAction(
        icon: Icons.edit_note_rounded,
        label: '编辑信息',
        onRun: (actionContext, selected) async {
          await editLocalTracksMetadataBatch(actionContext, selected);
          return false;
        },
      ),
    if (localCollection && hasWritableTracks)
      PlaylistBatchAction(
        icon: Icons.sell_outlined,
        label: '写入标签',
        onRun: (actionContext, selected) async {
          await writeTrackTagsToFiles(actionContext, selected);
          return false;
        },
      ),
    if (localCollection && hasOrganizableTracks)
      PlaylistBatchAction(
        icon: Icons.drive_file_rename_outline_rounded,
        label: '整理文件',
        onRun: (actionContext, selected) async {
          await organizeLocalTrackFiles(actionContext, selected);
          return false;
        },
      ),
    if (playlistId != null && caps.canEdit)
      PlaylistBatchAction(
        icon: Icons.playlist_remove_rounded,
        label: '移出',
        onRun: (actionContext, tracks) async {
          try {
            final removed = await actionContext
                .read<LibraryController>()
                .removeTracksFromPlaylist(playlistId, tracks);
            if (actionContext.mounted) {
              _toast(
                actionContext,
                removed > 0 ? '已从歌单移出 $removed 首曲目' : '所选曲目已不在歌单中',
              );
            }
            return removed > 0;
          } catch (error) {
            if (actionContext.mounted) {
              _toast(actionContext, '移出歌单失败：${friendlyError(error)}');
            }
            return false;
          }
        },
      ),
  ];
}

List<LocalTrack> _localTracks(List<LocalTrack> tracks) => [
  for (final track in tracks)
    if (!track.isRemote && track.path.isNotEmpty) track,
];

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
