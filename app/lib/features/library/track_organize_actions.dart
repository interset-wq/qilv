import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/android_library_bridge.dart';
import '../../core/api_client.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../../core/track_organize.dart';

final _windowsAbsolutePath = RegExp(r'^[A-Za-z]:[\\/]');

String _lastOrganizeTemplate = defaultOrganizeTemplate;

/// Resets the in-dialog organize template between tests.
void resetOrganizeTemplateForTest() {
  _lastOrganizeTemplate = defaultOrganizeTemplate;
}

/// Reports whether a track can be renamed or moved. Filesystem paths and
/// Android SAF tree document URIs are supported; MediaStore content URIs are
/// excluded because they cannot be moved through the folder document API.
bool supportsLocalFileOrganize(LocalTrack track) {
  if (track.isRemote) return false;
  final path = track.path.trim();
  if (path.isEmpty) return false;
  if (path.toLowerCase().startsWith('content://')) {
    return isSafContentUriPath(path);
  }
  return path.startsWith('/') || _windowsAbsolutePath.hasMatch(path);
}

String _contentOrganizeErrorCode(String? code) => switch (code) {
  'already_exists' => 'target_exists',
  'permission_denied' => 'permission_denied',
  'unsupported_operation' => 'unsupported_operation',
  'file_not_found' => 'file_not_found',
  _ => 'rename_failed',
};

List<LocalTrack> _organizableTracks(List<LocalTrack> tracks) {
  final seen = <String>{};
  final result = <LocalTrack>[];
  for (final track in tracks) {
    if (!supportsLocalFileOrganize(track)) continue;
    if (!seen.add(track.path)) continue;
    result.add(track);
  }
  return result;
}

String _trackExtension(LocalTrack track) {
  final path = track.path.trim().toLowerCase();
  final dot = path.lastIndexOf('.');
  final slash = path.lastIndexOf('/');
  final backslash = path.lastIndexOf('\\');
  if (dot > slash && dot > backslash) return path.substring(dot + 1);
  return track.format.trim().toLowerCase().replaceFirst('.', '');
}

String _trackStem(LocalTrack track) {
  final name = track.filename;
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}

/// Confirms and renames/moves selected local audio files using a template.
Future<TrackOrganizeSummary?> organizeLocalTrackFiles(
  BuildContext context,
  List<LocalTrack> tracks,
) async {
  final organizable = _organizableTracks(tracks);
  if (organizable.isEmpty) {
    if (context.mounted) {
      _toast(context, '所选曲目中没有可整理的本地文件');
    }
    return null;
  }
  final skippedLocally = tracks.length - organizable.length;
  final template = await showDialog<String>(
    context: context,
    builder: (_) => _OrganizeDialog(
      tracks: organizable,
      skippedLocally: skippedLocally,
      initialTemplate: _lastOrganizeTemplate,
    ),
  );
  if (template == null || template.isEmpty || !context.mounted) return null;
  _lastOrganizeTemplate = template;

  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const AlertDialog(
      content: Row(
        children: [
          SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
          SizedBox(width: 14),
          Expanded(child: Text('正在整理文件…')),
        ],
      ),
    ),
  );
  try {
    final api = context.read<ApiClient>();
    final library = context.read<LibraryController>();
    final contentTracks = <LocalTrack>[];
    final filesystemTracks = <LocalTrack>[];
    for (final track in organizable) {
      if (track.path.trim().toLowerCase().startsWith('content://')) {
        contentTracks.add(track);
      } else {
        filesystemTracks.add(track);
      }
    }
    final resultsByPath = <String, TrackOrganizeItemResult>{};
    final contentMoves = <ContentOrganizeMove>[];
    final nativeMovesByPath = <String, Map<String, String>>{};
    const bridge = AndroidLibraryBridge();
    if (contentTracks.isNotEmpty) {
      final plans = await api.planContentOrganize([
        for (final track in contentTracks) track.path,
      ], template: template);
      final planByPath = {
        for (final plan in plans)
          if (plan.path.isNotEmpty) plan.path: plan,
      };
      for (final track in contentTracks) {
        final plan = planByPath[track.path];
        if (plan == null) {
          resultsByPath[track.path] = TrackOrganizeItemResult(
            path: track.path,
            status: 'failed',
            code: 'rename_failed',
          );
          continue;
        }
        if (!plan.isReady) {
          resultsByPath[track.path] = TrackOrganizeItemResult(
            path: track.path,
            status: plan.status.isEmpty ? 'failed' : plan.status,
            code: plan.code,
            message: plan.message,
          );
          continue;
        }
        if (!bridge.isAndroid) {
          resultsByPath[track.path] = TrackOrganizeItemResult(
            path: track.path,
            status: 'failed',
            code: 'unsupported_path',
          );
          continue;
        }
        try {
          final outcome = await bridge.organizeTrackDocument(
            uri: track.path,
            base: plan.base,
            relativePath: plan.relativePath,
          );
          final status = outcome['status'] ?? '';
          final newPath = outcome['newPath'] ?? '';
          if (status == 'renamed' &&
              newPath.isNotEmpty &&
              newPath != track.path) {
            contentMoves.add(
              ContentOrganizeMove(
                oldPath: track.path,
                newPath: newPath,
                oldRelativePath: outcome['oldRelativePath'] ?? '',
                newRelativePath:
                    outcome['newRelativePath'] ?? plan.relativePath,
              ),
            );
            nativeMovesByPath[track.path] = outcome;
          } else if (status == 'unchanged') {
            resultsByPath[track.path] = TrackOrganizeItemResult(
              path: track.path,
              newPath: track.path,
              status: 'unchanged',
            );
          } else {
            resultsByPath[track.path] = TrackOrganizeItemResult(
              path: track.path,
              newPath: newPath,
              status: 'failed',
              code: 'rename_failed',
            );
          }
        } on PlatformException catch (error) {
          resultsByPath[track.path] = TrackOrganizeItemResult(
            path: track.path,
            status: 'failed',
            code: _contentOrganizeErrorCode(error.code),
            message: error.message ?? '',
          );
        } on UnsupportedError {
          resultsByPath[track.path] = TrackOrganizeItemResult(
            path: track.path,
            status: 'failed',
            code: 'unsupported_path',
          );
        } catch (_) {
          resultsByPath[track.path] = TrackOrganizeItemResult(
            path: track.path,
            status: 'failed',
            code: 'rename_failed',
          );
        }
      }
    }
    TrackOrganizeSummary? backendSummary;
    final filesystemPaths = [for (final track in filesystemTracks) track.path];
    if (filesystemPaths.isNotEmpty || contentMoves.isNotEmpty) {
      try {
        backendSummary = await api.organizeLibraryTracks(
          filesystemPaths,
          template: template,
          contentMoves: contentMoves,
        );
      } catch (_) {
        // Native SAF moves already happened; try to put them back before
        // surfacing the backend failure.
        if (bridge.isAndroid) {
          for (final move in contentMoves) {
            final outcome = nativeMovesByPath[move.oldPath];
            try {
              await bridge.restoreTrackDocument(
                uri: move.newPath,
                relativePath: move.oldRelativePath.isEmpty
                    ? (outcome?['oldRelativePath'] ?? '')
                    : move.oldRelativePath,
              );
            } catch (_) {
              // Reported as a batch failure; a later scan reconciles paths.
            }
          }
        }
        rethrow;
      }
      final backendByPath = {
        for (final result in backendSummary.results)
          if (result.path.isNotEmpty) result.path: result,
      };
      for (final track in filesystemTracks) {
        final result = backendByPath[track.path];
        if (result != null) resultsByPath[track.path] = result;
      }
      for (final move in contentMoves) {
        final result = backendByPath[move.oldPath];
        if (result != null && result.isRenamed) {
          resultsByPath[move.oldPath] = result;
          continue;
        }
        final failure =
            result ??
            TrackOrganizeItemResult(
              path: move.oldPath,
              newPath: move.newPath,
              status: 'failed',
              code: 'rename_failed',
            );
        if (bridge.isAndroid) {
          final outcome = nativeMovesByPath[move.oldPath];
          try {
            await bridge.restoreTrackDocument(
              uri: move.newPath,
              relativePath: move.oldRelativePath.isEmpty
                  ? (outcome?['oldRelativePath'] ?? '')
                  : move.oldRelativePath,
            );
          } catch (_) {
            // The backend failure is still reported per track.
          }
        }
        resultsByPath[move.oldPath] = failure;
      }
    }
    final results = [
      for (final track in organizable)
        if (resultsByPath[track.path] != null) resultsByPath[track.path]!,
    ];
    final summary = TrackOrganizeSummary(
      renamed: results.where((result) => result.isRenamed).length,
      unchanged: results.where((result) => result.isUnchanged).length,
      skipped: results.where((result) => result.isSkipped).length,
      failed: results.where((result) => result.isFailed).length,
      batchId: backendSummary?.batchId ?? 0,
      results: results,
    );
    if (summary.renamed > 0) {
      try {
        await library.refresh();
      } catch (_) {
        // Files are already moved; a later rescan refreshes the index if needed.
      }
      final renames = <String, String>{
        for (final result in summary.results)
          if (result.isRenamed && result.newPath.isNotEmpty)
            result.path: result.newPath,
      };
      if (context.mounted) {
        await _applyRenamesToPlayer(context, library, renames);
      }
    }
    if (navigator.mounted) navigator.pop();
    if (!context.mounted) return summary;
    final shouldUndo = await _showSummary(
      context,
      summary,
      skippedLocally: skippedLocally,
    );
    if (shouldUndo && context.mounted) {
      await undoLocalTrackOrganize(
        context,
        batchId: summary.batchId,
        expectedCount: summary.renamed,
      );
    }
    return summary;
  } catch (error) {
    if (navigator.mounted) navigator.pop();
    if (context.mounted) {
      _toast(context, '整理文件失败：${friendlyError(error)}');
    }
    return null;
  }
}

class _OrganizeDialog extends StatefulWidget {
  const _OrganizeDialog({
    required this.tracks,
    required this.skippedLocally,
    required this.initialTemplate,
  });

  final List<LocalTrack> tracks;
  final int skippedLocally;
  final String initialTemplate;

  @override
  State<_OrganizeDialog> createState() => _OrganizeDialogState();
}

class _OrganizeDialogState extends State<_OrganizeDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialTemplate);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sample = widget.tracks.first;
    final preview = renderOrganizePathPreview(
      template: _controller.text,
      title: sample.title.trim().isEmpty ? _trackStem(sample) : sample.title,
      artist: sample.artist,
      album: sample.album,
      id: _trackStem(sample),
      extension: _trackExtension(sample),
    );
    final usesFolders =
        _controller.text.contains('/') || _controller.text.contains('\\');
    return AlertDialog(
      title: const Text('整理与重命名文件'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '将按模板重命名 ${widget.tracks.length} 个本地音频文件，并同步更新曲库、歌单、'
                '播放历史与缓存封面。不会覆盖已有文件。',
              ),
              if (widget.skippedLocally > 0) ...[
                const SizedBox(height: 8),
                Text(
                  '另有 ${widget.skippedLocally} 首因不是可整理的本地文件或 Android SAF 文件夹曲目将被跳过。',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                decoration: const InputDecoration(
                  labelText: '路径模板',
                  helperText: '可用变量：{artist} {title} {album} {id}；用 / 分隔文件夹',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final preset in organizeTemplatePresets)
                    ActionChip(
                      label: Text(preset),
                      onPressed: () {
                        _controller.text = preset;
                        _controller.selection = TextSelection.collapsed(
                          offset: preset.length,
                        );
                        setState(() {});
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '示例：$preview',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                usesFolders
                    ? '模板包含 /：会整理到所属曲库根目录下的子文件夹；'
                          '未匹配曲库根目录时使用原文件所在目录；'
                          'Android SAF 曲目使用所选文件夹作为根目录。'
                    : '模板不含 /：仅在原文件所在目录内重命名。',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('开始整理'),
        ),
      ],
    );
  }
}

Future<void> _applyRenamesToPlayer(
  BuildContext context,
  LibraryController library,
  Map<String, String> renames,
) async {
  if (renames.isEmpty) return;
  try {
    final fresh = <String, LocalTrack>{
      for (final track in [
        ...library.tracks,
        ...library.favorites,
        ...library.historyTracks,
      ])
        if (!track.isRemote && track.path.isNotEmpty) track.path: track,
    };
    await context.read<PlayerController>().applyTrackPathRenames(
      renames,
      refreshedTracks: fresh.values,
    );
  } catch (_) {
    // Playback may not be initialized in preview-only surfaces.
  }
}

Future<void> organizeSingleLocalTrack(BuildContext context, LocalTrack track) {
  if (!supportsLocalFileOrganize(track)) {
    _toast(context, '该曲目不是可整理的本地文件');
    return Future.value(null);
  }
  return organizeLocalTrackFiles(context, [track]);
}

Future<bool> _showSummary(
  BuildContext context,
  TrackOrganizeSummary summary, {
  required int skippedLocally,
}) async {
  final skipped = summary.skipped + skippedLocally;
  final failures = [
    for (final result in summary.results)
      if (result.isFailed) result,
  ];
  final parts = <String>[];
  if (summary.renamed > 0) parts.add('已重命名 ${summary.renamed} 首曲目');
  if (summary.unchanged > 0) parts.add('${summary.unchanged} 首已符合模板');
  if (skipped > 0) parts.add('跳过 $skipped 首');
  if (failures.isEmpty && !summary.canUndo) {
    _toast(context, parts.isEmpty ? '没有整理任何文件' : parts.join('，'));
    return false;
  }
  final lines = [
    for (final result in failures.take(8))
      '${_fileName(result.path)}：${onlineErrorText(result.code, result.message)}',
  ];
  final extra = failures.length > 8
      ? '\n另有 ${failures.length - 8} 首失败曲目未列出。'
      : '';
  final summaryLine = [
    ...parts,
    if (summary.failed > 0) '失败 ${summary.failed} 首',
  ].join('，');
  final content = failures.isEmpty
      ? '$summaryLine。\n\n可在下方撤销本次整理，将文件恢复到整理前的路径。'
      : '$summaryLine。\n\n${lines.join('\n')}$extra';
  final undo = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(
        failures.isNotEmpty
            ? (summary.renamed > 0 ? '部分曲目整理失败' : '整理文件失败')
            : '整理完成',
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(child: Text(content)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('知道了'),
        ),
        if (summary.canUndo)
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('撤销本次整理'),
          ),
      ],
    ),
  );
  return undo == true;
}

/// Confirms and restores the latest organize batch (or a specific batch) back
/// to the original paths, refreshing the library and live playback queue.
Future<TrackOrganizeUndoSummary?> undoLocalTrackOrganize(
  BuildContext context, {
  int batchId = 0,
  int expectedCount = 0,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('撤销本次整理？'),
      content: Text(
        '${expectedCount > 0 ? '将把 $expectedCount 首' : '将把已整理的'}曲目恢复到整理前的路径，'
        '并同步更新曲库、歌单、播放历史与缓存封面。不会覆盖已有文件；原位置被占用时会跳过。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('撤销整理'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return null;

  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const AlertDialog(
      content: Row(
        children: [
          SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
          SizedBox(width: 14),
          Expanded(child: Text('正在撤销整理…')),
        ],
      ),
    ),
  );
  try {
    final api = context.read<ApiClient>();
    final library = context.read<LibraryController>();
    final plan = await api.planUndoOrganizeLibraryTracks(batchId: batchId);
    final contentRestores = <ContentOrganizeRestore>[];
    final contentFailures = <ContentOrganizeFailure>[];
    const bridge = AndroidLibraryBridge();
    for (final move in plan.moves) {
      if (!move.isContent) continue;
      if (!bridge.isAndroid) {
        contentFailures.add(
          ContentOrganizeFailure(
            path: move.newPath,
            code: 'content_restore_required',
            message: 'Android SAF tracks can only be restored on Android',
          ),
        );
        continue;
      }
      if (move.oldRelativePath.trim().isEmpty) {
        contentFailures.add(
          ContentOrganizeFailure(
            path: move.newPath,
            code: 'content_restore_required',
            message: 'The original relative path is unavailable',
          ),
        );
        continue;
      }
      try {
        final outcome = await bridge.restoreTrackDocument(
          uri: move.newPath,
          relativePath: move.oldRelativePath,
        );
        final restoredPath = outcome['restoredPath'] ?? '';
        if (restoredPath.isEmpty) {
          contentFailures.add(
            ContentOrganizeFailure(
              path: move.newPath,
              code: 'rename_failed',
              message: 'Android did not confirm the restored track path',
            ),
          );
        } else {
          contentRestores.add(
            ContentOrganizeRestore(
              path: move.newPath,
              restoredPath: restoredPath,
            ),
          );
        }
      } on PlatformException catch (error) {
        contentFailures.add(
          ContentOrganizeFailure(
            path: move.newPath,
            code: _contentOrganizeErrorCode(error.code),
            message: error.message ?? '',
          ),
        );
      } catch (_) {
        contentFailures.add(
          ContentOrganizeFailure(path: move.newPath, code: 'rename_failed'),
        );
      }
    }
    final summary = await api.undoOrganizeLibraryTracks(
      batchId: plan.batchId,
      contentRestores: contentRestores,
      contentFailures: contentFailures,
    );
    if (summary.restored > 0) {
      try {
        await library.refresh();
      } catch (_) {
        // Files are already restored; a later rescan refreshes the index.
      }
      if (context.mounted) {
        await _applyRenamesToPlayer(context, library, summary.restoredRenames);
      }
    }
    if (navigator.mounted) navigator.pop();
    if (!context.mounted) return summary;
    await _showUndoSummary(context, summary);
    return summary;
  } catch (error) {
    if (navigator.mounted) navigator.pop();
    if (context.mounted) {
      final message = friendlyError(error);
      _toast(
        context,
        error is ApiException && error.code == 'no_organize_history'
            ? message
            : '撤销整理失败：$message',
      );
    }
    return null;
  }
}

Future<void> _showUndoSummary(
  BuildContext context,
  TrackOrganizeUndoSummary summary,
) async {
  final failures = [
    for (final result in summary.results)
      if (result.isFailed) result,
  ];
  if (failures.isEmpty) {
    _toast(
      context,
      summary.restored > 0 ? '已恢复 ${summary.restored} 首曲目到原路径' : '没有需要撤销的曲目',
    );
    return;
  }
  final lines = [
    for (final result in failures.take(8))
      '${_fileName(result.restoredPath.isNotEmpty ? result.restoredPath : result.path)}：'
          '${onlineErrorText(result.code, result.message)}',
  ];
  final extra = failures.length > 8
      ? '\n另有 ${failures.length - 8} 首失败曲目未列出。'
      : '';
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(summary.restored > 0 ? '部分曲目未能恢复' : '撤销整理失败'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Text(
            '已恢复 ${summary.restored} 首，失败 ${summary.failed} 首。'
            '\n\n${lines.join('\n')}$extra',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('知道了'),
        ),
      ],
    ),
  );
}

String _fileName(String path) {
  final normalized = path.replaceAll('\\', '/');
  final index = normalized.lastIndexOf('/');
  return index >= 0 ? normalized.substring(index + 1) : normalized;
}

void _toast(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
