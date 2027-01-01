import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/android_library_bridge.dart';
import '../../core/api_client.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../shared/mobile_ui.dart';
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
  bool _importingPlaylist = false;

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

  Future<void> _importPlaylistM3u() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['m3u', 'm3u8'],
    );
    if (picked.isEmpty || !mounted) return;
    final file = picked.first;
    final name = file.name.replaceAll(RegExp(r'\.(m3u8?|M3U8?)$'), '').trim();
    var basePath = '';
    final filePath = file.path;
    if (filePath != null && filePath.trim().isNotEmpty) {
      final normalized = filePath.replaceAll('\\', '/');
      final idx = normalized.lastIndexOf('/');
      if (idx > 0) {
        basePath = filePath.substring(0, idx);
      }
    }
    setState(() => _importingPlaylist = true);
    try {
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final result = await context.read<ApiClient>().importPlaylistM3u(
        name: name.isEmpty ? 'Imported Playlist' : name,
        content: utf8.decode(bytes, allowMalformed: true),
        basePath: basePath,
      );
      if (!mounted) return;
      await context.read<LibraryController>().refreshPlaylists();
      if (!mounted) return;
      final imported = (result['imported'] as num?)?.toInt() ?? 0;
      final skipped = (result['skipped'] as num?)?.toInt() ?? 0;
      _showMessage(
        skipped > 0
            ? '已导入 $imported 首曲目，$skipped 项未匹配本地曲库'
            : '已导入 $imported 首曲目',
      );
    } catch (error) {
      _showMessage('导入 M3U 失败：$error');
    } finally {
      if (mounted) setState(() => _importingPlaylist = false);
    }
  }

  Future<void> _removeDuplicateFromLibrary(LocalTrack track) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('从曲库移除这条记录？'),
        content: Text(
          '只会从栖律曲库索引和歌单中移除“${track.title}”，不会删除磁盘上的原文件。\n\n${track.path}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('移除记录'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final removed = await context
          .read<LibraryController>()
          .deleteTracksFromLibrary([track.path]);
      if (!mounted) return;
      _reload();
      _showMessage(removed > 0 ? '已从曲库移除记录' : '该记录已不存在');
    } catch (error) {
      _showMessage('移除失败：$error');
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
    final padding = width > 900 ? 36.0 : 24.0;
    final isAndroid = const AndroidLibraryBridge().isAndroid;
    final playlists = context.select<LibraryController, List<PlaylistInfo>>(
      (library) => library.playlists,
    );
    final sections = <Widget>[
      if (isAndroid) ...[_cacheCard(context), const SizedBox(height: 10)],
      const DownloadsCard(),
      const SizedBox(height: 10),
      _backupCard(context),
      const SizedBox(height: 10),
      _playlistsCard(context, playlists),
      const SizedBox(height: 10),
      _duplicateCard(context),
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
                const SizedBox(height: 10),
              ],
            ],
          );
        },
      ),
    ];
    if (compact) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 26),
        children: [
          QilvMobileSectionTitle(
            title: '整理与备份',
            subtitle: '重复项可手动移除库记录，不会删除磁盘文件',
            actionLabel: '重新检查',
            actionIcon: Icons.refresh_rounded,
            onAction: () {
              _reload();
              _refreshCache();
            },
          ),
          const SizedBox(height: 12),
          ...sections,
        ],
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(padding, 26, padding, 14),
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
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: sections),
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
                      Text('歌单文件', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        '导入 M3U 到本地歌单，或将歌单导出为 M3U 在其他播放器中打开。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: _importingPlaylist ? null : _importPlaylistM3u,
                  icon: _importingPlaylist
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.upload_file_outlined, size: 18),
                  label: const Text('导入 M3U'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (playlists.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 8, 10),
                child: Text(
                  '还没有本地歌单。你可以先导入一个 M3U 文件。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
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
                    '按文件大小、标题和歌手分组。可手动从曲库移除重复记录，不会删除磁盘文件。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.shield_outlined,
                          size: 13,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          '移除仅影响曲库记录/歌单，不删除磁盘文件',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            color: theme.colorScheme.primary,
                          ),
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
                Flexible(
                  child: Text(
                    '相似候选 · ${tracks.length} 个文件',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (final track in tracks)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final narrow = constraints.maxWidth < 420;
                    final info = Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.insert_drive_file_outlined,
                            size: 15,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            track.path,
                            maxLines: narrow ? 2 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    );
                    final actions = Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          track.sizeLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: '从曲库移除记录（不删除文件）',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _removeDuplicateFromLibrary(track),
                          icon: const Icon(
                            Icons.playlist_remove_rounded,
                            size: 18,
                          ),
                        ),
                      ],
                    );
                    if (!narrow) {
                      return Row(
                        children: [
                          Expanded(child: info),
                          const SizedBox(width: 12),
                          actions,
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        info,
                        Align(alignment: Alignment.centerRight, child: actions),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
