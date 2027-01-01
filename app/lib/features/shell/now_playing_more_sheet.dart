import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../library/related_tracks_page.dart';
import '../library/track_actions.dart';
import '../library/track_metadata_actions.dart';
import '../shared/cover_art.dart';
import 'playback_actions.dart';
import 'player_source_sheet.dart';
import 'track_info_sheet.dart';

/// Opens the overflow menu for the currently playing track.
Future<void> showNowPlayingMoreSheet(BuildContext context, LocalTrack track) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _NowPlayingMoreSheet(track: track, hostContext: context),
  );
}

class _NowPlayingMoreSheet extends StatefulWidget {
  const _NowPlayingMoreSheet({required this.track, required this.hostContext});

  final LocalTrack track;
  final BuildContext hostContext;

  @override
  State<_NowPlayingMoreSheet> createState() => _NowPlayingMoreSheetState();
}

class _NowPlayingMoreSheetState extends State<_NowPlayingMoreSheet> {
  bool _downloading = false;

  void _closeAndRun(VoidCallback action) {
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.hostContext.mounted) action();
    });
  }

  Future<void> _download() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    final started = await downloadPlaybackTrack(
      widget.hostContext,
      widget.track,
    );
    if (!mounted) return;
    setState(() => _downloading = false);
    if (started) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final track = widget.track;
    final online = context.watch<OnlineController>();
    final library = context.watch<LibraryController>();
    final canDownload = canDownloadPlaybackTrack(online, track);
    final isFavorite =
        !track.isRemote && library.favorites.any((t) => t.path == track.path);
    final artist = track.artist.trim();
    final album = track.album.trim();
    final title = track.title.trim().isEmpty ? '未知曲目' : track.title.trim();
    final subtitle = [
      if (artist.isNotEmpty) artist,
      if (album.isNotEmpty) album,
      if (track.isRemote) '在线曲目' else '本地曲库',
    ].join(' · ');
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .78,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                child: Row(
                  children: [
                    QilvTrackCover(track: track, size: 52, radius: 14),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (subtitle.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.5,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (canDownload)
                ListTile(
                  leading: _downloading
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_rounded),
                  title: Text(_downloading ? '正在加入下载队列…' : '下载歌曲'),
                  subtitle: const Text('按当前音质保存到应用下载目录'),
                  onTap: _downloading ? null : _download,
                ),
              if (!track.isRemote) ...[
                ListTile(
                  leading: Icon(
                    isFavorite
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    color: isFavorite ? const Color(0xFFE88996) : null,
                  ),
                  title: Text(isFavorite ? '取消喜欢' : '喜欢'),
                  onTap: () =>
                      _closeAndRun(() => library.toggleFavorite(track)),
                ),
                ListTile(
                  leading: const Icon(Icons.playlist_add_rounded),
                  title: const Text('添加到歌单'),
                  onTap: () => _closeAndRun(
                    () => addTrackToPlaylist(widget.hostContext, track),
                  ),
                ),
              ],
              if (!track.isRemote)
                ListTile(
                  leading: const Icon(Icons.edit_note_rounded),
                  title: const Text('补全封面与校准信息'),
                  subtitle: const Text('修正歌名、歌手、专辑并补全封面'),
                  onTap: () => _closeAndRun(
                    () => editLocalTrackMetadata(widget.hostContext, track),
                  ),
                ),
              ListTile(
                leading: const Icon(Icons.info_outline_rounded),
                title: const Text('歌曲信息'),
                onTap: () => _closeAndRun(
                  () => showTrackInfoSheet(widget.hostContext, track),
                ),
              ),
              if (artist.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.person_outline_rounded),
                  title: const Text('查看歌手'),
                  subtitle: Text(artist),
                  onTap: () => _closeAndRun(
                    () => openArtistTracksPage(widget.hostContext, track),
                  ),
                ),
              if (album.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.album_outlined),
                  title: const Text('查看专辑'),
                  subtitle: Text(album),
                  onTap: () => _closeAndRun(
                    () => openAlbumTracksPage(widget.hostContext, track),
                  ),
                ),
              if (track.isRemote)
                ListTile(
                  leading: const Icon(Icons.tune_rounded),
                  title: const Text('音源与音质'),
                  subtitle: const Text('切换当前歌曲的音源或音质'),
                  onTap: () => _closeAndRun(
                    () => showPlayerSourceSheet(widget.hostContext),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
