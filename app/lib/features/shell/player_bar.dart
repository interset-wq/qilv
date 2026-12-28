import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/player_controller.dart';
import '../../theme/app_theme.dart';

class PlayerBar extends StatelessWidget {
  const PlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerController>(
      builder: (context, player, _) {
        final track = player.current;
        if (track == null) return const SizedBox.shrink();
        final totalMs = player.duration.inMilliseconds;
        final currentMs = player.position.inMilliseconds;
        final progress = totalMs <= 0 ? 0.0 : (currentMs / totalMs).clamp(0, 1);
        final theme = Theme.of(context);
        return Container(
          height: 82,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(top: BorderSide(color: theme.dividerColor)),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: QilvColors.jade.withValues(alpha: .15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.graphic_eq_rounded,
                  color: QilvColors.jade,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      track.artist.isEmpty ? track.album : track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '上一首',
                onPressed: player.previous,
                icon: const Icon(Icons.skip_previous_rounded),
              ),
              IconButton.filled(
                tooltip: player.playing ? '暂停' : '播放',
                onPressed: player.toggle,
                icon: Icon(
                  player.playing
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                ),
              ),
              IconButton(
                tooltip: '下一首',
                onPressed: player.next,
                icon: const Icon(Icons.skip_next_rounded),
              ),
              const SizedBox(width: 12),
              if (MediaQuery.sizeOf(context).width > 760)
                Expanded(
                  flex: 4,
                  child: Slider(
                    value: progress.toDouble(),
                    onChanged: totalMs <= 0
                        ? null
                        : (value) => player.seek(
                            Duration(milliseconds: (value * totalMs).round()),
                          ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
