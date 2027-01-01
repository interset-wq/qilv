import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/player_controller.dart';
import '../shared/mobile_ui.dart';

Future<void> showSleepTimerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _SleepTimerSheet(),
  );
}

const _timePresets = [15, 30, 60, 90];
const _trackPresets = [1, 2, 3, 5];

class _SleepTimerSheet extends StatefulWidget {
  const _SleepTimerSheet();

  @override
  State<_SleepTimerSheet> createState() => _SleepTimerSheetState();
}

class _SleepTimerSheetState extends State<_SleepTimerSheet> {
  Timer? _ticker;
  bool _initialized = false;
  bool _finishCurrent = false;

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _finishCurrent = context.read<PlayerController>().sleepFinishCurrent;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _chooseCustomMinutes() async {
    final minutes = await showDialog<int>(
      context: context,
      builder: (_) => const _CustomSleepDialog(),
    );
    if (minutes == null || !mounted) return;
    context.read<PlayerController>().setSleepTimer(
      Duration(minutes: minutes),
      finishCurrent: _finishCurrent,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final theme = Theme.of(context);
    final remaining = player.sleepRemaining;
    final summary = _sleepSummary(player, remaining);
    final durationMinutes = player.sleepDuration?.inMinutes;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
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
                    '定时',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 21),
                ),
              ],
            ),
            if (summary != null) ...[
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: .65,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.hourglass_bottom_rounded,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        summary,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        player.clearSleepTimer();
                        Navigator.of(context).pop();
                      },
                      child: const Text('关闭定时'),
                    ),
                  ],
                ),
              ),
            ] else ...[
              const SizedBox(height: 2),
              Text(
                '按时间或集数自动暂停播放',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '按时间',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () =>
                            setState(() => _finishCurrent = !_finishCurrent),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox.square(
                                dimension: 22,
                                child: Checkbox(
                                  value: _finishCurrent,
                                  shape: const CircleBorder(),
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  visualDensity: VisualDensity.compact,
                                  onChanged: (value) => setState(
                                    () => _finishCurrent = value == true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '播完整集声音再停止',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final minutes in _timePresets)
                        QilvMobilePill(
                          label: '$minutes分',
                          selected:
                              player.sleepAt != null &&
                              durationMinutes == minutes,
                          onTap: () {
                            player.setSleepTimer(
                              Duration(minutes: minutes),
                              finishCurrent: _finishCurrent,
                            );
                            Navigator.of(context).pop();
                          },
                        ),
                      QilvMobilePill(
                        label: '自定义',
                        selected:
                            player.sleepAt != null &&
                            durationMinutes != null &&
                            !_timePresets.contains(durationMinutes),
                        onTap: _chooseCustomMinutes,
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    '按集数',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final count in _trackPresets)
                        QilvMobilePill(
                          label: count == 1 ? '播完本集' : '播完$count集',
                          selected:
                              player.sleepTracksRemaining == count &&
                              player.sleepAt == null &&
                              !player.sleepWaitingForTrack,
                          onTap: () {
                            player.setSleepAfterTracks(count);
                            Navigator.of(context).pop();
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomSleepDialog extends StatefulWidget {
  const _CustomSleepDialog();

  @override
  State<_CustomSleepDialog> createState() => _CustomSleepDialogState();
}

class _CustomSleepDialogState extends State<_CustomSleepDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed < 1 || parsed > 1440) {
      setState(() => _error = '请输入 1 - 1440 分钟');
      return;
    }
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('自定义定时'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: '分钟',
          hintText: '1 - 1440',
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('确定')),
      ],
    );
  }
}

String? _sleepSummary(PlayerController player, Duration? remaining) {
  if (player.sleepWaitingForTrack) return '等待当前曲目播完后暂停';
  if (remaining != null) {
    final suffix = player.sleepFinishCurrent ? '（播完当前曲目后）' : '';
    return '将在 ${_format(remaining)} 后暂停$suffix';
  }
  final tracks = player.sleepTracksRemaining;
  if (tracks <= 0) return null;
  return tracks == 1 ? '播完本集后暂停' : '播完 $tracks 集后暂停';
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
