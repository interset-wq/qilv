/// Round-robins lists from multiple sources so every provider gets
/// representation near the top of a combined feed.
List<T> interleaveSourceItems<T>(Iterable<List<T>> groups, {int limit = 0}) {
  final lists = [
    for (final group in groups)
      if (group.isNotEmpty) group,
  ];
  if (lists.isEmpty) return const [];
  final result = <T>[];
  var index = 0;
  var added = true;
  while (added && (limit <= 0 || result.length < limit)) {
    added = false;
    for (final list in lists) {
      if (index >= list.length) continue;
      result.add(list[index]);
      added = true;
      if (limit > 0 && result.length >= limit) break;
    }
    index++;
  }
  return result;
}

/// Picks items for the feed under [sourceFilter] (`all` or a provider id).
/// `all` interleaves every source up to [allLimit]; a single source shows more
/// of its own list up to [sourceLimit].
List<T> selectFeedItems<T>({
  required Map<String, List<T>> bySource,
  required List<String> sourceOrder,
  required String sourceFilter,
  int allLimit = 8,
  int sourceLimit = 12,
}) {
  if (sourceFilter != 'all') {
    final items = bySource[sourceFilter] ?? const [];
    return items.take(sourceLimit).toList();
  }
  final groups = <List<T>>[];
  for (final sourceId in sourceOrder) {
    final items = bySource[sourceId];
    if (items != null && items.isNotEmpty) groups.add(items);
  }
  return interleaveSourceItems(groups, limit: allLimit);
}
