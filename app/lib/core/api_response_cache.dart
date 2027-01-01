/// Small TTL cache for idempotent JSON API responses with in-flight dedupe.
class ApiResponseCache {
  ApiResponseCache({this.maxEntries = 160});

  final int maxEntries;
  final Map<String, _CacheEntry> _entries = {};
  final Map<String, Future<Map<String, dynamic>>> _inflight = {};

  Future<Map<String, dynamic>> fetch(
    String key,
    Duration ttl,
    Future<Map<String, dynamic>> Function() loader, {
    bool refresh = false,
  }) async {
    if (!refresh) {
      final cached = _entries[key];
      if (cached != null) {
        if (cached.expiresAt.isAfter(DateTime.now())) return cached.data;
        _entries.remove(key);
      }
      final pending = _inflight[key];
      if (pending != null) return pending;
    }
    final future = loader();
    _inflight[key] = future;
    try {
      final data = await future;
      if (!_entries.containsKey(key) && _entries.length >= maxEntries) {
        _entries.remove(_entries.keys.first);
      }
      _entries[key] = _CacheEntry(data, DateTime.now().add(ttl));
      return data;
    } finally {
      if (identical(_inflight[key], future)) _inflight.remove(key);
    }
  }

  void clear() {
    _entries.clear();
    _inflight.clear();
  }
}

class _CacheEntry {
  const _CacheEntry(this.data, this.expiresAt);

  final Map<String, dynamic> data;
  final DateTime expiresAt;
}
