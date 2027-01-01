import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:qilv/features/shell/track_info_sheet.dart';

const _localTrack = LocalTrack(
  path: '/music/夜曲.mp3',
  title: '夜曲',
  artist: '周杰伦',
  album: '十一月的萧邦',
  format: 'mp3',
  size: 1024,
  duration: 225,
  favorite: false,
);

void main() {
  testWidgets('track info sheet offers calibration for local tracks', (
    tester,
  ) async {
    final api = ApiClient(baseUrl: 'http://127.0.0.1:1', token: 'test');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<OnlineController>.value(
            value: OnlineController(api),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => showTrackInfoSheet(context, _localTrack),
                  child: const Text('打开信息'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开信息'));
    await tester.pumpAndSettle();

    expect(find.text('本地曲库'), findsOneWidget);
    expect(find.text('夜曲.mp3'), findsOneWidget);
    expect(find.text('补全封面与校准信息'), findsOneWidget);
    expect(find.text('关闭'), findsOneWidget);
  });
}
