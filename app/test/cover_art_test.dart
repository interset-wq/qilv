import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/features/shared/cover_art.dart';
import 'package:qilv/theme/qilv_art.dart';

void main() {
  test('track artwork uses explicit cover or remote payload fallback', () {
    const local = LocalTrack(
      path: '/music/a.flac',
      title: 'A',
      artist: '',
      album: '',
      format: 'flac',
      size: 1,
      duration: 1,
      favorite: false,
      cover: '/api/v1/tracks/cover?path=%2Fmusic%2Fa.flac',
    );
    expect(trackCoverUrl(local), '/api/v1/tracks/cover?path=%2Fmusic%2Fa.flac');

    const remote = LocalTrack(
      path: '',
      title: 'Remote',
      artist: '',
      album: '',
      format: 'mp3',
      size: 0,
      duration: 1,
      favorite: false,
      remoteSource: 'netease',
      remoteId: '42',
      remotePayload: {'cover': 'https://example.invalid/cover.jpg'},
    );
    expect(trackCoverUrl(remote), 'https://example.invalid/cover.jpg');
  });

  test('local track cover round-trips through json', () {
    const track = LocalTrack(
      path: '/music/a.flac',
      title: 'A',
      artist: 'Artist',
      album: 'Album',
      format: 'flac',
      size: 10,
      duration: 200,
      favorite: false,
      cover: '/api/v1/tracks/cover?path=%2Fmusic%2Fa.flac',
    );
    final restored = LocalTrack.fromJson(track.toJson());
    expect(restored.cover, track.cover);
  });

  testWidgets('cover art falls back to a brand-logo placeholder tile', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: QilvCoverArt(seed: 'fallback', size: 48)),
      ),
    );
    await tester.pump();
    final tile = find.byType(QilvCoverTile);
    expect(tile, findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(
      find.descendant(of: tile, matching: find.byType(DecoratedBox)),
      findsNothing,
    );
    final background = tester.widget<ColoredBox>(
      find.descendant(of: tile, matching: find.byType(ColoredBox)),
    );
    expect(background.color.computeLuminance(), greaterThan(.5));
  });
}
