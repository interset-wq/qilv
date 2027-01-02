import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/settings_controller.dart';
import 'package:qilv/features/settings/settings_library_page.dart';
import 'package:qilv/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('settings library page removes roots only after confirmation', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(420, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const contentRoot =
        'content://com.android.providers.documents/tree/primary%3AMusic';
    var removed = false;
    final removeBodies = <String>[];
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/v1/library/summary') {
        return http.Response(
          jsonEncode({
            'trackCount': removed ? 0 : 2,
            'favoriteCount': 0,
            'rootCount': removed ? 1 : 2,
          }),
          200,
        );
      }
      if (path == '/api/v1/library/roots/remove') {
        removeBodies.add(request.body);
        removed = true;
        return http.Response(jsonEncode({'path': '/music', 'removed': 2}), 200);
      }
      if (path == '/api/v1/tracks' || path == '/api/v1/favorites') {
        return http.Response(jsonEncode({'tracks': <Object>[]}), 200);
      }
      if (path == '/api/v1/playlists') {
        return http.Response(jsonEncode({'playlists': <Object>[]}), 200);
      }
      if (path == '/api/v1/history') {
        return http.Response(jsonEncode({'entries': <Object>[]}), 200);
      }
      if (path == '/api/v1/library/roots') {
        return http.Response(
          jsonEncode({
            'roots': [
              if (!removed)
                {'path': '/music', 'addedAt': '2026-01-01T00:00:00Z'},
              {'path': contentRoot, 'addedAt': '2026-01-01T00:00:00Z'},
            ],
          }),
          200,
        );
      }
      return http.Response(jsonEncode(<String, dynamic>{}), 200);
    });
    final api = ApiClient(
      baseUrl: 'http://test.local',
      token: 'test',
      client: client,
    );
    final library = LibraryController(api)
      ..roots = const [
        LibraryRoot(path: '/music'),
        LibraryRoot(path: contentRoot),
      ];
    final settings = SettingsController();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<LibraryController>.value(value: library),
          ChangeNotifierProvider<SettingsController>.value(value: settings),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const SettingsLibraryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('/music'), findsOneWidget);
    expect(find.text('primary:Music'), findsOneWidget);
    expect(find.byTooltip('移除目录'), findsNWidgets(2));

    await tester.tap(find.byTooltip('移除目录').first);
    await tester.pumpAndSettle();
    expect(find.text('移除曲库目录？'), findsOneWidget);
    expect(find.textContaining('不会删除任何磁盘文件或 Android 文档'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(removeBodies, isEmpty);
    expect(library.roots, hasLength(2));

    await tester.tap(find.byTooltip('移除目录').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '移除目录'));
    await tester.pumpAndSettle();

    expect(removeBodies, hasLength(1));
    expect(jsonDecode(removeBodies.single), {'path': '/music'});
    expect(library.roots.map((root) => root.path), [contentRoot]);
    expect(find.text('/music'), findsNothing);
    expect(find.text('已移除目录，并从曲库移除 2 首曲目（文件未删除）'), findsOneWidget);
  });
}
