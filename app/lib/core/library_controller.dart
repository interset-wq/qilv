import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'android_library_bridge.dart';
import 'api_client.dart';
import 'default_music.dart';
import 'models.dart';

class LibraryController extends ChangeNotifier {
  LibraryController(this._api);

  final ApiClient _api;
  List<LocalTrack> tracks = const [];
  List<LocalTrack> favorites = const [];
  List<LibraryRoot> roots = const [];
  List<PlaylistInfo> playlists = const [];
  String query = '';
  String? error;
  bool loading = false;
  bool scanning = false;
  bool _defaultScanStarted = false;
  bool querying = false;
  final List<String> recentQueries = <String>[];

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      await refresh();
    } on ApiException catch (exception) {
      error = exception.message;
    } finally {
      loading = false;
      notifyListeners();
    }
    if (error == null && !_defaultScanStarted) {
      _defaultScanStarted = true;
      unawaited(_autoScanDefaultMusic());
    }
  }

  Future<void> _autoScanDefaultMusic() async {
    try {
      if (kIsWeb) return;
      if (Platform.isAndroid) {
        await scanWith(const AndroidLibraryBridge().autoScanDefaultMusic);
        return;
      }
      final path = defaultMusicDirectoryPath();
      if (path != null) {
        await scanWith(() => _api.scan(path));
      }
    } catch (_) {
      // Automatic scanning is best-effort; manual folder selection remains.
    }
  }

  Future<void> refresh() async {
    final result = await Future.wait([
      _api.tracks(query: query),
      _api.favorites(),
      _api.roots(),
      _api.playlists(),
    ]);
    tracks = result[0] as List<LocalTrack>;
    favorites = result[1] as List<LocalTrack>;
    roots = result[2] as List<LibraryRoot>;
    playlists = result[3] as List<PlaylistInfo>;
    error = null;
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
      error = exception.message;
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
      error = exception.message;
      rethrow;
    } catch (exception) {
      error = '$exception';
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
      error = exception.message;
    }
    notifyListeners();
  }

  Future<void> updateTrackMetadata(
    LocalTrack track, {
    required String title,
    required String artist,
    required String album,
  }) async {
    await _api.updateTrackMetadata(
      path: track.path,
      title: title,
      artist: artist,
      album: album,
    );
    await refresh();
  }

  Future<void> createPlaylist(String name) async {
    await _api.createPlaylist(name);
    playlists = await _api.playlists();
    notifyListeners();
  }

  Future<void> addToPlaylist(PlaylistInfo playlist, LocalTrack track) async {
    await _api.addToPlaylist(playlist.id, [track.path]);
    playlists = await _api.playlists();
    notifyListeners();
  }
}
