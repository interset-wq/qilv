import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../../core/track_metadata_batch.dart';

class _BatchMetadataEdit {
  const _BatchMetadataEdit({this.title, this.artist, this.album});

  final String? title;
  final String? artist;
  final String? album;
}

/// Confirms and applies optional title/artist/album changes to selected local
/// library tracks. Audio files, tags, and covers are never modified.
Future<void> editLocalTracksMetadataBatch(
  BuildContext context,
  List<LocalTrack> tracks,
) async {
  final editable = [
    for (final track in tracks)
      if (!track.isRemote && track.path.trim().isNotEmpty) track,
  ];
  if (editable.isEmpty) {
    _toast(context, '所选曲目中没有可编辑信息的本地曲目');
    return;
  }
  final skipped = tracks.length - editable.length;
  final edit = await showDialog<_BatchMetadataEdit>(
    context: context,
    builder: (_) =>
        _BatchMetadataEditorDialog(tracks: editable, skipped: skipped),
  );
  if (edit == null || !context.mounted) return;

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
          Expanded(child: Text('正在更新歌曲信息…')),
        ],
      ),
    ),
  );
  try {
    final api = context.read<ApiClient>();
    final library = context.read<LibraryController>();
    final summary = await api.updateLibraryTrackMetadataBatch(
      [for (final track in editable) track.path],
      title: edit.title,
      artist: edit.artist,
      album: edit.album,
    );
    if (summary.updated > 0) {
      try {
        await library.refresh();
      } catch (_) {
        // Metadata is already saved; the next library refresh catches up.
      }
      if (context.mounted) {
        try {
          final player = context.read<PlayerController>();
          for (final result in summary.results) {
            final updated = result.track;
            if (result.isUpdated && updated != null) {
              await player.updateTrackMetadata(updated);
            }
          }
        } catch (_) {
          // Playback may not be initialized in preview-only surfaces.
        }
      }
    }
    if (navigator.mounted) navigator.pop();
    if (!context.mounted) return;
    await _showBatchMetadataSummary(context, summary, skipped: skipped);
  } catch (error) {
    if (navigator.mounted) navigator.pop();
    if (context.mounted) {
      _toast(context, '更新歌曲信息失败：${friendlyError(error)}');
    }
  }
}

class _BatchMetadataEditorDialog extends StatefulWidget {
  const _BatchMetadataEditorDialog({
    required this.tracks,
    required this.skipped,
  });

  final List<LocalTrack> tracks;
  final int skipped;

  @override
  State<_BatchMetadataEditorDialog> createState() =>
      _BatchMetadataEditorDialogState();
}

class _BatchMetadataEditorDialogState
    extends State<_BatchMetadataEditorDialog> {
  final _title = TextEditingController();
  final _artist = TextEditingController();
  final _album = TextEditingController();
  bool _editTitle = false;
  bool _editArtist = false;
  bool _editAlbum = false;

  @override
  void initState() {
    super.initState();
    _title.addListener(_onFieldChanged);
  }

  @override
  void dispose() {
    _title.removeListener(_onFieldChanged);
    _title.dispose();
    _artist.dispose();
    _album.dispose();
    super.dispose();
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  bool get _hasSelection => _editTitle || _editArtist || _editAlbum;

  bool get _canSave =>
      _hasSelection && (!_editTitle || _title.text.trim().isNotEmpty);

  void _save() {
    if (!_canSave) return;
    Navigator.of(context).pop(
      _BatchMetadataEdit(
        title: _editTitle ? _title.text.trim() : null,
        artist: _editArtist ? _artist.text.trim() : null,
        album: _editAlbum ? _album.text.trim() : null,
      ),
    );
  }

  Widget _field({
    required Key key,
    required bool enabled,
    required ValueChanged<bool> onChanged,
    required TextEditingController controller,
    required String label,
    required String hint,
    String? errorText,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 42,
            height: 48,
            child: Checkbox(
              key: key,
              value: enabled,
              onChanged: (value) => onChanged(value ?? false),
            ),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              enabled: enabled,
              maxLength: 300,
              decoration: InputDecoration(
                labelText: label,
                hintText: enabled ? hint : '不修改',
                errorText: errorText,
                counterText: '',
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final multiple = widget.tracks.length > 1;
    return AlertDialog(
      title: const Text('批量编辑歌曲信息'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '将更新所选 ${widget.tracks.length} 首曲目的曲库显示信息，仅修改勾选的字段。'
                '不会修改音频文件、音频标签或封面。',
              ),
              if (widget.skipped > 0) ...[
                const SizedBox(height: 8),
                Text(
                  '另有 ${widget.skipped} 首因不是本地曲库曲目将被跳过。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              _field(
                key: const ValueKey('batch-metadata-title'),
                enabled: _editTitle,
                onChanged: (value) => setState(() => _editTitle = value),
                controller: _title,
                label: '曲目名称',
                hint: '输入新的曲目名称',
                errorText: _editTitle && _title.text.trim().isEmpty
                    ? '曲目名称不能为空'
                    : null,
              ),
              if (_editTitle && multiple) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(42, 0, 0, 8),
                  child: Text(
                    '为多首曲目设置相同歌名可能覆盖原有歌名，请确认。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ],
              _field(
                key: const ValueKey('batch-metadata-artist'),
                enabled: _editArtist,
                onChanged: (value) => setState(() => _editArtist = value),
                controller: _artist,
                label: '歌手',
                hint: '输入新的歌手，留空可清除',
              ),
              _field(
                key: const ValueKey('batch-metadata-album'),
                enabled: _editAlbum,
                onChanged: (value) => setState(() => _editAlbum = value),
                controller: _album,
                label: '专辑',
                hint: '输入新的专辑，留空可清除',
              ),
              const SizedBox(height: 4),
              Text(
                '留空并勾选歌手或专辑会清除该字段；未勾选的字段保持每首曲目原值。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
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
          onPressed: _canSave ? _save : null,
          child: const Text('更新信息'),
        ),
      ],
    );
  }
}

Future<void> _showBatchMetadataSummary(
  BuildContext context,
  TrackMetadataBatchSummary summary, {
  required int skipped,
}) async {
  final failures = [
    for (final result in summary.results)
      if (result.isFailed) result,
  ];
  if (failures.isEmpty) {
    final parts = <String>[];
    if (summary.updated > 0) parts.add('已更新 ${summary.updated} 首曲目的信息');
    if (skipped > 0) parts.add('跳过 $skipped 首');
    _toast(context, parts.isEmpty ? '没有更新任何曲目信息' : parts.join('，'));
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
      title: Text(summary.updated > 0 ? '部分曲目更新失败' : '更新歌曲信息失败'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Text(
            '已更新 ${summary.updated} 首，失败 ${summary.failed} 首'
            '${skipped > 0 ? '，跳过 $skipped 首' : ''}。'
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
