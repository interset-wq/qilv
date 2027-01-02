import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/download_preferences.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/tag_write.dart';

/// Reports whether a local track can have its metadata written into the file
/// itself. Android SAF `content://` tracks are read-only here, and only the tag
/// containers supported by the core can be rewritten.
bool supportsLocalTagWriting(LocalTrack track) {
  if (track.isRemote || track.path.trim().isEmpty) return false;
  final lower = track.path.trim().toLowerCase();
  if (lower.startsWith('content://')) return false;
  final dot = lower.lastIndexOf('.');
  final slash = lower.lastIndexOf('/');
  final backslash = lower.lastIndexOf('\\');
  final ext = dot > slash && dot > backslash
      ? lower.substring(dot + 1)
      : track.format.trim().toLowerCase();
  return downloadFormatSupportsTags(ext);
}

List<LocalTrack> _writableTracks(List<LocalTrack> tracks) {
  final seen = <String>{};
  final result = <LocalTrack>[];
  for (final track in tracks) {
    if (!supportsLocalTagWriting(track)) continue;
    if (!seen.add(track.path)) continue;
    result.add(track);
  }
  return result;
}

/// Confirms and writes library metadata into the selected local audio files.
Future<TagWriteSummary?> writeTrackTagsToFiles(
  BuildContext context,
  List<LocalTrack> tracks,
) async {
  final writable = _writableTracks(tracks);
  if (writable.isEmpty) {
    if (context.mounted) {
      _toast(context, '所选曲目中没有可写入标签的本地 MP3、FLAC 或 M4A 文件');
    }
    return null;
  }
  final skippedLocally = tracks.length - writable.length;
  final embedCover = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      var value = DownloadPreferences.instance.embedCoverInMetadata;
      return StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('写入音频标签'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '将把曲库中的歌名、歌手、专辑写入 ${writable.length} 个本地音频文件的标签。'
                  '支持 MP3、FLAC、M4A/MP4；写入会修改所选文件的标签，但不会改变音频内容或码率，'
                  '并通过临时副本完成。',
                ),
                if (skippedLocally > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    '另有 $skippedLocally 首因格式不支持或不是可写入的本地文件路径将被跳过。',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('写入已有封面'),
                  subtitle: const Text('仅使用曲库中已缓存的封面，不会联网获取'),
                  value: value,
                  onChanged: (next) => setState(() => value = next),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(value),
              child: const Text('写入'),
            ),
          ],
        ),
      );
    },
  );
  if (embedCover == null || !context.mounted) return null;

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
          Expanded(child: Text('正在写入音频标签…')),
        ],
      ),
    ),
  );
  try {
    final api = context.read<ApiClient>();
    final library = context.read<LibraryController>();
    final summary = await api.embedLibraryTrackTags([
      for (final track in writable) track.path,
    ], embedCover: embedCover);
    if (summary.embedded > 0) {
      try {
        await library.refresh();
      } catch (_) {
        // Tags are already saved; a later rescan refreshes the index if needed.
      }
    }
    if (navigator.mounted) navigator.pop();
    if (!context.mounted) return summary;
    await _showSummary(context, summary, skippedLocally: skippedLocally);
    return summary;
  } catch (error) {
    if (navigator.mounted) navigator.pop();
    if (context.mounted) {
      _toast(context, '写入音频标签失败：${friendlyError(error)}');
    }
    return null;
  }
}

/// Confirms and writes library metadata into a single supported local file.
Future<TagWriteSummary?> writeSingleTrackTags(
  BuildContext context,
  LocalTrack track,
) {
  if (!supportsLocalTagWriting(track)) {
    _toast(context, '该曲目不是可写入标签的本地 MP3、FLAC 或 M4A 文件');
    return Future.value(null);
  }
  return writeTrackTagsToFiles(context, [track]);
}

Future<void> _showSummary(
  BuildContext context,
  TagWriteSummary summary, {
  required int skippedLocally,
}) async {
  final skipped = summary.skipped + skippedLocally;
  final failures = [
    for (final result in summary.results)
      if (result.isFailed) result,
  ];
  if (failures.isEmpty) {
    final parts = <String>[];
    if (summary.embedded > 0) parts.add('已写入 ${summary.embedded} 首曲目的音频标签');
    if (skipped > 0) parts.add('跳过 $skipped 首');
    _toast(context, parts.isEmpty ? '没有写入任何音频标签' : parts.join('，'));
    return;
  }
  final lines = [
    for (final result in failures.take(8))
      '${_fileName(result.path)}：${onlineErrorText(result.code, result.message)}',
  ];
  final extra = failures.length > 8
      ? '\n另有 ${failures.length - 8} 首失败曲目未列出。'
      : '';
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(summary.embedded > 0 ? '部分曲目写入失败' : '写入音频标签失败'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Text(
            '已写入 ${summary.embedded} 首，跳过 $skipped 首，失败 ${summary.failed} 首。'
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
