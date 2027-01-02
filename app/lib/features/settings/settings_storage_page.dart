import 'package:material_ui/material_ui.dart';

import '../../core/android_library_bridge.dart';
import '../../core/models.dart';
import '../../core/user_error.dart';
import '../shared/mobile_ui.dart';
import 'settings_widgets.dart';

class SettingsStoragePage extends StatefulWidget {
  const SettingsStoragePage({super.key});

  @override
  State<SettingsStoragePage> createState() => _SettingsStoragePageState();
}

class _SettingsStoragePageState extends State<SettingsStoragePage> {
  Future<PlaybackCacheInfo>? _cache;
  bool _clearingCache = false;

  @override
  void initState() {
    super.initState();
    if (const AndroidLibraryBridge().isAndroid) {
      _cache = const AndroidLibraryBridge().cacheInfo();
    } else {
      _cache = Future.value(PlaybackCacheInfo.empty());
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _clearCache() async {
    if (_clearingCache) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清理播放缓存？'),
        content: const Text('已暂存到应用私有目录的在线播放副本会被删除，下次播放时需要重新读取原文件。原音乐文件不会被修改。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清理'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _clearingCache = true);
    try {
      final info = await const AndroidLibraryBridge().clearCache();
      if (!mounted) return;
      setState(() => _cache = Future.value(info));
      _toast('播放缓存已清理');
    } catch (error) {
      if (mounted) _toast('清理缓存失败：${friendlyError(error)}');
    } finally {
      if (mounted) setState(() => _clearingCache = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SettingsPageScaffold(
      title: '存储',
      children: [
        const SettingsSectionLabel('存储'),
        QilvMobileCard(
          padding: const EdgeInsets.all(14),
          radius: 22,
          child: FutureBuilder<PlaybackCacheInfo>(
            future: _cache,
            builder: (context, snapshot) {
              final info = snapshot.data;
              final failed = snapshot.hasError;
              final loading =
                  snapshot.connectionState != ConnectionState.done && !failed;
              final subtitle = failed
                  ? '读取缓存信息失败'
                  : loading
                  ? '正在读取缓存占用…'
                  : '${info!.count} 个临时文件 · ${info.sizeLabel} / 上限 ${info.limitLabel}';
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const SettingsIcon(Icons.sd_storage_outlined),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '播放缓存',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              subtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12,
                                color: failed
                                    ? theme.colorScheme.error
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '刷新缓存信息',
                        onPressed: _clearingCache
                            ? null
                            : () => setState(() {
                                _cache = const AndroidLibraryBridge()
                                    .cacheInfo();
                              }),
                        icon: const Icon(Icons.refresh_rounded, size: 19),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed:
                          _clearingCache || failed || (info?.bytes ?? 0) == 0
                          ? null
                          : _clearCache,
                      child: _clearingCache
                          ? const SizedBox.square(
                              dimension: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('清理缓存'),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
