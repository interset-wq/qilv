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
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';

enum _DownloadAction { copyPath, exportFile, openFolder, delete }

/// Dedicated management page for online download jobs.
class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});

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
          .showSnackBar(SnackBar(content: Text(friendlyError(exception))));
    }
  }

  Future<void> _copyPath(BuildContext context, DownloadJob job) async {
    await Clipboard.setData(ClipboardData(text: job.displayPath));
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
          .showSnackBar(SnackBar(content: Text(friendlyError(exception))));
    }
  }

  Future<void> _openFolder(BuildContext context, DownloadJob job) async {
    final path = job.displayPath.trim();
    if (path.isEmpty) return;
    final dir = File(path).parent.path;
    try {
      if (Platform.isWindows) {
        await Process.run('explorer.exe', ['/select,$path']);
      } else if (Platform.isMacOS) {
        await Process.run('open', ['-R', path]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [dir]);
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('打开目录失败：${friendlyError(e)}')));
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
          job.isCompleted && job.libraryPath.isNotEmpty
              ? '已下载的文件会从 Music/qilv 目录删除；原始音源和本地曲库不受影响。'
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

  Future<void> _retry(
    BuildContext context,
    OnlineController online,
    DownloadJob job,
  ) async {
    try {
      final result = await online.retryDownload(job.id);
      if (!context.mounted) return;
      final sourceName =
          online.sourceById(result.job.source)?.name ?? result.job.source;
      final message = result.switchedSource
          ? '已通过「$sourceName」重新加入下载队列'
          : '已重新加入下载队列';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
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
          .showSnackBar(SnackBar(content: Text(friendlyError(exception))));
    }
  }

  Future<void> _handleAction(
    BuildContext context,
    OnlineController online,
    DownloadJob job,
    _DownloadAction action,
  ) async {
    switch (action) {
      case _DownloadAction.copyPath:
        await _copyPath(context, job);
      case _DownloadAction.exportFile:
        await _export(context, online, job);
      case _DownloadAction.openFolder:
        await _openFolder(context, job);
      case _DownloadAction.delete:
        await _remove(context, online, job);
    }
  }

  @override
  Widget build(BuildContext context) {
    final online = context.watch<OnlineController>();
    final theme = Theme.of(context);
    final jobs = online.downloads;
    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        title: const Text('在线下载'),
        actions: [
          IconButton(
            tooltip: '刷新下载列表',
            onPressed: online.refreshDownloads,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          QilvNoteCard(
            icon: Icons.lock_outline_rounded,
            child: Text(
              online.online.enabled
                  ? '下载文件保存到 Music/qilv，其他音乐应用和本地曲库可直接读取。'
                  : '在线播放与下载当前未开启，可在「设置 → 音源与账号」中开启。',
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
            ),
          ),
          const SizedBox(height: 12),
          if (jobs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 56),
              child: QilvEmptyState(
                icon: Icons.cloud_download_outlined,
                title: '还没有在线下载',
                message: '在“发现”中打开远程曲目并选择下载。',
              ),
            )
          else
            for (final job in jobs)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _jobCard(context, theme, online, job),
              ),
        ],
      ),
    );
  }

  Widget _jobCard(
    BuildContext context,
    ThemeData theme,
    OnlineController online,
    DownloadJob job,
  ) {
    final subtitle = [
      if (job.artist.isNotEmpty) job.artist,
      if (job.album.isNotEmpty) job.album,
    ].join(' · ');
    final meta =
        '${job.statusLabel} · ${job.sizeLabel}'
        '${job.total > 0 && job.quality.isNotEmpty ? ' · ${job.quality}' : ''}';
    final errorText = job.isFailed
        ? onlineErrorText(job.errorCode, job.error)
        : '';
    final canOpenFolder =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    switch (job.status) {
                      'completed' => Icons.check_circle_outline_rounded,
                      'paused' => Icons.pause_circle_outline_rounded,
                      'failed' => Icons.error_outline_rounded,
                      _ => Icons.downloading_rounded,
                    },
                    color: job.isFailed
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(height: 3),
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 11,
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
                  )
                else if (job.isPaused)
                  IconButton(
                    tooltip: '继续下载 ${job.name}',
                    onPressed: () => _run(
                      context,
                      () => online.resumeDownload(job.id),
                      '已继续下载',
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                  )
                else if (job.isFailed)
                  IconButton(
                    tooltip: '重试下载 ${job.name}',
                    onPressed: online.isRetryingDownload(job.id)
                        ? null
                        : () => _retry(context, online, job),
                    icon: online.isRetryingDownload(job.id)
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded),
                  )
                else if (job.canPlay)
                  IconButton(
                    tooltip: '播放已下载曲目 ${job.name}',
                    onPressed: () => context.read<PlayerController>().playTrack(
                      job.toLocalTrack(),
                    ),
                    icon: const Icon(Icons.play_circle_outline_rounded),
                  ),
                PopupMenuButton<_DownloadAction>(
                  tooltip: '更多操作',
                  padding: EdgeInsets.zero,
                  onSelected: (action) =>
                      _handleAction(context, online, job, action),
                  itemBuilder: (_) => [
                    if (job.isCompleted && job.libraryPath.isNotEmpty) ...[
                      const PopupMenuItem(
                        value: _DownloadAction.copyPath,
                        child: _MenuRow(
                          icon: Icons.copy_rounded,
                          label: '复制文件路径',
                        ),
                      ),
                      const PopupMenuItem(
                        value: _DownloadAction.exportFile,
                        child: _MenuRow(
                          icon: Icons.save_alt_rounded,
                          label: '导出文件',
                        ),
                      ),
                      if (canOpenFolder)
                        const PopupMenuItem(
                          value: _DownloadAction.openFolder,
                          child: _MenuRow(
                            icon: Icons.folder_open_rounded,
                            label: '打开所在目录',
                          ),
                        ),
                    ],
                    const PopupMenuItem(
                      value: _DownloadAction.delete,
                      child: _MenuRow(
                        icon: Icons.delete_outline_rounded,
                        label: '删除下载',
                        destructive: true,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (job.isActive || job.isPaused)
              Padding(
                padding: const EdgeInsets.only(left: 31, right: 12, top: 8),
                child: LinearProgressIndicator(
                  value: job.total > 0 ? job.progress : null,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            if (job.duplicate)
              Padding(
                padding: const EdgeInsets.only(left: 31, right: 8, top: 6),
                child: Text(
                  job.duplicateOf.isEmpty
                      ? '曲目已存在，未重复下载。'
                      : '与已有下载校验和相同，已复用文件（${job.duplicateOf}）。',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (errorText.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 31, right: 8, top: 6),
                child: Text(
                  errorText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = destructive ? theme.colorScheme.error : null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: color)),
      ],
    );
  }
}
