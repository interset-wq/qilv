import 'package:material_ui/material_ui.dart';

import '../../core/library_controller.dart';
import '../../core/local_track_sort.dart';

/// Popup menu for choosing how local song lists are sorted.
class LocalTrackSortButton extends StatelessWidget {
  const LocalTrackSortButton({
    super.key,
    required this.library,
    this.compact = false,
  });

  final LibraryController library;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final theme = Theme.of(context);
        final active = library.sortOrder != LocalTrackSort.defaultOrder;
        return PopupMenuButton<LocalTrackSort>(
          tooltip: '排序方式：${library.sortOrder.label}',
          initialValue: library.sortOrder,
          position: PopupMenuPosition.under,
          onSelected: library.setSortOrder,
          itemBuilder: (_) => [
            for (final order in LocalTrackSort.values)
              CheckedPopupMenuItem<LocalTrackSort>(
                value: order,
                checked: order == library.sortOrder,
                child: Text(order.label),
              ),
          ],
          child: Semantics(
            button: true,
            label: '排序方式：${library.sortOrder.label}',
            child: Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active
                    ? theme.colorScheme.primaryContainer.withValues(alpha: .55)
                    : null,
                border: Border.all(
                  color: active
                      ? theme.colorScheme.primary.withValues(alpha: .55)
                      : theme.colorScheme.outlineVariant,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.sort_rounded,
                size: 18,
                color: active
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        );
      },
    );
  }
}
