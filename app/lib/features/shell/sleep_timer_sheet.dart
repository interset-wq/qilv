import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/player_controller.dart';

Future<void> showSleepTimerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _SleepTimerSheet(),
  );
}

const _sleepPresets = [15, 30, 45, 60, 90];

class _SleepTimerSheet extends StatefulWidget {
  const _SleepTimerSheet();

  @override
  State<_SleepTimerSheet> createState() => _SleepTimerSheetState();
}

class _SleepTimerSheetState extends State<_SleepTimerSheet> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (context.read<PlayerController>().sleepAt != null) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final theme = Theme.of(context);
    final remaining = player.sleepRemaining;
    final summary = remaining != null
        ? '将在 ${_format(remaining)} 后暂停播放'
        : player.sleepAfterCurrent
        ? '当前歌曲结束后暂停，不再自动播放下一首'
        : '倒计时结束或当前歌曲结束后自动暂停播放';
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.bedtime_outlined,
                  size: 21,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '定时关闭',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (player.sleepActive)
                  TextButton(
                    onPressed: () {
                      player.clearSleepTimer();
                      Navigator.of(context).pop();
                    },
                    child: const Text('关闭定时'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              summary,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            _SleepOption(
              icon: Icons.music_note_rounded,
              title: '播完当前歌曲',
              subtitle: '当前曲目结束后停止播放',
              selected: player.sleepAfterCurrent,
              onTap: () {
                player.setSleepAfterCurrent(true);
                Navigator.of(context).pop();
              },
            ),
            for (final minutes in _sleepPresets)
              _SleepOption(
                icon: Icons.timer_outlined,
                title: '$minutes 分钟',
                subtitle:
                    remaining != null &&
                        player.sleepDuration == Duration(minutes: minutes)
                    ? '剩余 ${_format(remaining)}'
                    : '${_durationLabel(minutes)}后暂停播放',
                selected:
                    player.sleepAt != null &&
                    player.sleepDuration == Duration(minutes: minutes),
                onTap: () {
                  player.setSleepTimer(Duration(minutes: minutes));
                  Navigator.of(context).pop();
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _SleepOption extends StatelessWidget {
  const _SleepOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: selected
            ? theme.colorScheme.primaryContainer.withValues(alpha: .7)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          leading: Icon(
            icon,
            size: 21,
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
          ),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? theme.colorScheme.primary : null,
            ),
          ),
          subtitle: Text(subtitle, style: const TextStyle(fontSize: 11.5)),
          trailing: selected
              ? Icon(
                  Icons.check_circle_rounded,
                  color: theme.colorScheme.primary,
                )
              : null,
          onTap: onTap,
        ),
      ),
    );
  }
}

String _durationLabel(int minutes) {
  if (minutes < 60) return '$minutes 分钟';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '$hours 小时' : '$hours 小时 $rest 分钟';
}

String _format(Duration value) {
  final totalSeconds = value.inSeconds.clamp(0, 24 * 3600);
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
}
