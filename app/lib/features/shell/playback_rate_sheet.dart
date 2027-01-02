import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/playback_rate.dart';
import '../../core/player_controller.dart';

/// Opens the playback speed selector for the current player.
Future<void> showPlaybackRateSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => const _PlaybackRateSheet(),
  );
}

class _PlaybackRateSheet extends StatelessWidget {
  const _PlaybackRateSheet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final player = context.watch<PlayerController>();
    final current = player.playbackRate;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '播放速度',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  formatPlaybackRate(current),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '调整当前播放速度，设置会保留到下次手动更改。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final rate in playbackRatePresets)
                  ChoiceChip(
                    label: Text(formatPlaybackRate(rate)),
                    selected: (current - rate).abs() < 0.001,
                    onSelected: (_) => player.setPlaybackRate(rate),
                  ),
              ],
            ),
            if ((current - 1.0).abs() > 0.001) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => player.setPlaybackRate(1.0),
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('恢复 1.0x'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
