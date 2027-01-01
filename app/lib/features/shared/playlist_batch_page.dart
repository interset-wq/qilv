import 'package:material_ui/material_ui.dart';

import 'cover_art.dart';

/// Display data rendered for one selectable row in a batch page.
class PlaylistBatchItemData {
  const PlaylistBatchItemData({
    required this.title,
    this.subtitle = '',
    this.duration = '',
    this.coverSeed,
    this.coverUrl = '',
    this.source = '',
  });

  final String title;
  final String subtitle;
  final String duration;
  final Object? coverSeed;
  final String coverUrl;
  final String source;
}

/// One action shown in the batch page footer. Actions receive only the checked
/// items and return `true` when the page should close with a changed result.
typedef PlaylistBatchActionRunner<T> = Future<bool?> Function(
  BuildContext context,
  List<T> selected,
);

class PlaylistBatchAction<T> {
  const PlaylistBatchAction({
    required this.icon,
    required this.label,
    required this.onRun,
  });

  final IconData icon;
  final String label;
  final PlaylistBatchActionRunner<T> onRun;
}

/// Shared first-select-then-act page used by local and remote playlist views.
class PlaylistBatchPage<T> extends StatefulWidget {
  const PlaylistBatchPage({
    super.key,
    required this.items,
    required this.describe,
    required this.actions,
    this.title = '批量操作',
    this.emptyMessage = '没有可操作的曲目',
  });

  final List<T> items;
  final PlaylistBatchItemData Function(T item) describe;
  final List<PlaylistBatchAction<T>> actions;
  final String title;
  final String emptyMessage;

  @override
  State<PlaylistBatchPage<T>> createState() => _PlaylistBatchPageState<T>();
}

class _PlaylistBatchPageState<T> extends State<PlaylistBatchPage<T>> {
  final Set<int> _selected = {};
  bool _running = false;

  bool get _allSelected =>
      widget.items.isNotEmpty && _selected.length == widget.items.length;

  bool get _partlySelected => _selected.isNotEmpty && !_allSelected;

  List<T> get _selectedItems => [
    for (var i = 0; i < widget.items.length; i++)
      if (_selected.contains(i)) widget.items[i],
  ];

  void _toggle(int index) {
    setState(() {
      if (!_selected.add(index)) _selected.remove(index);
    });
  }

  void _toggleAll() {
    setState(() {
      if (_allSelected) {
        _selected.clear();
      } else {
        _selected.addAll(List.generate(widget.items.length, (index) => index));
      }
    });
  }

  Future<void> _runAction(PlaylistBatchAction<T> action) async {
    final selected = _selectedItems;
    if (selected.isEmpty || _running) return;
    setState(() => _running = true);
    try {
      final closePage = await action.onRun(context, selected);
      if (closePage == true && mounted) {
        Navigator.of(context).maybePop(true);
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = _selected.isNotEmpty && !_running;
    final hasActions = widget.actions.isNotEmpty;
    final checkboxValue = _allSelected
        ? true
        : (_partlySelected ? null : false);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: Text(widget.title),
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: '返回',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: _toggleAll,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Checkbox(
                              tristate: true,
                              value: checkboxValue,
                              onChanged: (_) => _toggleAll(),
                            ),
                            Text(
                              '全选',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '已选择 ${_selected.length} / ${widget.items.length} 首',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: widget.items.isEmpty
                    ? Center(
                        child: Text(
                          widget.emptyMessage,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: widget.items.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) =>
                            _trackRow(context, index),
                      ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: hasActions
          ? SafeArea(
              top: false,
              child: Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(
                    top: BorderSide(
                      color: theme.dividerColor.withValues(alpha: .7),
                    ),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(16, 9, 16, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      enabled
                          ? '将对已勾选的 ${_selected.length} 首曲目执行操作'
                          : _running
                          ? '正在执行操作…'
                          : '请先勾选要操作的曲目',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: enabled
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                        fontWeight: enabled ? FontWeight.w600 : null,
                      ),
                    ),
                    const SizedBox(height: 8),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final count = widget.actions.length;
                        final columns = count <= 3
                            ? count
                            : (constraints.maxWidth >= 520 ? count : 2);
                        const gap = 8.0;
                        final width =
                            (constraints.maxWidth - gap * (columns - 1)) /
                            columns;
                        return Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: [
                            for (final action in widget.actions)
                              SizedBox(
                                width: width,
                                child: _actionButton(
                                  context,
                                  action,
                                  onPressed: enabled
                                      ? () => _runAction(action)
                                      : null,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _trackRow(BuildContext context, int index) {
    final theme = Theme.of(context);
    final item = widget.items[index];
    final data = widget.describe(item);
    final selected = _selected.contains(index);
    return Material(
      color: selected
          ? theme.colorScheme.primaryContainer.withValues(alpha: .45)
          : Colors.transparent,
      child: InkWell(
        onTap: () => _toggle(index),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 7, 16, 7),
          child: Row(
            children: [
              Checkbox(value: selected, onChanged: (_) => _toggle(index)),
              QilvCoverArt(
                seed: data.coverSeed ?? data.title,
                size: 44,
                radius: 11,
                coverUrl: data.coverUrl,
                source: data.source,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                    if (data.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        data.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (data.duration.isNotEmpty)
                Text(
                  data.duration,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actionButton(
    BuildContext context,
    PlaylistBatchAction<T> action, {
    required VoidCallback? onPressed,
  }) {
    return FilledButton.tonalIcon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
      icon: Icon(action.icon, size: 18),
      label: Text(action.label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}
