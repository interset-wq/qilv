import 'package:flutter_test/flutter_test.dart';
import 'package:qilv/core/discovery_feed.dart';

void main() {
  test('interleaveSourceItems gives every source a top slot', () {
    final items = interleaveSourceItems([
      ['n1', 'n2', 'n3'],
      ['q1', 'q2'],
      ['k1'],
    ], limit: 6);
    expect(items, ['n1', 'q1', 'k1', 'n2', 'q2', 'n3']);
  });

  test(
    'selectFeedItems mixes sources for all and expands one source filter',
    () {
      final bySource = {
        'netease': ['n1', 'n2', 'n3'],
        'qq': ['q1', 'q2'],
        'kugou': ['k1', 'k2'],
      };
      expect(
        selectFeedItems(
          bySource: bySource,
          sourceOrder: ['netease', 'qq', 'kugou'],
          sourceFilter: 'all',
          allLimit: 5,
        ),
        ['n1', 'q1', 'k1', 'n2', 'q2'],
      );
      expect(
        selectFeedItems(
          bySource: bySource,
          sourceOrder: ['netease', 'qq', 'kugou'],
          sourceFilter: 'qq',
          sourceLimit: 2,
        ),
        ['q1', 'q2'],
      );
      expect(
        selectFeedItems(
          bySource: bySource,
          sourceOrder: ['netease', 'qq'],
          sourceFilter: 'missing',
        ),
        isEmpty,
      );
    },
  );
}
