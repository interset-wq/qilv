import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/library_controller.dart';
import '../shared/qilv_layout.dart';

/// Secondary page for exporting and merging JSON backups.
class BackupPage extends StatefulWidget {
  const BackupPage({super.key});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  String? _busyAction;

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _exportBackup() async {
    setState(() => _busyAction = 'export');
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
      _showMessage('导出备份失败：${friendlyError(error)}');
    } finally {
      if (mounted) setState(() => _busyAction = null);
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
    setState(() => _busyAction = 'import');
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
      final organizeBatches =
          (summary['organizeBatches'] as num?)?.toInt() ?? 0;
      _showMessage(
        '已导入：${summary['tracks'] ?? 0} 首曲目、${summary['playlists'] ?? 0} 个歌单、${summary['roots'] ?? 0} 个目录'
        '${organizeBatches > 0 ? '、$organizeBatches 批整理记录' : ''}',
      );
    } catch (error) {
      _showMessage('导入备份失败：${friendlyError(error)}');
    } finally {
      if (mounted) setState(() => _busyAction = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(title: const Text('备份与恢复')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          QilvNoteCard(
            icon: Icons.shield_outlined,
            child: Text(
              '备份包含目录、收藏、曲目信息、歌单和尚未撤销的文件整理记录；导入只做合并，不会删除本机已有内容。',
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
            ),
          ),
          const SizedBox(height: 12),
          _actionCard(
            context,
            theme,
            icon: Icons.file_upload_outlined,
            title: '导出备份',
            description: '把目录、收藏、曲目信息、歌单和待撤销整理记录导出为 JSON 文件。',
            buttonLabel: '导出为 JSON 文件',
            buttonIcon: Icons.file_upload_outlined,
            busy: _busyAction == 'export',
            onPressed: _busyAction == null ? _exportBackup : null,
          ),
          const SizedBox(height: 10),
          _actionCard(
            context,
            theme,
            icon: Icons.file_download_outlined,
            title: '导入备份',
            description: '从 JSON 备份合并目录、曲目、收藏和歌单。',
            buttonLabel: '导入 JSON 备份',
            buttonIcon: Icons.file_download_outlined,
            busy: _busyAction == 'import',
            onPressed: _busyAction == null ? _importBackup : null,
          ),
        ],
      ),
    );
  }

  Widget _actionCard(
    BuildContext context,
    ThemeData theme, {
    required IconData icon,
    required String title,
    required String description,
    required String buttonLabel,
    required IconData buttonIcon,
    required bool busy,
    required VoidCallback? onPressed,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: theme.colorScheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        description,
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
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: onPressed,
              icon: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(buttonIcon, size: 18),
              label: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}
