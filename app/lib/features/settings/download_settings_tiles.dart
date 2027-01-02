import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/download_preferences.dart';
import '../shared/download_quality_sheet.dart';

/// Download naming, transcoding and tag preferences shown in settings.
class DownloadPreferencesTiles extends StatelessWidget {
  const DownloadPreferencesTiles({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preferences = DownloadPreferences.instance;
    return ListenableBuilder(
      listenable: preferences,
      builder: (context, _) => Material(
        color: Colors.transparent,
        child: Column(
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              leading: const Icon(Icons.high_quality_outlined, size: 22),
              title: Text(
                '下载音质',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                downloadQualityLabel(preferences.quality),
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: () => showDownloadQualityPreferenceSheet(context),
            ),
            Divider(height: 1, color: theme.dividerColor.withValues(alpha: .7)),
            ListTile(
              contentPadding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              leading: const Icon(
                Icons.drive_file_rename_outline_rounded,
                size: 22,
              ),
              title: Text(
                '保存文件名',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                preferences.filenameTemplate,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: () => _showFilenameDialog(context, preferences),
            ),
            Divider(height: 1, color: theme.dividerColor.withValues(alpha: .7)),
            ListTile(
              contentPadding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              leading: const Icon(Icons.transform_rounded, size: 22),
              title: Text(
                '下载格式转换',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                downloadConvertFormatLabel(preferences.convertFormat),
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: () => _showConvertFormatSheet(context, preferences),
            ),
            Divider(height: 1, color: theme.dividerColor.withValues(alpha: .7)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              secondary: const Icon(Icons.image_outlined, size: 22),
              title: Text(
                '写入封面元信息',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                '将封面压缩到长边 800px / JPEG 85 后写入 MP3、FLAC、M4A 标签；关闭则只写歌曲、歌手、专辑',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
              value: preferences.embedCoverInMetadata,
              onChanged: preferences.setEmbedCoverInMetadata,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showFilenameDialog(
    BuildContext context,
    DownloadPreferences preferences,
  ) async {
    final controller = TextEditingController(
      text: preferences.filenameTemplate,
    );
    final saved = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) {
          final preview = renderDownloadFilenameTemplate(
            controller.text,
            title: '夜曲',
            artist: '周杰伦',
            album: '十一月的萧邦',
            id: 'song-1',
          );
          return AlertDialog(
            title: const Text('保存文件名'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: controller,
                      decoration: const InputDecoration(
                        labelText: '文件名模板',
                        helperText: '可用变量：{artist} {title} {album} {id}',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final preset in downloadFilenamePresets)
                          ActionChip(
                            label: Text(preset),
                            onPressed: () {
                              controller.text = preset;
                              setState(() {});
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '预览：${preview.isEmpty ? '未命名' : preview}.mp3',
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
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.of(dialogContext).pop(controller.text.trim()),
                child: const Text('保存'),
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
    if (saved != null) await preferences.setFilenameTemplate(saved);
  }

  Future<void> _showConvertFormatSheet(
    BuildContext context,
    DownloadPreferences preferences,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '下载格式转换',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    Platform.isAndroid
                        ? '下载完成后转换为 M4A (AAC)，并尽量写入歌曲、歌手、专辑与压缩封面。'
                        : '下载完成后使用内置编码器转换格式，并尽量写入歌曲、歌手、专辑与压缩封面。',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                children: [
                  for (final option in downloadConvertFormatOptions)
                    if (!Platform.isAndroid ||
                        option.value.isEmpty ||
                        option.value == 'm4a')
                      ListTile(
                        dense: true,
                        leading: Icon(
                          option.value.isEmpty
                              ? Icons.music_note_rounded
                              : Icons.audiotrack_rounded,
                          size: 21,
                        ),
                        title: Text(option.label),
                        trailing: preferences.convertFormat == option.value
                            ? Icon(
                                Icons.check_rounded,
                                color: Theme.of(context).colorScheme.primary,
                              )
                            : null,
                        onTap: () async {
                          await preferences.setConvertFormat(option.value);
                          if (sheetContext.mounted) {
                            Navigator.of(sheetContext).pop();
                          }
                        },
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
