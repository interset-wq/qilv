import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/android_library_bridge.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';

class ToolboxPage extends StatefulWidget {
  const ToolboxPage({super.key});

  @override
  State<ToolboxPage> createState() => _ToolboxPageState();
}

class _ToolboxPageState extends State<ToolboxPage> {
  late Future<List<List<LocalTrack>>> _duplicates;
  late Future<PlaybackCacheInfo> _cache;
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    _duplicates = context.read<ApiClient>().duplicates();
    _cache = const AndroidLibraryBridge().cacheInfo();
  }

  void _reload() {
    setState(() {
      _duplicates = context.read<ApiClient>().duplicates();
      _cache = const AndroidLibraryBridge().cacheInfo();
    });
  }

  void _refreshCache() {
    setState(() {
      _cache = const AndroidLibraryBridge().cacheInfo();
    });
  }

  Future<void> _clearCache() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清理播放缓存？'),
        content: const Text('已暂存到应用私有目录的在线播放副本会被删除，下次播放时需要重新读取原文件。原音乐文件不会被修改。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清理'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _clearing = true);
    try {
      final info = await const AndroidLibraryBridge().clearCache();
      if (mounted) {
        setState(() {
          _cache = Future.value(info);
        });
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('播放缓存已清理')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('清理缓存失败：$error')));
      }
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final padding = MediaQuery.sizeOf(context).width > 900 ? 36.0 : 20.0;
    final isAndroid = const AndroidLibraryBridge().isAndroid;
    return Padding(
      padding: EdgeInsets.fromLTRB(padding, 28, padding, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('音乐工具箱', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            '先识别问题，再决定怎么处理；工具不会在未确认时删除或覆盖文件。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 22),
          if (isAndroid) ...[_cacheCard(context), const SizedBox(height: 14)],
          Expanded(
            child: ListView(
              children: [
                _duplicateCard(context),
                const SizedBox(height: 16),
                FutureBuilder<List<List<LocalTrack>>>(
                  future: _duplicates,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.hasError) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(
                            '无法检查重复项：${snapshot.error}',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      );
                    }
                    final groups = snapshot.data ?? const [];
                    if (groups.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Column(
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
                              '扫描曲库后可以再检查一次。',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    return Column(
                      children: [
                        for (var index = 0; index < groups.length; index++) ...[
                          _duplicateGroup(context, index + 1, groups[index]),
                          const SizedBox(height: 12),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _cacheCard(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: FutureBuilder<PlaybackCacheInfo>(
          future: _cache,
          builder: (context, snapshot) {
            final info = snapshot.data;
            final subtitle = info == null
                ? '正在读取缓存占用…'
                : '${info.count} 个临时文件 · ${info.sizeLabel} / 上限 ${info.limitLabel}';
            return Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(Icons.sd_storage_outlined),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('播放缓存', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: '刷新缓存信息',
                      onPressed: _clearing ? null : _refreshCache,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    TextButton(
                      onPressed: _clearing || (info?.bytes ?? 0) == 0
                          ? null
                          : _clearCache,
                      child: _clearing
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('清理缓存'),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _duplicateCard(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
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
                  Text('检查重复曲目', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    '按文件大小、标题和歌手分组，只提供候选列表，不会自动删除文件。',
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
    );
  }

  Widget _duplicateGroup(
    BuildContext context,
    int number,
    List<LocalTrack> tracks,
  ) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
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
