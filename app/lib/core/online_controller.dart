import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'android_library_bridge.dart';
import 'api_client.dart';
import 'audio_transcoder.dart';
import 'download_preferences.dart';
import 'models.dart';
import 'playback_source.dart';

const onlineDisabledSourcesKey = 'online.disabledSources.v1';
const onlineSourcePriorityKey = 'online.sourcePriority.v1';

/// Summary returned when a remote collection is imported into a local playlist.
class RemotePlaylistImportResult {
  const RemotePlaylistImportResult({
    required this.playlist,
    required this.queued,
    required this.failed,
    required this.linked,
  });

  final PlaylistInfo playlist;
  final int queued;
  final int failed;
  final int linked;
}

/// Coordinates provider catalog, opt-in consent, per-source cookies, and the
/// online download queue. Provider cookies live only in OS secure storage and
/// are forwarded per request; they are never persisted by the Go core.
class OnlineController extends ChangeNotifier {
  OnlineController(this._api);

  final ApiClient _api;
  ApiClient get api => _api;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  List<MusicSource> sources = const [];
  OnlineState online = const OnlineState.disabled();
  List<DownloadJob> downloads = const [];
  final Map<String, String> _cookies = {};
  final Map<String, List<QualityOption>> _qualitiesCache = {};
  final Map<String, Set<int>> _pendingPlaylistJobs = {};
  final Set<String> _disabledSourceIds = {};
  final Set<String> _convertingJobs = {};
  final Set<String> _conversionFailed = {};
  final Set<String> _retryingDownloads = {};
  List<String> _sourcePriorityIds = [];
  bool _sourcePrefsLoaded = false;
  bool loading = false;
  String? error;
  Timer? _pollTimer;
  bool _refreshing = false;

  /// Called after completed downloads are linked into a local playlist so the
  /// library page can refresh its playlist counts and track index.
  VoidCallback? onLibraryChanged;

  MusicSource? sourceById(String id) {
    for (final source in sources) {
      if (source.id == id) return source;
    }
    return null;
  }

  bool isSourceEnabled(String id) => !_disabledSourceIds.contains(id);

  /// All catalog sources ordered by the user's priority list. Disabled sources
  /// stay in the list so the source manager can re-enable them in place.
  List<MusicSource> get orderedSources {
    if (sources.isEmpty) return const [];
    final byId = {for (final source in sources) source.id: source};
    final ordered = <MusicSource>[];
    final added = <String>{};
    for (final id in _sourcePriorityIds) {
      if (!added.add(id)) continue;
      final source = byId[id];
      if (source != null) ordered.add(source);
    }
    for (final source in sources) {
      if (added.add(source.id)) ordered.add(source);
    }
    return ordered;
  }

  /// Enabled sources in priority order used by discovery, search, and
  /// playback source switching.
  List<MusicSource> get activeSources => [
    for (final source in orderedSources)
      if (isSourceEnabled(source.id)) source,
  ];

  List<String> get activeSourceIds => [
    for (final source in activeSources) source.id,
  ];

  Future<void> _loadSourcePreferences() async {
    if (_sourcePrefsLoaded) return;
    _sourcePrefsLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final disabled =
          prefs.getStringList(onlineDisabledSourcesKey) ?? const [];
      final priority = prefs.getStringList(onlineSourcePriorityKey) ?? const [];
      _disabledSourceIds
        ..clear()
        ..addAll(disabled.map((id) => id.trim()).where((id) => id.isNotEmpty));
      _sourcePriorityIds = [
        for (final id in priority)
          if (id.trim().isNotEmpty) id.trim(),
      ];
      _normalizeSourcePriority();
    } catch (_) {
      // Source preferences are best-effort; catalog order remains usable.
    }
  }

  void _normalizeSourcePriority() {
    final ids = {for (final source in sources) source.id};
    if (ids.isEmpty) return;
    final normalized = <String>[];
    final seen = <String>{};
    for (final id in _sourcePriorityIds) {
      if (ids.contains(id) && seen.add(id)) normalized.add(id);
    }
    for (final source in sources) {
      if (seen.add(source.id)) normalized.add(source.id);
    }
    _sourcePriorityIds = normalized;
  }

  Future<void> _saveSourcePreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        onlineDisabledSourcesKey,
        _disabledSourceIds.toList(),
      );
      await prefs.setStringList(onlineSourcePriorityKey, _sourcePriorityIds);
    } catch (_) {
      // Keep the in-memory state for this session when persistence fails.
    }
  }

  Future<void> setSourceEnabled(String sourceId, bool enabled) async {
    if (enabled) {
      _disabledSourceIds.remove(sourceId);
    } else {
      _disabledSourceIds.add(sourceId);
    }
    await _saveSourcePreferences();
    notifyListeners();
  }

  Future<void> setSourcePriority(List<String> orderedIds) async {
    final available = {for (final source in sources) source.id};
    final normalized = <String>[];
    final seen = <String>{};
    for (final raw in orderedIds) {
      final id = raw.trim();
      if (id.isEmpty || !available.contains(id) || !seen.add(id)) continue;
      normalized.add(id);
    }
    for (final source in orderedSources) {
      if (seen.add(source.id)) normalized.add(source.id);
    }
    _sourcePriorityIds = normalized;
    await _saveSourcePreferences();
    notifyListeners();
  }

  Future<void> moveSourcePriority(String sourceId, int delta) async {
    final current = orderedSources;
    final index = current.indexWhere((source) => source.id == sourceId);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= current.length) return;
    final ids = [for (final source in current) source.id];
    final moved = ids.removeAt(index);
    ids.insert(target, moved);
    await setSourcePriority(ids);
  }

  String cookieFor(String sourceId) => _cookies[sourceId] ?? '';

  Map<String, String> get nonEmptyCredentials => {
    for (final entry in _cookies.entries)
      if (entry.value.trim().isNotEmpty) entry.key: entry.value.trim(),
  };

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      await _loadSourcePreferences();
      final catalog = await _api.sourceCatalog();
      sources = catalog.sources;
      _normalizeSourcePriority();
      online = catalog.online;
      await _loadCookies();
      downloads = await _api.downloads();
      _syncPolling();
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
    } catch (exception) {
      error = friendlyError(exception);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> _loadCookies() async {
    try {
      for (final source in sources) {
        final value = await _secureStorage.read(
          key: 'online.cookie.${source.id}',
        );
        if (value != null && value.trim().isNotEmpty) {
          _cookies[source.id] = value.trim();
        }
      }
    } catch (_) {
      // Secure storage failures should not block catalog loading.
    }
  }

  Future<void> refreshSources() async {
    try {
      await _loadSourcePreferences();
      final catalog = await _api.sourceCatalog();
      sources = catalog.sources;
      _normalizeSourcePriority();
      online = catalog.online;
      error = null;
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
    }
    notifyListeners();
  }

  Future<void> refreshDownloads() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      downloads = await _api.downloads();
      error = null;
      await _processDownloadConversions();
      await _publishCompletedDownloads();
      await _syncPendingPlaylistJobs();
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
    } finally {
      _refreshing = false;
      _syncPolling();
      notifyListeners();
    }
  }

  Future<void> _processDownloadConversions() async {
    final existingIds = downloads.map((job) => job.id).toSet();
    _conversionFailed.removeWhere((id) => !existingIds.contains(id));
    for (final job in List<DownloadJob>.of(downloads)) {
      if (!job.isCompleted || job.filePath.isEmpty || job.isPublished) continue;
      // Use the format requested when the job was created so a later global
      // preference change does not rewrite older downloads.
      final jobTarget = job.targetFormat.trim().toLowerCase();
      if (jobTarget.isEmpty) continue;
      final currentFormat = job.format.trim().toLowerCase().replaceFirst(
        '.',
        '',
      );
      if (currentFormat == jobTarget) continue;
      if (_convertingJobs.contains(job.id) ||
          _conversionFailed.contains(job.id)) {
        continue;
      }
      if (!AudioTranscoder.platformFormats.contains(jobTarget)) {
        // The current platform cannot encode this target; keep the original
        // file but still embed its metadata through the finalize endpoint.
        _convertingJobs.add(job.id);
        try {
          final updated = await _api.finalizeDownload(job.id);
          downloads = [
            for (final item in downloads)
              if (item.id == job.id) updated else item,
          ];
          onLibraryChanged?.call();
        } catch (_) {
          _conversionFailed.add(job.id);
        } finally {
          _convertingJobs.remove(job.id);
        }
        continue;
      }
      _convertingJobs.add(job.id);
      String? convertedPath;
      try {
        final input = File(job.filePath);
        if (!await input.exists()) throw StateError('下载文件不存在');
        convertedPath = _convertedPath(job.filePath, jobTarget);
        await const AudioTranscoder().convert(
          inputPath: job.filePath,
          outputPath: convertedPath,
          format: jobTarget,
        );
        final updated = await _api.replaceConvertedDownload(
          job.id,
          path: convertedPath,
        );
        convertedPath = null;
        downloads = [
          for (final item in downloads)
            if (item.id == job.id) updated else item,
        ];
        onLibraryChanged?.call();
      } catch (_) {
        _conversionFailed.add(job.id);
        if (convertedPath != null) {
          try {
            final temp = File(convertedPath);
            if (await temp.exists()) await temp.delete();
          } catch (_) {
            // Best-effort cleanup.
          }
        }
      } finally {
        _convertingJobs.remove(job.id);
      }
    }
  }

  String _convertedPath(String sourcePath, String targetFormat) {
    final separator = Platform.pathSeparator;
    final slash = sourcePath.lastIndexOf(separator);
    final dot = sourcePath.lastIndexOf('.');
    var base = dot > slash ? sourcePath.substring(0, dot) : sourcePath;
    var candidate = '$base.$targetFormat';
    var suffix = 1;
    while (File(candidate).existsSync()) {
      candidate = '$base (${suffix++}).$targetFormat';
    }
    return candidate;
  }

  Future<void> _publishCompletedDownloads() async {
    if (!Platform.isAndroid) return;
    const bridge = AndroidLibraryBridge();
    if (!bridge.isAndroid) return;
    var libraryChanged = false;
    final published = <String, Map<String, String>>{};
    for (final job in List<DownloadJob>.of(downloads)) {
      if (!job.isCompleted || job.isPublished || job.filePath.isEmpty) continue;
      if (_convertingJobs.contains(job.id)) continue;
      final jobTarget = job.targetFormat.trim().toLowerCase();
      final currentFormat = job.format.trim().toLowerCase().replaceFirst(
        '.',
        '',
      );
      if (jobTarget.isNotEmpty &&
          currentFormat != jobTarget &&
          AudioTranscoder.platformFormats.contains(jobTarget) &&
          !_conversionFailed.contains(job.id)) {
        continue;
      }
      var ready = job;
      if (!ready.metadataEmbedded) {
        try {
          ready = await _api.finalizeDownload(ready.id);
          downloads = [
            for (final item in downloads)
              if (item.id == ready.id) ready else item,
          ];
        } catch (_) {
          continue;
        }
      }
      try {
        final existing = published[ready.filePath];
        final result =
            existing ??
            await bridge.publishAudioToMusic(
              inputPath: ready.filePath,
              fileName: _basename(ready.filePath),
              title: ready.name,
              artist: ready.artist,
              album: ready.album,
            );
        if (result == null || (result['uri'] ?? '').isEmpty) {
          throw StateError('无法写入公共音乐目录');
        }
        published[ready.filePath] = result;
        final updated = await _api.publishDownload(
          ready.id,
          uri: result['uri']!,
          path: result['path'] ?? '',
        );
        downloads = [
          for (final item in downloads)
            if (item.id == ready.id) updated else item,
        ];
        libraryChanged = true;
      } catch (_) {
        // Keep the staged file and retry publishing on the next refresh.
      }
    }
    if (libraryChanged) onLibraryChanged?.call();
  }

  String _basename(String path) {
    final normalized = path.replaceAll('\\', '/');
    final slash = normalized.lastIndexOf('/');
    return slash >= 0 ? normalized.substring(slash + 1) : normalized;
  }

  Future<void> _syncPendingPlaylistJobs() async {
    if (_pendingPlaylistJobs.isEmpty) return;
    var libraryChanged = false;
    final resolved = <String>[];
    for (final job in downloads) {
      final playlists = _pendingPlaylistJobs[job.id];
      if (playlists == null || playlists.isEmpty) continue;
      if (job.isCompleted && job.libraryPath.isNotEmpty) {
        for (final playlistId in playlists.toList()) {
          try {
            await _api.addToPlaylist(playlistId, [job.libraryPath]);
            libraryChanged = true;
          } catch (_) {
            // Keep the job pending so a later refresh can retry linking.
            continue;
          }
          playlists.remove(playlistId);
        }
        if (playlists.isEmpty) resolved.add(job.id);
      } else if (job.isFailed) {
        resolved.add(job.id);
      }
    }
    for (final id in resolved) {
      _pendingPlaylistJobs.remove(id);
    }
    if (libraryChanged) onLibraryChanged?.call();
  }

  void _syncPolling() {
    final hasActive = downloads.any((job) => job.isActive);
    if (hasActive && _pollTimer == null) {
      _pollTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        unawaited(refreshDownloads());
      });
    } else if (!hasActive && _pollTimer != null) {
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  Future<bool> enableOnline() async {
    try {
      online = await _api.setOnlineEnabled(enabled: true, accepted: true);
      error = null;
      notifyListeners();
      return true;
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
      notifyListeners();
      return false;
    }
  }

  Future<void> disableOnline() async {
    try {
      online = await _api.setOnlineEnabled(enabled: false);
      error = null;
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
    }
    notifyListeners();
  }

  Future<void> saveCookie(String sourceId, String value) async {
    final trimmed = value.trim();
    try {
      if (trimmed.isEmpty) {
        _cookies.remove(sourceId);
        await _secureStorage.delete(key: 'online.cookie.$sourceId');
      } else {
        _cookies[sourceId] = trimmed;
        await _secureStorage.write(
          key: 'online.cookie.$sourceId',
          value: trimmed,
        );
      }
      _qualitiesCache.remove(sourceId);
      error = null;
    } catch (exception) {
      error = '无法保存 Cookie：${friendlyError(exception)}';
    }
    notifyListeners();
  }

  Future<QRLoginSession> createQRLogin(
    String sourceId, {
    String loginType = '',
  }) => _api.createQRLogin(sourceId, loginType: loginType);

  /// Polls QR login status. On success the returned cookie is written to OS
  /// secure storage immediately and cleared from memory after saver use.
  Future<QRLoginResult> checkQRLogin(
    String sourceId,
    String key, {
    String loginType = '',
  }) async {
    final result = await _api.checkQRLogin(sourceId, key, loginType: loginType);
    if (result.isSuccess && result.cookie.trim().isNotEmpty) {
      await saveCookie(sourceId, result.cookie);
    }
    return result;
  }

  Future<AccountStatus> accountStatus(String sourceId) =>
      _api.sourceAccountStatus(sourceId, cookie: cookieFor(sourceId));

  Future<void> clearCookie(String sourceId) => saveCookie(sourceId, '');

  List<QualityOption>? cachedQualities(String sourceId) =>
      _qualitiesCache[sourceId];

  Future<List<QualityOption>> fetchQualities(
    String sourceId, {
    bool refresh = false,
  }) async {
    if (!refresh) {
      final cached = _qualitiesCache[sourceId];
      if (cached != null) return cached;
    }
    final options = await _api.sourceQualities(
      sourceId,
      cookie: cookieFor(sourceId),
    );
    _qualitiesCache[sourceId] = options;
    notifyListeners();
    return options;
  }

  /// Searches a single provider for a track so the player can switch source
  /// in place while preserving the current queue and playback position.
  Future<List<RemoteTrack>> searchTracksOnSource(
    String sourceId,
    String query,
  ) async {
    final cookie = cookieFor(sourceId).trim();
    final result = await _api.searchOnline(query, [
      sourceId,
    ], credentials: cookie.isEmpty ? const {} : {sourceId: cookie});
    final rawGroups = result['groups'];
    if (rawGroups is! List) return const [];
    final tracks = <RemoteTrack>[];
    String? groupError;
    for (final raw in rawGroups.whereType<Map>()) {
      final group = Map<String, dynamic>.from(raw);
      final source = '${group['source'] ?? sourceId}';
      final message = '${group['error'] ?? ''}'.trim();
      if (message.isNotEmpty) groupError = message;
      final songs = group['songs'];
      if (songs is! List) continue;
      for (final rawSong in songs.whereType<Map>()) {
        tracks.add(
          RemoteTrack.fromJson(
            Map<String, dynamic>.from(rawSong),
            fallbackSource: source,
          ),
        );
      }
    }
    if (tracks.isEmpty && groupError != null && groupError.isNotEmpty) {
      throw ApiException(groupError);
    }
    return tracks;
  }

  /// Finds a playable match for [track] on another enabled provider. Sources
  /// in [excludedSources] are skipped, as are preview-only or non-streaming
  /// providers. Returns null when no confident match is available.
  Future<LocalTrack?> findAlternateSource(
    LocalTrack track, {
    Set<String> excludedSources = const {},
    int maxSources = 4,
  }) async {
    if (!track.isRemote || !online.enabled) return null;
    final query = [
      track.title,
      track.artist,
    ].where((part) => part.trim().isNotEmpty).join(' ').trim();
    if (query.isEmpty) return null;
    final candidates = [
      for (final source in activeSources)
        if (source.id != track.remoteSource &&
            !excludedSources.contains(source.id) &&
            source.supportsSearchKind(SearchKind.song) &&
            source.capabilities?.stream == true &&
            source.capabilities?.previewOnly != true)
          source,
    ];
    if (candidates.isEmpty) return null;
    final limit = maxSources.clamp(1, candidates.length);
    for (var index = 0; index < limit; index++) {
      final source = candidates[index];
      try {
        final results = await searchTracksOnSource(source.id, query);
        final match = bestSourceMatch(
          results,
          title: track.title,
          artist: track.artist,
          duration: track.duration,
          sourceId: source.id,
        );
        if (match != null) return remotePlaybackTrack(match);
      } catch (_) {
        // Try the next provider when one search fails.
      }
    }
    return null;
  }

  Future<StreamInfo> resolveStream(RemoteTrack track, String quality) =>
      _api.resolveStream(
        source: track.source,
        track: track,
        quality: quality,
        cookie: cookieFor(track.source),
      );

  Future<ParsedSourceLink> parseSourceLink(String link) async {
    final source = await _api.detectSourceLink(link);
    return _api.parseSourceLink(
      link,
      source: source,
      cookie: source.isEmpty ? '' : cookieFor(source),
    );
  }

  Future<String> fetchLyrics(RemoteTrack track) => _api.fetchSourceLyrics(
    source: track.source,
    track: track,
    cookie: cookieFor(track.source),
  );

  /// Returns the newest download job matching the remote track's source and
  /// provider song id. A matching quality is preferred when available.
  DownloadJob? downloadForTrack(LocalTrack track) {
    if (!track.isRemote) return null;
    final source = track.remoteSource.trim();
    final songId = track.remoteId.trim();
    if (source.isEmpty || songId.isEmpty) return null;
    final quality = track.remoteQuality.trim();
    DownloadJob? fallback;
    for (final job in downloads) {
      if (job.source != source || job.songId != songId) continue;
      if (quality.isNotEmpty && job.quality == quality) return job;
      fallback ??= job;
    }
    return fallback;
  }

  Future<DownloadJob> startDownload(RemoteTrack track, String quality) async {
    final prefs = DownloadPreferences.instance;
    final job = await _api.createDownload(
      source: track.source,
      track: track,
      quality: quality,
      cookie: cookieFor(track.source),
      filenameTemplate: prefs.filenameTemplate,
      targetFormat: prefs.convertFormat,
      embedCover: prefs.embedCoverInMetadata,
    );
    await refreshDownloads();
    return job;
  }

  /// Creates a local playlist and queues downloads for a remote collection.
  /// Completed downloads are linked into the playlist as soon as their files
  /// are ready, including jobs that finish after this call returns.
  Future<RemotePlaylistImportResult> importPlaylistFromRemote({
    required String name,
    required List<RemoteTrack> tracks,
    String quality = 'auto',
    int limit = 50,
  }) async {
    final playlist = await _api.createPlaylist(name);
    var queued = 0;
    var failed = 0;
    var linked = 0;
    for (final track in tracks.take(limit)) {
      final source = sourceById(track.source);
      final capability = source?.capabilities;
      if (capability != null && !capability.download) {
        failed++;
        continue;
      }
      try {
        final prefs = DownloadPreferences.instance;
        final job = await _api.createDownload(
          source: track.source,
          track: track,
          quality: quality,
          cookie: cookieFor(track.source),
          filenameTemplate: prefs.filenameTemplate,
          targetFormat: prefs.convertFormat,
          embedCover: prefs.embedCoverInMetadata,
        );
        if (job.isCompleted && job.libraryPath.isNotEmpty) {
          await _api.addToPlaylist(playlist.id, [job.libraryPath]);
          linked++;
        } else if (job.isActive || job.isPaused) {
          _pendingPlaylistJobs
              .putIfAbsent(job.id, () => <int>{})
              .add(playlist.id);
          queued++;
        } else {
          failed++;
        }
      } catch (_) {
        failed++;
      }
    }
    await refreshDownloads();
    if (linked > 0) onLibraryChanged?.call();
    return RemotePlaylistImportResult(
      playlist: playlist,
      queued: queued,
      failed: failed,
      linked: linked,
    );
  }

  /// Queues downloads for multiple tracks using the provider default quality
  /// unless a valid option is supplied.
  Future<({int queued, int failed})> downloadTracks(
    List<RemoteTrack> tracks, {
    String quality = 'auto',
    int limit = 50,
  }) async {
    var queued = 0;
    var failed = 0;
    for (final track in tracks.take(limit)) {
      final source = sourceById(track.source);
      final capability = source?.capabilities;
      if (capability != null && !capability.download) {
        failed++;
        continue;
      }
      try {
        final prefs = DownloadPreferences.instance;
        await _api.createDownload(
          source: track.source,
          track: track,
          quality: quality,
          cookie: cookieFor(track.source),
          filenameTemplate: prefs.filenameTemplate,
          targetFormat: prefs.convertFormat,
          embedCover: prefs.embedCoverInMetadata,
        );
        queued++;
      } catch (_) {
        failed++;
      }
    }
    if (queued > 0) await refreshDownloads();
    return (queued: queued, failed: failed);
  }

  Future<void> pauseDownload(String id) async {
    await _api.pauseDownload(id);
    await refreshDownloads();
  }

  Future<void> resumeDownload(String id) async {
    await _api.resumeDownload(id);
    await refreshDownloads();
  }

  bool isRetryingDownload(String id) => _retryingDownloads.contains(id);

  /// Re-resolves a failed or restart-interrupted download by searching the
  /// original source first and falling back to other enabled sources when a
  /// confident title/artist match is available.
  Future<({DownloadJob job, bool switchedSource})> retryDownload(
    String id,
  ) async {
    DownloadJob? failed;
    for (final job in downloads) {
      if (job.id == id) {
        failed = job;
        break;
      }
    }
    if (failed == null) {
      throw const ApiException('下载记录不存在。', code: 'download_not_found');
    }
    if (!failed.isFailed) {
      throw const ApiException('只有失败的下载可以重试。', code: 'download_not_retryable');
    }
    if (!online.enabled) {
      throw const ApiException(
        '请先开启在线播放与下载，并同意使用说明。',
        code: 'online_not_enabled',
      );
    }
    final title = failed.name.trim();
    final artist = failed.artist.trim();
    if (title.isEmpty) {
      throw const ApiException(
        '下载信息缺少曲目名称，无法重试。',
        code: 'download_not_retryable',
      );
    }
    if (!_retryingDownloads.add(id)) {
      throw const ApiException('正在重试该下载，请稍候。', code: 'download_not_retryable');
    }
    notifyListeners();
    try {
      final query = [
        title,
        artist,
      ].where((part) => part.trim().isNotEmpty).join(' ').trim();
      final ordered = <MusicSource>[];
      final seen = <String>{};
      for (final source in activeSources) {
        if (source.id == failed.source && seen.add(source.id)) {
          ordered.add(source);
        }
      }
      for (final source in activeSources) {
        if (seen.add(source.id)) ordered.add(source);
      }
      for (final source in ordered) {
        final capability = source.capabilities;
        if (capability != null) {
          if (!source.supportsSearchKind(SearchKind.song) ||
              capability.download != true ||
              capability.stream != true ||
              capability.previewOnly == true) {
            continue;
          }
        } else if (!source.search) {
          continue;
        }
        try {
          final results = await searchTracksOnSource(source.id, query);
          final match = bestSourceMatch(
            results,
            title: title,
            artist: artist,
            duration: 0,
            sourceId: source.id,
          );
          if (match == null) continue;
          final qualities = <String>{
            if (source.id == failed.source && failed.quality.trim().isNotEmpty)
              failed.quality.trim(),
            'auto',
          };
          for (final quality in qualities) {
            try {
              final job = await startDownload(match, quality);
              try {
                await _api.deleteDownload(failed.id);
              } catch (_) {
                // The new job is already queued; a stale failed row is harmless.
              }
              await refreshDownloads();
              return (job: job, switchedSource: job.source != failed.source);
            } catch (_) {
              // Try another quality or the next enabled source.
            }
          }
        } catch (_) {
          // Keep trying the remaining sources.
        }
      }
      throw const ApiException(
        '未找到可用的音源来重试此下载。',
        code: 'download_not_retryable',
      );
    } finally {
      _retryingDownloads.remove(id);
      notifyListeners();
    }
  }

  Future<void> removeDownload(String id) async {
    DownloadJob? target;
    for (final job in downloads) {
      if (job.id == id) {
        target = job;
        break;
      }
    }
    if (Platform.isAndroid && target != null && target.publicUri.isNotEmpty) {
      final shared = downloads.any(
        (job) => job.id != id && job.publicUri == target!.publicUri,
      );
      if (!shared) {
        try {
          await const AndroidLibraryBridge().deleteMusicUri(target.publicUri);
        } catch (_) {
          // Removing the job can still proceed even if the media row is gone.
        }
      }
    }
    await _api.deleteDownload(id);
    await refreshDownloads();
  }

  Future<Uint8List> downloadFileBytes(String id) async {
    if (Platform.isAndroid) {
      DownloadJob? target;
      for (final job in downloads) {
        if (job.id == id) {
          target = job;
          break;
        }
      }
      if (target != null && target.publicUri.isNotEmpty) {
        final path = await const AndroidLibraryBridge().materializeTrack(
          target.publicUri,
        );
        return File(path).readAsBytes();
      }
    }
    return _api.downloadFileBytes(id);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }
}
