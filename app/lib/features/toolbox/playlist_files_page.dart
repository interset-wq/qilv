import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/library_controller.dart';
import '../../core/m3u_import.dart';
import '../../core/models.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';

/// Secondary page for importing and exporting M3U playlist files.
class PlaylistFilesPage extends StatefulWidget {
  const PlaylistFilesPage({super.key, this.pickM3u});

  /// Test hook replacing the platform file picker.
  final Future<M3uImportSelection?> Function()? pickM3u;

  @override
  State<PlaylistFilesPage> createState() => _PlaylistFilesPageState();
}

class _PlaylistFilesPageState extends State<PlaylistFilesPage> {
  bool _importing = false;

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<M3uImportSelection?> _pickM3uFile() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['m3u', 'm3u8'],
    );
    if (picked.isEmpty) return null;
    final file = picked.first;
    final name = file.name.replaceAll(RegExp(r'\.(m3u8?|M3U8?)$'), '').trim();
    var basePath = '';
    final filePath = file.path;
    if (filePath != null && filePath.trim().isNotEmpty) {
      final normalized = filePath.replaceAll('\\', '/');
      final idx = normalized.lastIndexOf('/');
      if (idx > 0) basePath = filePath.substring(0, idx);
    }
    final bytes = await file.readAsBytes();
    return M3uImportSelection(
      name: name.isEmpty ? 'Imported Playlist' : name,
      content: utf8.decode(bytes, allowMalformed: true),
      basePath: basePath,
    );
  }

  Future<String?> _chooseConflictMode(String name) {
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('歌单「$name」已存在'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('请选择如何处理同名歌单：'),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.merge_type_rounded),
                  title: const Text('合并到现有歌单'),
                  subtitle: const Text('保留原有曲目，只追加 M3U 中匹配到的新曲目'),
                  onTap: () => Navigator.of(dialogContext).pop('merge'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.add_box_outlined),
                  title: const Text('创建新歌单'),
                  subtitle: Text('自动使用不重复的名称（如「$name (2)」）'),
                  onTap: () => Navigator.of(dialogContext).pop('rename'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.swap_horiz_rounded),
                  title: const Text('覆盖现有歌单'),
                  subtitle: const Text('用 M3U 中匹配到的曲目替换原歌单内容'),
                  onTap: () => Navigator.of(dialogContext).pop('replace'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }

  Future<void> _importPlaylistM3u() async {
    setState(() => _importing = true);
    try {
      final selection = await (widget.pickM3u ?? _pickM3uFile)();
      if (selection == null || !mounted) return;
      final playlists = context.read<LibraryController>().playlists;
      var conflictMode = '';
      if (playlists.any((playlist) => playlist.name == selection.name)) {
        final choice = await _chooseConflictMode(selection.name);
        if (choice == null || !mounted) return;
        conflictMode = choice;
      }
      final result = await context.read<ApiClient>().importPlaylistM3u(
        name: selection.name,
        content: selection.content,
        basePath: selection.basePath,
        conflictMode: conflictMode,
      );
      if (!mounted) return;
      await context.read<LibraryController>().refreshPlaylists();
      if (!mounted) return;
      _showMessage(m3uImportResultMessage(result, selection.name));
    } catch (error) {
      _showMessage('导入 M3U 失败：${friendlyError(error)}');
    } finally {
      if (mounted) setState(() => _importing = false);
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
      _showMessage('导出歌单失败：${friendlyError(error)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final playlists = context.select<LibraryController, List<PlaylistInfo>>(
      (library) => library.playlists,
    );
    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(title: const Text('歌单文件')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          QilvNoteCard(
            icon: Icons.playlist_play_rounded,
            child: Text(
              '把本地歌单导出为 M3U，或从 M3U 文件导入到本地歌单；同名歌单可选择合并、创建新歌单或覆盖。',
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: _importing ? null : _importPlaylistM3u,
              icon: _importing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_file_outlined, size: 18),
              label: const Text('导入 M3U'),
            ),
          ),
          const SizedBox(height: 16),
          if (playlists.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: QilvEmptyState(
                icon: Icons.queue_music_rounded,
                title: '还没有本地歌单',
                message: '可以先导入一个 M3U 文件。',
              ),
            )
          else
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < playlists.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 56,
                        color: theme.dividerColor.withValues(alpha: .7),
                      ),
                    ListTile(
                      contentPadding: const EdgeInsets.only(left: 14, right: 4),
                      leading: const Icon(Icons.queue_music_rounded),
                      title: Text(
                        playlists[i].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text('${playlists[i].trackCount} 首曲目'),
                      trailing: IconButton(
                        tooltip: '导出歌单 ${playlists[i].name} 为 M3U',
                        onPressed: () => _exportPlaylist(playlists[i]),
                        icon: const Icon(Icons.download_rounded),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Builds a concise result message for an M3U import.
String m3uImportResultMessage(M3uImportResult result, String fallbackName) {
  final name = result.playlistName.isEmpty ? fallbackName : result.playlistName;
  final unmatched = result.skipped > 0 ? '，${result.skipped} 项未匹配本地曲库' : '';
  switch (result.mode) {
    case 'merged':
      final head = result.added > 0
          ? '已合并到歌单「$name」，新增 ${result.added} 首曲目'
          : '已合并到歌单「$name」，没有新增曲目';
      final duplicates = result.duplicates > 0
          ? '，${result.duplicates} 首已在歌单中'
          : '';
      return '$head$duplicates$unmatched';
    case 'replaced':
      return '已用 ${result.imported} 首曲目替换歌单「$name」$unmatched';
    case 'renamed':
      if (result.imported > 0) {
        return '歌单已存在，已创建「$name」并导入 ${result.imported} 首曲目$unmatched';
      }
      return '歌单已存在，已创建空歌单「$name」$unmatched';
    default:
      if (result.imported > 0) {
        return '已导入 ${result.imported} 首曲目$unmatched';
      }
      if (result.skipped > 0) {
        return '未匹配到本地曲库中的曲目（${result.skipped} 项已跳过）';
      }
      return '已创建空歌单「$name」';
  }
}
