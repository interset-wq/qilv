import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/library_controller.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/play_history.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeApiClient extends ApiClient {
  _FakeApiClient({this.existingTracks = const []})
    : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  final List<LocalTrack> existingTracks;
  int scanCalls = 0;

  @override
  Future<List<LocalTrack>> tracks({String query = ''}) async => existingTracks;

  @override
  Future<List<LocalTrack>> favorites() async => const [];

  @override
  Future<List<LibraryRoot>> roots() async => const [];

  @override
  Future<List<PlaylistInfo>> playlists() async => const [];

  @override
  Future<List<PlayHistoryEntry>> playHistory({int limit = 50}) async =>
      const [];

  @override
  Future<int> scan(String path) async {
    scanCalls++;
    return 0;
  }
}

void main() {
  test('skips automatic scan when completion was already persisted', () async {
    SharedPreferences.setMockInitialValues({
      'library.autoScan.completed.v1': true,
    });
    final api = _FakeApiClient();
    final controller = LibraryController(api);
    await controller.load();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(api.scanCalls, 0);
  });

  test('existing library persists completion and skips scan', () async {
    SharedPreferences.setMockInitialValues({});
    final api = _FakeApiClient(
      existingTracks: const [
        LocalTrack(
          path: '/music/one.mp3',
          title: 'One',
          artist: 'Artist',
          album: 'Album',
          format: 'mp3',
          size: 100,
          duration: 100,
          favorite: false,
        ),
      ],
    );
    final controller = LibraryController(api);
    await controller.load();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(api.scanCalls, 0);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('library.autoScan.completed.v1'), isTrue);
  });
}
