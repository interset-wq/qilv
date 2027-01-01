import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CatalogApi extends ApiClient {
  _CatalogApi() : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  @override
  Future<SourceCatalog> sourceCatalog() async => const SourceCatalog(
    sources: [
      MusicSource(id: 'netease', name: '网易云音乐', search: true),
      MusicSource(id: 'qq', name: 'QQ 音乐', search: true),
      MusicSource(id: 'kugou', name: '酷狗音乐', search: true),
    ],
    online: OnlineState(enabled: true, acceptedAt: 'now', notice: 'notice'),
  );

  @override
  Future<List<DownloadJob>> downloads() async => const [];
}

void main() {
  test('source enable state and priority persist across reloads', () async {
    SharedPreferences.setMockInitialValues({});
    final api = _CatalogApi();
    final online = OnlineController(api);
    await online.load();
    expect(online.orderedSources.map((source) => source.id), [
      'netease',
      'qq',
      'kugou',
    ]);
    expect(online.activeSourceIds, ['netease', 'qq', 'kugou']);

    await online.setSourceEnabled('qq', false);
    expect(online.isSourceEnabled('qq'), isFalse);
    expect(online.activeSourceIds, ['netease', 'kugou']);

    await online.moveSourcePriority('kugou', -1);
    expect(online.orderedSources.map((source) => source.id), [
      'netease',
      'kugou',
      'qq',
    ]);
    await online.moveSourcePriority('kugou', -1);
    expect(online.orderedSources.map((source) => source.id), [
      'kugou',
      'netease',
      'qq',
    ]);
    expect(online.activeSourceIds, ['kugou', 'netease']);

    final reloaded = OnlineController(api);
    await reloaded.load();
    expect(reloaded.orderedSources.map((source) => source.id), [
      'kugou',
      'netease',
      'qq',
    ]);
    expect(reloaded.isSourceEnabled('qq'), isFalse);
    expect(reloaded.activeSourceIds, ['kugou', 'netease']);

    await reloaded.setSourcePriority(['netease']);
    expect(reloaded.orderedSources.map((source) => source.id), [
      'netease',
      'kugou',
      'qq',
    ]);
  });
}
