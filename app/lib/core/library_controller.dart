import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'android_library_bridge.dart';
import 'api_client.dart';
import 'default_music.dart';
import 'local_track_sort.dart';
import 'models.dart';
import 'play_history.dart';

const librarySortOrderKey = 'library.sortOrder.v1';

class LibraryController extends ChangeNotifier {
  LibraryController(this._api);

  final ApiClient _api;
  List<LocalTrack> tracks = const [];
  List<LocalTrack> favorites = const [];
  List<LibraryRoot> roots = const [];
  List<PlaylistInfo> playlists = const [];
  List<PlayHistoryEntry> history = const [];
  String query = '';
  String? error;
  bool loading = false;
  bool scanning = false;
  bool _defaultScanStarted = false;
  bool querying = false;
  LocalTrackSort sortOrder = LocalTrackSort.defaultOrder;
  final List<String> recentQueries = <String>[];

  Future<void> load() async {
    await _loadSortOrder();
    loading = true;
    error = null;
    notifyListeners();
    try {
      await refresh();
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
    } finally {
      loading = false;
      notifyListeners();
    }
    if (error == null && !_defaultScanStarted) {
      _defaultScanStarted = true;
      unawaited(_maybeAutoScanDefaultDirectories());
    }
  }

  static const _autoScanCompletedKey = 'library.autoScan.completed.v1';

  Future<void> _maybeAutoScanDefaultDirectories() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_autoScanCompletedKey) ?? false) return;
      // Existing libraries from earlier versions already have persisted roots
      // or tracks; do not trigger a full scan again after upgrading.
      if (tracks.isNotEmpty || roots.isNotEmpty) {
        await prefs.setBool(_autoScanCompletedKey, true);
        return;
      }
      if (kIsWeb) {
        await prefs.setBool(_autoScanCompletedKey, true);
        return;
      }
      await rescan(scanAllRoots: false);
      await prefs.setBool(_autoScanCompletedKey, true);
    } catch (_) {
      // Automatic scanning is best-effort; manual folder selection remains.
      // Leave the flag unset so a later launch can retry if startup failed.
    }
  }

  Future<void> refresh() async {
    final result = await Future.wait([
      _api.tracks(query: query),
      _api.favorites(),
      _api.roots(),
      _api.playlists(),
      _api.playHistory().catchError((_) => history),
    ]);
    tracks = result[0] as List<LocalTrack>;
    favorites = result[1] as List<LocalTrack>;
    roots = result[2] as List<LibraryRoot>;
    playlists = result[3] as List<PlaylistInfo>;
    history = result[4] as List<PlayHistoryEntry>;
    error = null;
    notifyListeners();
  }

  Future<void> _loadSortOrder() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(librarySortOrderKey);
      sortOrder = LocalTrackSort.values.firstWhere(
        (order) => order.name == saved,
        orElse: () => LocalTrackSort.defaultOrder,
      );
      notifyListeners();
    } catch (_) {
      // Preferences are best-effort; keep the default order.
    }
  }

  /// Returns [tracks] ordered according to the persisted local sort setting.
  List<LocalTrack> sortedTracks(Iterable<LocalTrack> tracks) =>
      sortLocalTracks(tracks, sortOrder);

  Future<void> setSortOrder(LocalTrackSort order) async {
    if (sortOrder == order) return;
    sortOrder = order;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(librarySortOrderKey, order.name);
    } catch (_) {
      // Keep the in-memory order for this session.
    }
  }

  /// Recently played tracks with fresh local metadata and favorite state.
  List<LocalTrack> get historyTracks {
    final favoritePaths = favorites.map((item) => item.path).toSet();
    final byPath = {for (final track in tracks) track.path: track};
    return [
      for (final entry in history)
        if (entry.track.isRemote)
          entry.track
        else
          (byPath[entry.track.path] ?? entry.track).withFavorite(
            favoritePaths.contains(entry.track.path),
          ),
    ];
  }

  Future<void> recordPlay(LocalTrack track) async {
    try {
      final entry = await _api.recordPlay(track);
      history = [
        entry,
        ...history.where((item) => item.trackKey != entry.trackKey),
      ];
      if (history.length > 100) history = history.sublist(0, 100);
      notifyListeners();
    } catch (_) {
      // Playback history is best-effort and must never interrupt playback.
    }
  }

  Future<void> clearHistory() async {
    try {
      await _api.clearPlayHistory();
      history = const [];
      error = null;
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
    }
    notifyListeners();
  }

  Future<void> setQuery(String value) async {
    query = value;
    querying = true;
    notifyListeners();
    try {
      tracks = await _api.tracks(query: value);
      error = null;
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
    } finally {
      querying = false;
      notifyListeners();
    }
  }

  Future<void> submitQuery(String value) async {
    final trimmed = value.trim();
    if (trimmed.isNotEmpty) {
      recentQueries.remove(trimmed);
      recentQueries.insert(0, trimmed);
      if (recentQueries.length > 10) {
        recentQueries.removeRange(10, recentQueries.length);
      }
    }
    await setQuery(value);
  }

  Future<int> scan(String path) async {
    return await scanWith(() => _api.scan(path)) ?? 0;
  }

  /// Scans the default Music and Downloads folders, or every persisted library
  /// root when [scanAllRoots] is enabled in settings.
  Future<int> rescan({required bool scanAllRoots}) async {
    if (kIsWeb) {
      return await scanWith(() => _api.scan('')) ?? 0;
    }
    final android = Platform.isAndroid;
    if (scanAllRoots) {
      return await scanWith(
            android
                ? const AndroidLibraryBridge().scanMusicRoots
                : () => _api.scan(''),
          ) ??
          0;
    }
    if (android) {
      return await scanWith(
            const AndroidLibraryBridge().autoScanDefaultDirectories,
          ) ??
          0;
    }
    final paths = defaultScanDirectoryPaths();
    if (paths.isEmpty) return 0;
    return await scanWith(() async {
          var total = 0;
          for (final path in paths) {
            total += await _api.scan(path);
          }
          return total;
        }) ??
        0;
  }

  Future<int?> scanWith(Future<int?> Function() action) async {
    scanning = true;
    error = null;
    notifyListeners();
    try {
      final count = await action();
      if (count != null) {
        query = '';
        await refresh();
      }
      return count;
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
      rethrow;
    } catch (exception) {
      error = friendlyError(exception);
      rethrow;
    } finally {
      scanning = false;
      notifyListeners();
    }
  }

  Future<void> toggleFavorite(LocalTrack track) async {
    try {
      favorites = await _api.toggleFavorite(track.path);
      tracks = await _api.tracks(query: query);
      error = null;
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
    }
    notifyListeners();
  }

  Future<int> setFavoriteTracks(
    Iterable<LocalTrack> selected, {
    required bool favorite,
  }) async {
    final paths = <String>[];
    final seen = <String>{};
    for (final track in selected) {
      if (track.isRemote || track.path.isEmpty) continue;
      if (seen.add(track.path)) paths.add(track.path);
    }
    if (paths.isEmpty) return 0;
    try {
      final updated = await _api.setFavorites(paths, favorite: favorite);
      favorites = await _api.favorites();
      tracks = await _api.tracks(query: query);
      error = null;
      notifyListeners();
      return updated;
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
      notifyListeners();
      rethrow;
    }
  }

  Future<LocalTrack> updateTrackMetadata(
    LocalTrack track, {
    required String title,
    required String artist,
    required String album,
    String coverUrl = '',
    String coverSource = '',
  }) async {
    final updated = await _api.updateTrackMetadata(
      path: track.path,
      title: title,
      artist: artist,
      album: album,
      coverUrl: coverUrl,
      coverSource: coverSource,
    );
    await refresh();
    return updated;
  }

  Future<void> createPlaylist(String name) async {
    await _api.createPlaylist(name);
    playlists = await _api.playlists();
    notifyListeners();
  }

  Future<void> addTracksToPlaylist(
    PlaylistInfo playlist,
    List<LocalTrack> tracks,
  ) async {
    if (tracks.isEmpty) return;
    await _api.addToPlaylist(playlist.id, [
      for (final track in tracks) track.path,
    ]);
    playlists = await _api.playlists();
    notifyListeners();
  }

  Future<void> addToPlaylist(PlaylistInfo playlist, LocalTrack track) =>
      addTracksToPlaylist(playlist, [track]);

  Future<void> renamePlaylist(PlaylistInfo playlist, String name) async {
    await _api.renamePlaylist(playlist.id, name);
    playlists = await _api.playlists();
    notifyListeners();
  }

  Future<void> deletePlaylist(int playlistId) async {
    await _api.deletePlaylist(playlistId);
    playlists = await _api.playlists();
    notifyListeners();
  }

  Future<int> removeTracksFromPlaylist(
    int playlistId,
    List<LocalTrack> tracks,
  ) async {
    if (tracks.isEmpty) return 0;
    final removed = await _api.removeFromPlaylist(playlistId, [
      for (final track in tracks) track.path,
    ]);
    playlists = await _api.playlists();
    notifyListeners();
    return removed;
  }

  Future<int> removeFromPlaylist(int playlistId, LocalTrack track) =>
      removeTracksFromPlaylist(playlistId, [track]);

  Future<void> reorderPlaylistTracks(
    int playlistId,
    List<LocalTrack> tracks,
  ) async {
    if (tracks.length < 2) return;
    await _api.reorderPlaylist(playlistId, [
      for (final track in tracks) track.path,
    ]);
  }

  Future<void> refreshPlaylists() async {
    playlists = await _api.playlists();
    notifyListeners();
  }

  Future<int> deleteTracksFromLibrary(List<String> paths) async {
    final removed = await _api.deleteTracksFromLibrary(paths);
    await refresh();
    return removed;
  }
}
