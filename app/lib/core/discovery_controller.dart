import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'models.dart';

class SourceResults {
  const SourceResults({
    required this.source,
    required this.name,
    required this.tracks,
    this.error = '',
  });

  final String source;
  final String name;
  final List<RemoteTrack> tracks;
  final String error;
}

class SourceCollectionResults {
  const SourceCollectionResults({
    required this.source,
    required this.name,
    required this.playlists,
    this.error = '',
    this.skipped = false,
    this.skipReason = '',
  });

  final String source;
  final String name;
  final List<RemotePlaylist> playlists;
  final String error;
  final bool skipped;
  final String skipReason;
}

/// Finds the first HTTP(S) URL inside a pasted search query or share text.
String? extractSourceLink(String input) {
  final match = RegExp(
    r'https?://[^\s]+',
    caseSensitive: false,
  ).firstMatch(input.trim());
  if (match == null) return null;
  return match.group(0)!.replaceFirst(RegExp(r'[)\]}>，。！？；、）】》]+$'), '');
}

class DiscoveryController extends ChangeNotifier {
  DiscoveryController(this._api, {this.credentials, this.sourcePriority});

  final ApiClient _api;
  final Map<String, String> Function()? credentials;

  /// Returns enabled source IDs in priority order from the source manager.
  final List<String> Function()? sourcePriority;
  List<MusicSource> sources = const [];
  List<SourceResults> groups = const [];
  List<SourceCollectionResults> collectionGroups = const [];
  SearchKind searchKind = SearchKind.song;
  String lastQuery = '';
  final Set<String> selectedSourceIds = {};
  String? error;
  bool searching = false;
  ParsedSourceLink? parsedLink;
  String? linkError;
  bool linkParsing = false;
  int _linkGeneration = 0;
  final List<String> recentQueries = <String>[];

  Future<void> load() async {
    try {
      sources = await _api.sources();
      selectedSourceIds.clear();
      // Preview-only providers are slower and frequently unavailable, so keep
      // them opt-in instead of making every cross-source search wait for them.
      final defaults = sources
          .where((source) => source.capabilities?.previewOnly != true)
          .map((source) => source.id);
      selectedSourceIds.addAll(
        defaults.isEmpty ? sources.map((source) => source.id) : defaults,
      );
      error = null;
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
    }
    notifyListeners();
  }

  bool sourceSupports(MusicSource source, SearchKind kind) =>
      source.supportsSearchKind(kind);

  String _sourceName(String sourceId) {
    for (final source in sources) {
      if (source.id == sourceId) return source.name;
    }
    return sourceId;
  }

  List<String> _selectedOrderedSources() {
    final priority = sourcePriority?.call();
    final selected = <String>[];
    final seen = <String>{};
    if (priority != null) {
      for (final id in priority) {
        if (selectedSourceIds.contains(id) && seen.add(id)) selected.add(id);
      }
      return selected;
    }
    for (final source in sources) {
      if (selectedSourceIds.contains(source.id) && seen.add(source.id)) {
        selected.add(source.id);
      }
    }
    for (final id in selectedSourceIds) {
      if (seen.add(id)) selected.add(id);
    }
    return selected;
  }

  List<String> _requestedSources() {
    final selected = _selectedOrderedSources();
    if (searchKind == SearchKind.song || sources.isEmpty) {
      return selected;
    }
    final eligible = <String>[];
    for (final id in selected) {
      for (final source in sources) {
        if (source.id == id && sourceSupports(source, searchKind)) {
          eligible.add(id);
          break;
        }
      }
    }
    return eligible;
  }

  Future<void> search(String query, {bool recordRecent = true}) async {
    final q = query.trim();
    if (q.isEmpty) return;
    final link = extractSourceLink(q);
    if (link != null) {
      await _parseLink(link);
      return;
    }
    _linkGeneration++;
    parsedLink = null;
    linkError = null;
    linkParsing = false;
    lastQuery = q;
    if (recordRecent) {
      recentQueries.remove(q);
      recentQueries.insert(0, q);
      if (recentQueries.length > 10) {
        recentQueries.removeRange(10, recentQueries.length);
      }
    }
    if (selectedSourceIds.isEmpty) {
      error = '请至少选择一个音源。';
      notifyListeners();
      return;
    }
    if (_selectedOrderedSources().isEmpty) {
      error = '没有可用的已启用音源，请先在设置中启用音源。';
      notifyListeners();
      return;
    }
    final requested = _requestedSources();
    if (requested.isEmpty) {
      error = '当前选择的音源不支持${searchKind.label}搜索。';
      notifyListeners();
      return;
    }
    searching = true;
    error = null;
    notifyListeners();
    try {
      if (searchKind == SearchKind.song) {
        final result = await _api.searchOnline(
          q,
          requested,
          credentials: credentials?.call() ?? const {},
        );
        final rawGroups = result['groups'];
        groups = rawGroups is List
            ? rawGroups.whereType<Map>().map((raw) {
                final group = Map<String, dynamic>.from(raw);
                final source = '${group['source'] ?? ''}';
                final songs = group['songs'] is List
                    ? (group['songs'] as List)
                          .whereType<Map>()
                          .map(
                            (song) => RemoteTrack.fromJson(
                              Map<String, dynamic>.from(song),
                              fallbackSource: source,
                            ),
                          )
                          .toList()
                    : <RemoteTrack>[];
                return SourceResults(
                  source: source,
                  name: _sourceName(source),
                  tracks: songs,
                  error: '${group['error'] ?? ''}',
                );
              }).toList()
            : const [];
        collectionGroups = const [];
      } else {
        final result = await _api.searchOnlineCollections(
          searchKind,
          q,
          requested,
          credentials: credentials?.call() ?? const {},
        );
        final rawGroups = result['groups'];
        collectionGroups = rawGroups is List
            ? rawGroups.whereType<Map>().map((raw) {
                final group = Map<String, dynamic>.from(raw);
                final source = '${group['source'] ?? ''}';
                final playlists = group['playlists'] is List
                    ? (group['playlists'] as List)
                          .whereType<Map>()
                          .map(
                            (item) => RemotePlaylist.fromJson(
                              Map<String, dynamic>.from(item),
                            ),
                          )
                          .toList()
                    : <RemotePlaylist>[];
                return SourceCollectionResults(
                  source: source,
                  name: '${group['name'] ?? _sourceName(source)}',
                  playlists: playlists,
                  error: '${group['error'] ?? ''}',
                  skipped: group['skipped'] == true,
                  skipReason: '${group['skipReason'] ?? ''}',
                );
              }).toList()
            : const [];
        groups = const [];
      }
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
    } finally {
      searching = false;
      notifyListeners();
    }
  }

  /// Clears previous search state so a freshly opened search page starts on
  /// recent searches instead of stale results.
  void resetSearch() {
    _linkGeneration++;
    groups = const [];
    collectionGroups = const [];
    lastQuery = '';
    parsedLink = null;
    linkError = null;
    linkParsing = false;
    searching = false;
    error = null;
    notifyListeners();
  }

  Future<void> _parseLink(String link) async {
    final generation = ++_linkGeneration;
    groups = const [];
    collectionGroups = const [];
    lastQuery = '';
    parsedLink = null;
    linkError = null;
    error = null;
    linkParsing = true;
    notifyListeners();
    try {
      final source = await _api.detectSourceLink(link);
      final cookie = credentials?.call()[source] ?? '';
      final parsed = await _api.parseSourceLink(
        link,
        source: source,
        cookie: cookie,
      );
      if (generation != _linkGeneration) return;
      if (parsed.tracks.isEmpty && parsed.playlist == null) {
        linkError = '这个链接里没有找到可用的曲目。';
      } else {
        parsedLink = parsed;
      }
    } on ApiException catch (exception) {
      if (generation == _linkGeneration) {
        linkError = exception.friendlyMessage;
      }
    } catch (exception) {
      if (generation == _linkGeneration) {
        linkError = friendlyError(exception);
      }
    } finally {
      if (generation == _linkGeneration) {
        linkParsing = false;
        notifyListeners();
      }
    }
  }

  Future<void> setSearchKind(SearchKind kind) async {
    if (searchKind == kind) return;
    searchKind = kind;
    error = null;
    if (parsedLink != null || linkError != null || linkParsing) {
      notifyListeners();
      return;
    }
    if (lastQuery.isNotEmpty) {
      groups = const [];
      collectionGroups = const [];
    }
    notifyListeners();
    if (lastQuery.isNotEmpty) {
      await search(lastQuery, recordRecent: false);
    }
  }

  void toggleSource(String id, bool selected) {
    if (selected) {
      selectedSourceIds.add(id);
    } else {
      selectedSourceIds.remove(id);
    }
    notifyListeners();
  }
}
