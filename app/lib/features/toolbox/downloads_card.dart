import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/download_export.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../core/player_controller.dart';

class DownloadsCard extends StatelessWidget {
  const DownloadsCard({super.key});

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
    String success,
  ) async {
    try {
      await action();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(success)));
    } on ApiException catch (exception) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(onlineErrorText(exception.code, exception.message)),
        ),
      );
    } catch (exception) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('操作失败：$exception')));
    }
  }

  Future<void> _copyPath(BuildContext context, DownloadJob job) async {
    await Clipboard.setData(ClipboardData(text: job.filePath));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已复制文件路径')));
  }

  Future<void> _export(
    BuildContext context,
    OnlineController online,
    DownloadJob job,
  ) async {
    try {
      final bytes = await online.downloadFileBytes(job.id);
      if (!context.mounted) return;
      final fileName = downloadExportFileName(job);
      final uri = await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        mimeType: downloadExportMimeType(job),
        dialogTitle: '导出下载文件',
      );
      if (uri == null || !context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已导出「$fileName」')));
    } on ApiException catch (exception) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(onlineErrorText(exception.code, exception.message)),
        ),
      );
    } catch (exception) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导出失败：$exception')));
    }
  }

  Future<void> _openFolder(BuildContext context, DownloadJob job) async {
    final path = job.filePath.trim();
    if (path.isEmpty) return;
    final dir = File(path).parent.path;
    try {
      if (Platform.isWindows) {
        await Process.run('explorer.exe', ['/select,$path']);
      } else if (Platform.isMacOS) {
        await Process.run('open', ['-R', path]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [dir]);
      } else {
        await _copyPath(context, job);
        return;
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('打开目录失败：$e')));
    }
  }

  Future<void> _remove(
    BuildContext context,
    OnlineController online,
    DownloadJob job,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除下载？'),
        content: Text(
          job.isCompleted && job.filePath.isNotEmpty
              ? '已下载的文件会从应用数据目录删除；原始音源和本地曲库不受影响。'
              : '未完成的下载会被取消，并删除已写入的临时文件。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await _run(context, () => online.removeDownload(job.id), '已删除下载');
  }

  @override
  Widget build(BuildContext context) {
    final online = context.watch<OnlineController>();
    final theme = Theme.of(context);
    final jobs = online.downloads;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 12, 12),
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
                    Icons.cloud_download_outlined,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('在线下载', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        '保存在应用数据目录；保留原始音频字节，不改写标签、不内嵌封面；记录 SHA-256 并去重。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '刷新下载列表',
                  onPressed: online.refreshDownloads,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (!online.online.enabled)
              Padding(
                padding: const EdgeInsets.only(right: 6, bottom: 6),
                child: Text(
                  '在线播放与下载当前未开启，可在“发现”页的在线与音源设置中开启。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (jobs.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  '还没有在线下载。在“发现”中打开远程曲目并选择下载。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            for (final job in jobs) _jobTile(context, online, job),
          ],
        ),
      ),
    );
  }

  Widget _jobTile(
    BuildContext context,
    OnlineController online,
    DownloadJob job,
  ) {
    final theme = Theme.of(context);
    final subtitle = [
      if (job.artist.isNotEmpty) job.artist,
      if (job.album.isNotEmpty) job.album,
    ].join(' · ');
    final errorText = job.isFailed
        ? onlineErrorText(job.errorCode, job.error)
        : '';
    return Padding(
      padding: const EdgeInsets.only(top: 8, right: 4, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                switch (job.status) {
                  'completed' => Icons.check_circle_outline_rounded,
                  'paused' => Icons.pause_circle_outline_rounded,
                  'failed' => Icons.error_outline_rounded,
                  _ => Icons.downloading_rounded,
                },
                color: job.isFailed
                    ? theme.colorScheme.error
                    : theme.colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: 2),
                    Text(
                      '${job.statusLabel} · ${job.sizeLabel}'
                      '${job.total > 0 && job.quality.isNotEmpty ? ' · ${job.quality}' : ''}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (job.isActive)
                IconButton(
                  tooltip: '暂停下载 ${job.name}',
                  onPressed: () => _run(
                    context,
                    () => online.pauseDownload(job.id),
                    '已暂停下载',
                  ),
                  icon: const Icon(Icons.pause_rounded),
                ),
              if (job.isPaused)
                IconButton(
                  tooltip: '继续下载 ${job.name}',
                  onPressed: () => _run(
                    context,
                    () => online.resumeDownload(job.id),
                    '已继续下载',
                  ),
                  icon: const Icon(Icons.play_arrow_rounded),
                ),
              if (job.canPlay)
                IconButton(
                  tooltip: '播放已下载曲目 ${job.name}',
                  onPressed: () {
                    context.read<PlayerController>().playTrack(
                      job.toLocalTrack(),
                    );
                  },
                  icon: const Icon(Icons.play_circle_outline_rounded),
                ),
              if (job.isCompleted && job.filePath.isNotEmpty)
                IconButton(
                  tooltip: '复制文件路径',
                  onPressed: () => _copyPath(context, job),
                  icon: const Icon(Icons.copy_rounded),
                ),
              if (job.isCompleted && job.filePath.isNotEmpty)
                IconButton(
                  tooltip: '导出文件',
                  onPressed: () => _export(context, online, job),
                  icon: const Icon(Icons.save_alt_rounded),
                ),
              if (job.isCompleted &&
                  job.filePath.isNotEmpty &&
                  (Platform.isWindows || Platform.isLinux || Platform.isMacOS))
                IconButton(
                  tooltip: '打开所在目录',
                  onPressed: () => _openFolder(context, job),
                  icon: const Icon(Icons.folder_open_rounded),
                ),
              IconButton(
                tooltip: '删除下载 ${job.name}',
                onPressed: () => _remove(context, online, job),
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          if (job.isActive || job.isPaused)
            Padding(
              padding: const EdgeInsets.only(left: 29, right: 8, top: 6),
              child: LinearProgressIndicator(
                value: job.total > 0 ? job.progress : null,
                minHeight: 4,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          if (job.duplicate)
            Padding(
              padding: const EdgeInsets.only(left: 29, top: 4),
              child: Text(
                job.duplicateOf.isEmpty
                    ? '曲目已存在，未重复下载。'
                    : '与已有下载校验和相同，已复用文件（${job.duplicateOf}）。',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (errorText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 29, top: 4),
              child: Text(
                errorText,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          if (job.isCompleted && job.filePath.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 29, top: 4, right: 8),
              child: Text(
                job.filePath,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
