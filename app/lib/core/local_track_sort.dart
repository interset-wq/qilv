import 'models.dart';

/// Sort orders available for local library song lists.
enum LocalTrackSort {
  defaultOrder,
  title,
  artist,
  album,
  durationDesc,
  sizeDesc;

  String get label => switch (this) {
    LocalTrackSort.defaultOrder => '默认排序',
    LocalTrackSort.title => '按标题',
    LocalTrackSort.artist => '按歌手',
    LocalTrackSort.album => '按专辑',
    LocalTrackSort.durationDesc => '按时长（长到短）',
    LocalTrackSort.sizeDesc => '按大小（大到小）',
  };
}

/// Returns a sorted copy of [tracks]. The default order preserves the source
/// order returned by the library API.
List<LocalTrack> sortLocalTracks(
  Iterable<LocalTrack> tracks,
  LocalTrackSort order,
) {
  final list = List<LocalTrack>.of(tracks);
  if (order == LocalTrackSort.defaultOrder) return list;
  int compareText(String a, String b) =>
      a.trim().toLowerCase().compareTo(b.trim().toLowerCase());
  int compareTitle(LocalTrack a, LocalTrack b) {
    final byTitle = compareText(a.title, b.title);
    if (byTitle != 0) return byTitle;
    final byArtist = compareText(a.artist, b.artist);
    if (byArtist != 0) return byArtist;
    return compareText(a.path, b.path);
  }

  list.sort((a, b) {
    switch (order) {
      case LocalTrackSort.defaultOrder:
        return 0;
      case LocalTrackSort.title:
        return compareTitle(a, b);
      case LocalTrackSort.artist:
        final byArtist = compareText(a.artist, b.artist);
        if (byArtist != 0) return byArtist;
        final byAlbum = compareText(a.album, b.album);
        if (byAlbum != 0) return byAlbum;
        return compareTitle(a, b);
      case LocalTrackSort.album:
        final byAlbum = compareText(a.album, b.album);
        if (byAlbum != 0) return byAlbum;
        final byArtist = compareText(a.artist, b.artist);
        if (byArtist != 0) return byArtist;
        return compareTitle(a, b);
      case LocalTrackSort.durationDesc:
        final byDuration = b.duration.compareTo(a.duration);
        if (byDuration != 0) return byDuration;
        return compareTitle(a, b);
      case LocalTrackSort.sizeDesc:
        final bySize = b.size.compareTo(a.size);
        if (bySize != 0) return bySize;
        return compareTitle(a, b);
    }
  });
  return list;
}
