import 'package:material_ui/material_ui.dart';

import '../../core/artist_names.dart';
import '../../core/models.dart';
import '../library/related_tracks_page.dart';

/// Centered title, artist, and album block shown on the now-playing page.
/// Tapping the title searches for songs with the same name; each artist name
/// and the album open their full-screen related-tracks page.
class NowPlayingMetadata extends StatelessWidget {
  const NowPlayingMetadata({super.key, required this.track});

  final LocalTrack track;

  @override
  Widget build(BuildContext context) {
    final title = track.title.trim();
    final artist = track.artist.trim();
    final artists = splitArtistNames(artist);
    final album = track.album.trim();
    final subColor = Colors.white.withValues(alpha: .68);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MetadataTap(
          tooltip: title.isEmpty ? null : '搜索同名歌曲：$title',
          semanticsLabel: title.isEmpty ? '未知曲目' : '搜索同名歌曲：$title',
          onTap: title.isEmpty
              ? null
              : () => openTitleTracksPage(context, track),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
        ),
        const SizedBox(height: 3),
        if (artists.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text(
              '未知歌手',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: subColor,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 2,
              children: [
                for (var i = 0; i < artists.length; i++) ...[
                  if (i > 0)
                    Text(
                      ' / ',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .38),
                        fontSize: 13,
                      ),
                    ),
                  _ArtistLink(
                    name: artists[i],
                    style: TextStyle(
                      color: subColor,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                    onTap: () => openArtistTracksPage(
                      context,
                      track,
                      artist: artists[i],
                    ),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 1),
        _MetadataTap(
          tooltip: album.isEmpty ? null : '查看专辑：$album',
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
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ArtistLink extends StatelessWidget {
  const _ArtistLink({
    required this.name,
    required this.style,
    required this.onTap,
  });

  final String name;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '查看歌手：$name',
      child: Semantics(
        button: true,
        label: '查看歌手：$name',
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
          ),
        ),
      ),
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
