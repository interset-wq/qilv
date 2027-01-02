import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/android_library_bridge.dart';
import '../../core/api_client.dart';
import '../../core/audio_transcoder.dart';
import '../../core/download_preferences.dart';
import '../../core/models.dart';

String _formatMimeType(String format) => switch (format) {
  'm4a' => 'audio/mp4',
  'mp3' => 'audio/mpeg',
  'flac' => 'audio/flac',
  _ => 'application/octet-stream',
};

String _formatLabel(String format) => switch (format) {
  'm4a' => 'M4A (AAC)',
  'mp3' => 'MP3',
  'flac' => 'FLAC',
  _ => format.toUpperCase(),
};

/// Converts a local audio file to a new file and embeds metadata/cover after
/// two confirmation steps. The original file is never modified.
Future<void> convertLocalTrackFile(
  BuildContext context,
  LocalTrack track,
) async {
  if (track.isRemote) return;
  final preferences = DownloadPreferences.instance;
  final availableFormats = AudioTranscoder.platformFormats;
  var target =
      preferences.convertFormat.isEmpty ||
          !availableFormats.contains(preferences.convertFormat)
      ? 'm4a'
      : preferences.convertFormat;
  var embedCover = preferences.embedCoverInMetadata;

  final options = await showDialog<({String format, bool embedCover})>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('转换音频格式'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                track.title.trim().isEmpty ? track.filename : track.title,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: target,
                decoration: const InputDecoration(labelText: '目标格式'),
                items: [
                  for (final format in availableFormats)
                    DropdownMenuItem(
                      value: format,
                      child: Text(_formatLabel(format)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => target = value);
                },
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('写入封面元信息'),
                subtitle: const Text('压缩至长边 800px / JPEG 85'),
                value: embedCover,
                onChanged: (value) => setState(() => embedCover = value),
              ),
              const SizedBox(height: 8),
              Text(
                '将生成新文件，不会修改原始音频；新文件会写入歌曲、歌手、专辑信息。',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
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
            onPressed: () =>
                Navigator.of(dialogContext)
                    .pop((format: target, embedCover: embedCover)),
            child: const Text('下一步'),
          ),
        ],
      ),
    ),
  );
  if (options == null || !context.mounted) return;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('再次确认转换？'),
      content: Text(
        '将把「${track.title.trim().isEmpty ? track.filename : track.title}」'
        '转换为 ${_formatLabel(options.format)} 并写入元信息。\n'
        '原始文件保持不变。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('开始转换'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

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
          Expanded(child: Text('正在转换并写入元信息…')),
        ],
      ),
    ),
  );
  Directory? tempDir;
  try {
    const androidBridge = AndroidLibraryBridge();
    var sourcePath = track.path;
    if (androidBridge.isAndroid && sourcePath.startsWith('content://')) {
      sourcePath = await androidBridge.materializeTrack(track.path);
    }
    tempDir = await Directory.systemTemp.createTemp('qilv_convert_');
    final outputPath =
        '${tempDir.path}${Platform.pathSeparator}converted.'
        '${options.format}';
    await const AudioTranscoder().convert(
      inputPath: sourcePath,
      outputPath: outputPath,
      format: options.format,
    );
    if (!context.mounted) return;
    final api = context.read<ApiClient>();
    final coverUrl = track.cover.trim();
    await api.embedFileMetadata(
      path: outputPath,
      title: track.title.trim(),
      artist: track.artist.trim(),
      album: track.album.trim(),
      embedCover: options.embedCover,
      trackPath: track.path,
      coverUrl: coverUrl.startsWith('http') ? coverUrl : '',
    );
    final bytes = await File(outputPath).readAsBytes();
    final template = DownloadPreferences.instance.filenameTemplate;
    final baseName = renderDownloadFilenameTemplate(
      template,
      title: track.title.trim().isEmpty ? track.path : track.title.trim(),
      artist: track.artist,
      album: track.album,
      id: track.path,
    );
    final fileName =
        '${baseName.trim().isEmpty ? 'converted' : baseName.trim()}.${options.format}';
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: _formatMimeType(options.format),
      dialogTitle: '保存转换后的音频',
    );
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    if (uri == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已取消保存转换后的文件')));
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已保存转换后的文件「$fileName」')));
    }
  } catch (error) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('转换失败：${friendlyError(error)}')));
    }
  } finally {
    if (tempDir != null && await tempDir.exists()) {
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {
        // Best-effort temp cleanup.
      }
    }
  }
}
