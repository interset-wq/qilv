import 'package:material_ui/material_ui.dart';

import '../../core/android_library_bridge.dart';
import '../../core/models.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import '../../core/user_error.dart';

/// Secondary page showing playback cache usage and clear action.
class CachePage extends StatefulWidget {
  const CachePage({super.key});

  @override
  State<CachePage> createState() => _CachePageState();
}

class _CachePageState extends State<CachePage> {
  PlaybackCacheInfo? _info;
  Object? _error;
  bool _loading = true;
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final info = await const AndroidLibraryBridge().cacheInfo();
      if (!mounted) return;
      setState(() {
        _info = info;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(error);
        _loading = false;
      });
    }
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
      if (!mounted) return;
      setState(() {
        _info = info;
        _error = null;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('播放缓存已清理')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('清理缓存失败：${friendlyError(error)}')));
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = _info;
    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        title: const Text('播放缓存'),
        actions: [
          IconButton(
            tooltip: '刷新缓存信息',
            onPressed: _loading || _clearing ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          if (_loading && info == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 64),
              child: QilvLoadingView(label: '正在读取缓存占用…'),
            )
          else if (_error != null && info == null)
            QilvErrorBanner(message: '读取缓存信息失败：$_error', onRetry: _load)
          else if (info != null) ...[
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Icon(
                            Icons.sd_storage_outlined,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '已用空间',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                info.sizeLabel,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -.5,
                                ),
                              ),
                              Text(
                                '${info.count} 个临时文件 · 上限 ${info.limitLabel}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    LinearProgressIndicator(
                      value: info.limit > 0
                          ? (info.bytes / info.limit).clamp(0, 1).toDouble()
                          : 0,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            QilvNoteCard(
              icon: Icons.shield_outlined,
              child: Text(
                '在线播放的临时副本保存在应用私有目录。清理后下次播放需要重新读取原文件，不会修改原音乐文件。',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _clearing || info.bytes == 0 ? null : _clearCache,
                icon: _clearing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.delete_sweep_outlined, size: 18),
                label: Text(_clearing ? '正在清理…' : '清理播放缓存'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
