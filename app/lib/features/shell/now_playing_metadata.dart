import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../library/related_tracks_page.dart';
import 'track_info_sheet.dart';

/// Centered title, artist, and album block shown on the now-playing page.
/// Tapping the title opens track details; tapping the artist or album opens a
/// full-screen related-tracks page.
class NowPlayingMetadata extends StatelessWidget {
  const NowPlayingMetadata({super.key, required this.track});

  final LocalTrack track;

  @override
  Widget build(BuildContext context) {
    final title = track.title.trim();
    final artist = track.artist.trim();
    final album = track.album.trim();
    final subColor = Colors.white.withValues(alpha: .68);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MetadataTap(
          tooltip: '歌曲信息',
          semanticsLabel: '查看歌曲信息：${title.isEmpty ? '未知曲目' : title}',
          onTap: () => showTrackInfoSheet(context, track),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    title.isEmpty ? '未知曲目' : title,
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
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: Colors.white.withValues(alpha: .42),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 3),
        _MetadataTap(
          tooltip: artist.isEmpty ? null : '查看歌手',
          semanticsLabel: artist.isEmpty ? '未知歌手' : '查看歌手：$artist',
          onTap: artist.isEmpty
              ? null
              : () => openArtistTracksPage(context, track),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    artist.isEmpty ? '未知歌手' : artist,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: subColor,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (artist.isNotEmpty) ...[
                  const SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 17,
                    color: Colors.white.withValues(alpha: .42),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 1),
        _MetadataTap(
          tooltip: album.isEmpty ? null : '查看专辑',
          semanticsLabel: album.isEmpty ? '未知专辑' : '查看专辑：$album',
          onTap: album.isEmpty
              ? null
              : () => openAlbumTracksPage(context, track),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.album_outlined,
                  size: 14,
                  color: Colors.white.withValues(alpha: .42),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    album.isEmpty ? '未知专辑' : '专辑 · $album',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .52),
                      fontSize: 12.5,
                    ),
                  ),
                ),
                if (album.isNotEmpty) ...[
                  const SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: Colors.white.withValues(alpha: .35),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MetadataTap extends StatelessWidget {
  const _MetadataTap({
    required this.semanticsLabel,
    required this.onTap,
    required this.child,
    this.tooltip,
  });

  final String semanticsLabel;
  final VoidCallback? onTap;
  final Widget child;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    Widget content = Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: child,
        ),
      ),
    );
    if (tooltip != null) content = Tooltip(message: tooltip!, child: content);
    return Semantics(
      button: onTap != null,
      label: semanticsLabel,
      child: content,
    );
  }
}
