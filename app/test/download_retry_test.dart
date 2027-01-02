import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/api_client.dart';
import 'package:qilv/core/models.dart';
import 'package:qilv/core/online_controller.dart';

class _RetryApi extends ApiClient {
  _RetryApi(this.jobs) : super(baseUrl: 'http://127.0.0.1:1', token: 'test');

  List<DownloadJob> jobs;
  final Map<String, List<Map<String, dynamic>>> searchResults = {};
  final Set<String> failingSources = {};
  final Set<String> failingQualities = {};
  final List<String> createdSources = [];
  final List<String> createdQualities = [];
  final List<String> deleted = [];
  int created = 0;

  @override
  Future<List<DownloadJob>> downloads() async => List.of(jobs);

  @override
  Future<Map<String, dynamic>> searchOnline(
    String query,
    List<String> sourceIds, {
    Map<String, String> credentials = const {},
  }) async => {
    'query': query,
    'groups': [
      for (final source in sourceIds)
        {
          'source': source,
          'songs': searchResults[source] ?? const <Map<String, dynamic>>[],
        },
    ],
  };

  @override
  Future<DownloadJob> createDownload({
    required String source,
    required RemoteTrack track,
    required String quality,
    String cookie = '',
    String filenameTemplate = '',
    String targetFormat = '',
    bool embedCover = true,
  }) async {
    createdSources.add(source);
    createdQualities.add(quality);
    if (failingSources.contains(source) ||
        failingQualities.contains('$source:$quality')) {
      throw const ApiException('创建下载失败', code: 'download_failed');
    }
    created++;
    final job = DownloadJob.fromJson({
      'id': 'retry-$created',
      'source': source,
      'songId': track.id,
      'name': track.name,
      'artist': track.artist,
      'album': track.album,
      'quality': quality,
      'format': track.ext.isEmpty ? 'mp3' : track.ext,
      'status': 'queued',
      'bytes': 0,
      'total': 0,
    });
    jobs = [...jobs, job];
    return job;
  }

  @override
  Future<void> deleteDownload(String id) async {
    deleted.add(id);
    jobs = jobs.where((job) => job.id != id).toList();
  }
}

const _capability = SourceCapability(
  id: 'mock',
  name: 'Mock',
  search: true,
  metadata: true,
  stream: true,
  download: true,
  lyrics: true,
  login: 'none',
  region: '',
  rateLimit: '',
  authorization: '',
  notes: [],
);

const _sources = [
  MusicSource(id: 'one', name: '音源一', search: true, capabilities: _capability),
  MusicSource(id: 'two', name: '音源二', search: true, capabilities: _capability),
];

DownloadJob _failedJob({String quality = 'lossless'}) => DownloadJob.fromJson({
  'id': 'failed-1',
  'source': 'one',
  'songId': 's1',
  'name': '夜空中最亮的星',
  'artist': '逃跑计划',
  'album': '世界',
  'quality': quality,
  'format': 'flac',
  'status': 'failed',
  'bytes': 0,
  'total': 0,
  'error': 'Interrupted by app restart',
  'errorCode': 'download_interrupted',
});

OnlineController _online(_RetryApi api) => OnlineController(api)
  ..sources = _sources
  ..online = const OnlineState(enabled: true, acceptedAt: '', notice: '');

Map<String, dynamic> _song(String source, String id) => {
  'id': id,
  'name': '夜空中最亮的星',
  'artist': '逃跑计划',
  'album': '世界',
  'source': source,
  'duration': 252,
  'ext': 'flac',
};

void main() {
  test('retry re-resolves the failed download on the same source', () async {
    final api = _RetryApi([_failedJob()]);
    api.searchResults['one'] = [_song('one', 's1')];
    final online = _online(api);
    addTearDown(online.dispose);
    await online.refreshDownloads();

    final result = await online.retryDownload('failed-1');

    expect(result.switchedSource, isFalse);
    expect(result.job.source, 'one');
    expect(result.job.quality, 'lossless');
    expect(api.createdQualities, ['lossless']);
    expect(api.deleted, ['failed-1']);
    expect(online.downloads.map((job) => job.id), ['retry-1']);
    expect(online.isRetryingDownload('failed-1'), isFalse);
  });

  test(
    'retry falls back to another source when original source fails',
    () async {
      final api = _RetryApi([_failedJob()]);
      api.searchResults['one'] = [_song('one', 's1')];
      api.searchResults['two'] = [_song('two', 's2')];
      api.failingSources.add('one');
      final online = _online(api);
      addTearDown(online.dispose);
      await online.refreshDownloads();

      final result = await online.retryDownload('failed-1');

      expect(result.switchedSource, isTrue);
      expect(result.job.source, 'two');
      expect(result.job.quality, 'auto');
      expect(api.createdSources, ['one', 'one', 'two']);
      expect(api.createdQualities, ['lossless', 'auto', 'auto']);
      expect(api.deleted, ['failed-1']);
      expect(online.downloads.map((job) => job.source), ['two']);
    },
  );

  test(
    'retry tries auto quality when the previous quality is unavailable',
    () async {
      final api = _RetryApi([_failedJob()]);
      api.searchResults['one'] = [_song('one', 's1')];
      api.failingQualities.add('one:lossless');
      final online = _online(api);
      addTearDown(online.dispose);
      await online.refreshDownloads();

      final result = await online.retryDownload('failed-1');

      expect(result.job.source, 'one');
      expect(result.job.quality, 'auto');
      expect(api.createdQualities, ['lossless', 'auto']);
      expect(api.deleted, ['failed-1']);
    },
  );

  test('retry reports when no source has a matching track', () async {
    final api = _RetryApi([_failedJob()]);
    api.searchResults['one'] = [
      {..._song('one', 'other'), 'artist': '其他歌手'},
    ];
    api.searchResults['two'] = const [];
    final online = _online(api);
    addTearDown(online.dispose);
    await online.refreshDownloads();

    await expectLater(
      online.retryDownload('failed-1'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.code,
          'code',
          'download_not_retryable',
        ),
      ),
    );
    expect(api.deleted, isEmpty);
    expect(online.downloads.map((job) => job.id), ['failed-1']);
    expect(online.isRetryingDownload('failed-1'), isFalse);
  });
}
