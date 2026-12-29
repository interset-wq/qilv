import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/android_library_bridge.dart';
import '../../core/api_client.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'downloads_card.dart';

class ToolboxPage extends StatefulWidget {
  const ToolboxPage({super.key});

  @override
  State<ToolboxPage> createState() => _ToolboxPageState();
}

class _ToolboxPageState extends State<ToolboxPage> {
  late Future<List<List<LocalTrack>>> _duplicates;
  late Future<PlaybackCacheInfo> _cache;
  bool _clearing = false;
  bool _backupBusy = false;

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

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _exportBackup() async {
    setState(() => _backupBusy = true);
    try {
      final backup = await context.read<ApiClient>().exportBackup();
      if (!mounted) return;
      final payload = const JsonEncoder.withIndent('  ').convert(backup);
      final date = DateTime.now().toIso8601String().split('T').first;
      final uri = await FilePicker.saveFile(
        fileName: 'qilv-backup-$date.json',
        bytes: Uint8List.fromList(utf8.encode(payload)),
        mimeType: 'application/json',
        dialogTitle: '导出栖律备份',
      );
      if (uri != null) _showMessage('备份已导出');
    } catch (error) {
      _showMessage('导出备份失败：$error');
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _importBackup() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (picked.isEmpty || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('导入备份？'),
        content: const Text('备份会以合并方式导入：新增目录、曲目、收藏和歌单，不会删除本机已有的内容。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _backupBusy = true);
    try {
      final bytes = await picked.first.readAsBytes();
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map) {
        throw const FormatException('备份文件格式不正确');
      }
      if (!mounted) return;
      final summary = await context.read<ApiClient>().importBackup(
        Map<String, dynamic>.from(decoded),
      );
      if (!mounted) return;
      await context.read<LibraryController>().refresh();
      if (!mounted) return;
      _reload();
      _showMessage(
        '已导入：${summary['tracks'] ?? 0} 首曲目、${summary['playlists'] ?? 0} 个歌单、${summary['roots'] ?? 0} 个目录',
      );
    } catch (error) {
      _showMessage('导入备份失败：$error');
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _exportPlaylist(PlaylistInfo playlist) async {
    try {
      final content = await context.read<ApiClient>().exportPlaylistM3u(
        playlist.id,
      );
      if (!mounted) return;
      final safeName = playlist.name
          .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
          .trim();
      final uri = await FilePicker.saveFile(
        fileName: '${safeName.isEmpty ? 'playlist' : safeName}.m3u',
        bytes: Uint8List.fromList(utf8.encode(content)),
        mimeType: 'audio/x-mpegurl',
        dialogTitle: '导出歌单',
      );
      if (uri != null) _showMessage('歌单「${playlist.name}」已导出');
    } catch (error) {
      _showMessage('导出歌单失败：$error');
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
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 620;
    final padding = width > 900 ? 36.0 : (compact ? 16.0 : 24.0);
    final isAndroid = const AndroidLibraryBridge().isAndroid;
    final playlists = context.select<LibraryController, List<PlaylistInfo>>(
      (library) => library.playlists,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(padding, compact ? 18 : 26, padding, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          QilvPageHeader(
            eyebrow: '让整理变得安心',
            title: '音乐工具箱',
            subtitle: '先看清楚，再决定怎么处理。栖律不会未经确认删除或覆盖你的音乐文件。',
            trailing: OutlinedButton.icon(
              onPressed: () {
                _reload();
                _refreshCache();
              },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('重新检查'),
            ),
          ),
          const SizedBox(height: 20),
          if (isAndroid) ...[_cacheCard(context), const SizedBox(height: 14)],
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                const DownloadsCard(),
                const SizedBox(height: 16),
                _backupCard(context),
                const SizedBox(height: 16),
                if (playlists.isNotEmpty) ...[
                  _playlistsCard(context, playlists),
                  const SizedBox(height: 16),
                ],
                _duplicateCard(context),
                const SizedBox(height: 16),
                FutureBuilder<List<List<LocalTrack>>>(
                  future: _duplicates,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: QilvLoadingView(label: '正在检查重复曲目…'),
                      );
                    }
                    if (snapshot.hasError) {
                      return QilvErrorBanner(
                        message: '无法检查重复项：${snapshot.error}',
                        onRetry: _reload,
                      );
                    }
                    final groups = snapshot.data ?? const [];
                    if (groups.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: QilvEmptyState(
                          icon: Icons.library_add_check_rounded,
                          title: '暂未发现明显的重复候选',
                          message: '扫描曲库后可以再检查一次。',
                        ),
                      );
                    }
                    return Column(
                      children: [
                        for (var index = 0; index < groups.length; index++) ...[
                          _duplicateGroup(context, groups[index]),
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

  Widget _backupCard(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                    Icons.inventory_2_outlined,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('备份与恢复', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        '把目录、收藏、曲目信息和歌单导出为 JSON；导入时只做合并，不会删除本机内容。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _backupBusy ? null : _exportBackup,
                  icon: const Icon(Icons.file_upload_outlined, size: 18),
                  label: const Text('导出备份'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _backupBusy ? null : _importBackup,
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  label: const Text('导入备份'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _playlistsCard(BuildContext context, List<PlaylistInfo> playlists) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                    Icons.playlist_play_rounded,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('导出歌单', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        '导出为 M3U 播放列表，可在其他播放器中打开。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (final playlist in playlists)
              ListTile(
                contentPadding: const EdgeInsets.only(left: 4, right: 4),
                leading: const Icon(Icons.queue_music_rounded),
                title: Text(playlist.name),
                subtitle: Text('${playlist.trackCount} 首曲目'),
                trailing: IconButton(
                  tooltip: '导出歌单 ${playlist.name} 为 M3U',
                  onPressed: () => _exportPlaylist(playlist),
                  icon: const Icon(Icons.download_rounded),
                ),
              ),
          ],
        ),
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
            final failed = snapshot.hasError;
            final loading =
                snapshot.connectionState != ConnectionState.done && !failed;
            final subtitle = failed
                ? '读取缓存信息失败'
                : loading
                ? '正在读取缓存占用…'
                : '${info!.count} 个临时文件 · ${info.sizeLabel} / 上限 ${info.limitLabel}';
            final actions = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: '刷新缓存信息',
                  onPressed: _clearing ? null : _refreshCache,
                  icon: const Icon(Icons.refresh_rounded),
                ),
                TextButton(
                  onPressed: _clearing || failed || (info?.bytes ?? 0) == 0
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
            );
            return LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 420;
                final infoRow = Row(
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
                      child: Semantics(
                        liveRegion: loading,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('播放缓存', style: theme.textTheme.titleMedium),
                            const SizedBox(height: 4),
                            Text(
                              subtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: failed
                                    ? theme.colorScheme.error
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!narrow) actions,
                  ],
                );
                if (!narrow) return infoRow;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    infoRow,
                    const SizedBox(height: 6),
                    Align(alignment: Alignment.centerRight, child: actions),
                  ],
                );
              },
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
              child: Icon(
                Icons.copy_all_rounded,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('疑似重复曲目', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    '按文件大小、标题和歌手分组，只提供候选列表，不会自动删除文件。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        size: 13,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '只标记候选，不会自动删除',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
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

  Widget _duplicateGroup(BuildContext context, List<LocalTrack> tracks) {
    final theme = Theme.of(context);
    final artist = tracks.first.artist.trim();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '《${tracks.first.title}》${artist.isEmpty ? '' : ' · $artist'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '相似候选 · ${tracks.length} 个文件',
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (final track in tracks)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Icon(
                      Icons.insert_drive_file_outlined,
                      size: 15,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        track.path,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      track.sizeLabel,
                      style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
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
