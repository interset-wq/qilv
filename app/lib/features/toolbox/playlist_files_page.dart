import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';

/// Secondary page for importing and exporting M3U playlist files.
class PlaylistFilesPage extends StatefulWidget {
  const PlaylistFilesPage({super.key});

  @override
  State<PlaylistFilesPage> createState() => _PlaylistFilesPageState();
}

class _PlaylistFilesPageState extends State<PlaylistFilesPage> {
  bool _importing = false;

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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
      if (idx > 0) basePath = filePath.substring(0, idx);
    }
    setState(() => _importing = true);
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
              '把本地歌单导出为 M3U，或从 M3U 文件导入到本地歌单。',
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
