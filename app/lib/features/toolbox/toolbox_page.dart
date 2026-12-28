import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';

class ToolboxPage extends StatefulWidget {
  const ToolboxPage({super.key});

  @override
  State<ToolboxPage> createState() => _ToolboxPageState();
}

class _ToolboxPageState extends State<ToolboxPage> {
  late Future<List<List<LocalTrack>>> _duplicates;

  @override
  void initState() {
    super.initState();
    _duplicates = context.read<ApiClient>().duplicates();
  }

  void _reload() {
    setState(() {
      _duplicates = context.read<ApiClient>().duplicates();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        MediaQuery.sizeOf(context).width > 900 ? 36 : 20,
        28,
        MediaQuery.sizeOf(context).width > 900 ? 36 : 20,
        14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('音乐工具箱', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            '先识别问题，再决定怎么处理。栖律不会未经确认删除或覆盖文件。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 22),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.copy_all_rounded),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('疑似重复曲目', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text(
                          '按文件大小、曲名和歌手分组，只提供检查线索，不会自动删除。',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '重新检查',
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: FutureBuilder<List<List<LocalTrack>>>(
              future: _duplicates,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      '无法检查曲库：${snapshot.error}',
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                final groups = snapshot.data ?? const [];
                if (groups.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.library_add_check_rounded,
                          size: 38,
                          color: theme.colorScheme.secondary,
                        ),
                        const SizedBox(height: 12),
                        const Text('暂未发现明显的重复候选'),
                        const SizedBox(height: 5),
                        Text(
                          '重新扫描曲库后再检查一次。',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return ListView.separated(
                  itemCount: groups.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) =>
                      _duplicateGroup(context, index + 1, groups[index]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _duplicateGroup(
    BuildContext context,
    int number,
    List<LocalTrack> tracks,
  ) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '候选 $number · ${tracks.first.title}',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final track in tracks)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    const Icon(Icons.audio_file_outlined, size: 17),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        track.path,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(track.sizeLabel, style: theme.textTheme.labelSmall),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
