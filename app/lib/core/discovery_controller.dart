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

class DiscoveryController extends ChangeNotifier {
  DiscoveryController(this._api, {this.credentials});

  final ApiClient _api;
  final Map<String, String> Function()? credentials;
  List<MusicSource> sources = const [];
  List<SourceResults> groups = const [];
  final Set<String> selectedSourceIds = {};
  String? error;
  bool searching = false;
  final List<String> recentQueries = <String>[];

  Future<void> load() async {
    try {
      sources = await _api.sources();
      selectedSourceIds.addAll(sources.map((source) => source.id));
      error = null;
    } on ApiException catch (exception) {
      error = exception.message;
    }
    notifyListeners();
  }

  Future<void> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    recentQueries.remove(q);
    recentQueries.insert(0, q);
    if (recentQueries.length > 10) {
      recentQueries.removeRange(10, recentQueries.length);
    }
    if (selectedSourceIds.isEmpty) {
      error = '请至少选择一个音源。';
      notifyListeners();
      return;
    }
    searching = true;
    error = null;
    notifyListeners();
    try {
      final result = await _api.searchOnline(
        q,
        selectedSourceIds.toList(),
        credentials: credentials?.call() ?? const {},
      );
      final rawGroups = result['groups'];
      groups = rawGroups is List
          ? rawGroups.whereType<Map>().map((raw) {
              final group = Map<String, dynamic>.from(raw);
              final source = '${group['source'] ?? ''}';
              final sourceName =
                  sources
                      .where((item) => item.id == source)
                      .map((item) => item.name)
                      .firstOrNull ??
                  source;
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
                name: sourceName,
                tracks: songs,
                error: '${group['error'] ?? ''}',
              );
            }).toList()
          : const [];
    } on ApiException catch (exception) {
      error = exception.friendlyMessage;
    } finally {
      searching = false;
      notifyListeners();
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
