import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/android_library_bridge.dart';
import '../../core/api_client.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/settings_controller.dart';
import '../shared/mobile_ui.dart';
import 'settings_widgets.dart';

class SettingsLibraryPage extends StatefulWidget {
  const SettingsLibraryPage({super.key});

  @override
  State<SettingsLibraryPage> createState() => _SettingsLibraryPageState();
}

class _SettingsLibraryPageState extends State<SettingsLibraryPage> {
  Future<Map<String, dynamic>>? _summary;
  String? _removingRootPath;

  bool get _isAndroid => const AndroidLibraryBridge().isAndroid;

  @override
  void initState() {
    super.initState();
    _summary = context.read<ApiClient>().librarySummary();
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _reloadSummary() {
    setState(() {
      _summary = context.read<ApiClient>().librarySummary();
    });
  }

  Future<void> _rescan() async {
    final library = context.read<LibraryController>();
    final settings = context.read<SettingsController>();
    if (library.scanning) return;
    try {
      final count = await library.rescan(
        scanAllRoots: settings.scanAllLibraryRoots,
      );
      if (mounted) {
        _reloadSummary();
        _toast('扫描完成，本次索引 $count 首');
      }
    } catch (error) {
      if (mounted) _toast('扫描失败：${friendlyError(error)}');
    }
  }

  Future<void> _confirmRemoveRoot(LibraryRoot root) async {
    if (_removingRootPath != null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('移除曲库目录？'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Text(
              '将移除目录「${_rootTitle(root.path)}」并从曲库移除该目录下的已索引曲目。'
              '不会删除任何磁盘文件或 Android 文档，歌单中对应曲目记录也会一并移除。'
              '之后可以重新添加该目录。',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('移除目录'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _removingRootPath = root.path);
    try {
      final removed = await context.read<ApiClient>().removeLibraryRoot(
        root.path,
      );
      if (!mounted) return;
      try {
        await context.read<LibraryController>().refresh();
      } catch (_) {
        // The root is already removed; a later refresh updates the lists.
      }
      if (!mounted) return;
      _reloadSummary();
      _toast(removed > 0 ? '已移除目录，并从曲库移除 $removed 首曲目（文件未删除）' : '已移除目录（文件未删除）');
    } catch (error) {
      if (mounted) _toast('移除目录失败：${friendlyError(error)}');
    } finally {
      if (mounted) setState(() => _removingRootPath = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final library = context.watch<LibraryController>();
    final settings = context.watch<SettingsController>();
    final scanning = library.scanning;
    return SettingsPageScaffold(
      title: '曲库与扫描',
      children: [
        const SettingsSectionLabel('曲库'),
        QilvMobileCard(
          padding: const EdgeInsets.all(14),
          radius: 22,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SettingsIcon(Icons.library_music_outlined),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '音乐曲库',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        FutureBuilder<Map<String, dynamic>>(
                          future: _summary,
                          builder: (context, snapshot) {
                            if (snapshot.hasError) {
                              return Text(
                                '读取曲库统计失败',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  color: theme.colorScheme.error,
                                ),
                              );
                            }
                            final data = snapshot.data;
                            if (data == null) {
                              return Text(
                                '正在读取曲库信息…',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              );
                            }
                            final tracks = (data['trackCount'] as num?)
                                ?.toInt();
                            final favorites = (data['favoriteCount'] as num?)
                                ?.toInt();
                            final roots = (data['rootCount'] as num?)?.toInt();
                            return Text(
                              '${tracks ?? library.tracks.length} 首曲目 · '
                              '${favorites ?? library.favorites.length} 首收藏 · '
                              '${roots ?? library.roots.length} 个目录 · '
                              '${library.playlists.length} 个歌单',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Material(
                color: Colors.transparent,
                child: SwitchListTile(
                  secondary: const SettingsIcon(Icons.folder_copy_outlined),
                  title: Text(
                    '扫描所有库目录',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    '关闭时仅扫描 Music 和 Downloads；开启后重新扫描会包含所有已添加的音乐目录',
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                  ),
                  value: settings.scanAllLibraryRoots,
                  onChanged: settings.setScanAllLibraryRoots,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 2,
                  ),
                ),
              ),
              Divider(
                height: 1,
                indent: 62,
                color: theme.dividerColor.withValues(alpha: .7),
              ),
              Material(
                color: Colors.transparent,
                child: SwitchListTile(
                  secondary: const SettingsIcon(Icons.autorenew_rounded),
                  title: Text(
                    '回到应用时自动刷新曲库',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    '从后台回到前台时检查已添加目录中的新增与移除曲目',
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                  ),
                  value: settings.autoRefreshLibrary,
                  onChanged: settings.setAutoRefreshLibrary,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 2,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: scanning ? null : _rescan,
                      icon: scanning
                          ? const SizedBox.square(
                              dimension: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(scanning ? '正在扫描…' : '重新扫描曲库'),
                    ),
                  ),
                  if (scanning && _isAndroid) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () =>
                          const AndroidLibraryBridge().cancelScan(),
                      child: const Text('取消'),
                    ),
                  ],
                ],
              ),
              if (scanning && _isAndroid) ...[
                const SizedBox(height: 8),
                ValueListenableBuilder<int>(
                  valueListenable: AndroidLibraryBridge.scanProgress,
                  builder: (context, value, _) => Text(
                    '已发现 $value 首曲目',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                '默认扫描 Music 和 Downloads 目录；曲库和目录会持久化保存，启动时不会重复全量扫描；外部文件变化可通过重新扫描或回到应用时自动刷新同步。',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  height: 1.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (library.roots.isNotEmpty) ...[
          const SettingsSectionLabel('已添加的音乐目录'),
          QilvMobileCard(
            padding: EdgeInsets.zero,
            radius: 22,
            child: Material(
              color: Colors.transparent,
              child: Column(
                children: [
                  for (var i = 0; i < library.roots.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 62,
                        color: theme.dividerColor.withValues(alpha: .7),
                      ),
                    ListTile(
                      leading: const SettingsIcon(Icons.folder_outlined),
                      title: Text(
                        _rootTitle(library.roots[i].path),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        library.roots[i].path.startsWith('content://')
                            ? 'Android 系统目录授权 · 仅建立索引'
                            : '本地文件夹 · 仅建立索引',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                        ),
                      ),
                      trailing: _removingRootPath == library.roots[i].path
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : IconButton(
                              tooltip: '移除目录',
                              onPressed: _removingRootPath == null
                                  ? () => _confirmRemoveRoot(library.roots[i])
                                  : null,
                              icon: const Icon(
                                Icons.folder_delete_outlined,
                                size: 20,
                              ),
                            ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              '移除目录只会清除目录记录和曲库索引，不会删除磁盘文件或 Android 文档。',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

String _rootTitle(String path) {
  if (!path.startsWith('content://')) return path;
  final segments = Uri.tryParse(path)?.pathSegments ?? const <String>[];
  if (segments.length >= 2 && segments[0] == 'tree' && segments[1].isNotEmpty) {
    return segments[1];
  }
  return path;
}
