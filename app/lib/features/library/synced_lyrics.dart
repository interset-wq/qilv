import 'package:material_ui/material_ui.dart';

import '../../core/lyrics.dart';

class SyncedLyricsView extends StatelessWidget {
  const SyncedLyricsView({
    super.key,
    required this.rawLyrics,
    this.position = Duration.zero,
    this.padding = const EdgeInsets.fromLTRB(20, 4, 20, 24),
  });

  final String rawLyrics;
  final Duration position;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final parsed = parseLyrics(rawLyrics);
    final theme = Theme.of(context);
    if (!parsed.isTimed) {
      if (parsed.plain.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              '未找到可用歌词。',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        );
      }
      return SingleChildScrollView(
        padding: padding,
        child: SelectableText(
          parsed.plain,
          style: const TextStyle(height: 1.7),
        ),
      );
    }

    final active = parsed.activeIndexAt(position);
    return ListView.builder(
      padding: padding,
      itemCount: parsed.lines.length,
      itemBuilder: (context, index) {
        final line = parsed.lines[index];
        final isActive = index == active;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                line.text,
                style: theme.textTheme.bodyLarge?.copyWith(
                  height: 1.5,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w400,
                  color: isActive
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: .85,
                        ),
                ),
              ),
              if (line.translation.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    line.translation,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      height: 1.45,
                      color: isActive
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (line.romanization.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(
                    line.romanization,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: .8,
                      ),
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
