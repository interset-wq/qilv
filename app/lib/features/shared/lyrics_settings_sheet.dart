import 'package:material_ui/material_ui.dart';

import '../../core/lyrics_preferences.dart';

Future<void> showLyricsSettingsSheet(
  BuildContext context, {
  required bool hasTranslation,
  required bool hasRomanization,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => _LyricsSettingsSheet(
      hasTranslation: hasTranslation,
      hasRomanization: hasRomanization,
    ),
  );
}

class _LyricsSettingsSheet extends StatelessWidget {
  const _LyricsSettingsSheet({
    required this.hasTranslation,
    required this.hasRomanization,
  });

  final bool hasTranslation;
  final bool hasRomanization;

  static String _offsetLabel(int offsetMs) {
    if (offsetMs == 0) return '同步';
    final seconds = (offsetMs.abs() / 1000).toStringAsFixed(1);
    return offsetMs > 0 ? '+${seconds}s 提前' : '-${seconds}s 延后';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prefs = LyricsPreferences.instance;
    return SafeArea(
      child: AnimatedBuilder(
        animation: prefs,
        builder: (context, _) => ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .78,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('歌词设置', style: theme.textTheme.titleMedium),
                    ),
                    TextButton(
                      onPressed: prefs.reset,
                      child: const Text('恢复默认'),
                    ),
                  ],
                ),
                Text(
                  '点击歌词任意一行可跳转到对应播放位置。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('显示翻译'),
                  subtitle: Text(hasTranslation ? '同时显示歌词译文' : '当前歌词没有译文'),
                  value: prefs.showTranslation,
                  onChanged: hasTranslation ? prefs.setShowTranslation : null,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('显示罗马音'),
                  subtitle: Text(hasRomanization ? '同时显示罗马音/注音' : '当前歌词没有罗马音'),
                  value: prefs.showRomanization,
                  onChanged: hasRomanization ? prefs.setShowRomanization : null,
                ),
                const Divider(height: 8),
                _AdjustRow(
                  label: '歌词字号',
                  value: '${(prefs.fontScale * 100).round()}%',
                  decreaseTooltip: '减小歌词字号',
                  increaseTooltip: '增大歌词字号',
                  onDecrease: prefs.fontScale <= LyricsPreferences.minFontScale
                      ? null
                      : () => prefs.adjustFontScale(-0.1),
                  onIncrease: prefs.fontScale >= LyricsPreferences.maxFontScale
                      ? null
                      : () => prefs.adjustFontScale(0.1),
                ),
                _AdjustRow(
                  label: '歌词偏移',
                  value: _offsetLabel(prefs.offsetMs),
                  decreaseTooltip: '歌词延后 0.5 秒',
                  increaseTooltip: '歌词提前 0.5 秒',
                  onDecrease: prefs.offsetMs <= LyricsPreferences.minOffsetMs
                      ? null
                      : () => prefs.adjustOffsetMs(-500),
                  onIncrease: prefs.offsetMs >= LyricsPreferences.maxOffsetMs
                      ? null
                      : () => prefs.adjustOffsetMs(500),
                ),
                const SizedBox(height: 4),
                Text(
                  '歌词比声音快时选择“延后”，歌词比声音慢时选择“提前”。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AdjustRow extends StatelessWidget {
  const _AdjustRow({
    required this.label,
    required this.value,
    required this.decreaseTooltip,
    required this.increaseTooltip,
    required this.onDecrease,
    required this.onIncrease,
  });

  final String label;
  final String value;
  final String decreaseTooltip;
  final String increaseTooltip;
  final VoidCallback? onDecrease;
  final VoidCallback? onIncrease;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          IconButton(
            tooltip: decreaseTooltip,
            onPressed: onDecrease,
            icon: const Icon(Icons.remove_rounded),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 92),
            child: Text(
              value,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: increaseTooltip,
            onPressed: onIncrease,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
    );
  }
}
