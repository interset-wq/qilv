import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/library_controller.dart';
import '../../core/user_error.dart';
import '../../core/models.dart';

void _toast(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<String?> showPlaylistNameDialog(
  BuildContext context, {
  required String title,
  required String actionLabel,
  String? initialName,
  String hint = '例如：夜晚慢听',
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _PlaylistNameDialog(
      title: title,
      actionLabel: actionLabel,
      initialName: initialName,
      hint: hint,
    ),
  );
}

Future<void> createPlaylistAction(BuildContext context) async {
  final name = await showPlaylistNameDialog(
    context,
    title: '新建歌单',
    actionLabel: '创建',
  );
  if (name == null || name.trim().isEmpty || !context.mounted) return;
  final trimmed = name.trim();
  try {
    await context.read<LibraryController>().createPlaylist(trimmed);
    if (context.mounted) _toast(context, '歌单「$trimmed」已创建');
  } catch (error) {
    if (context.mounted) _toast(context, '创建歌单失败：${friendlyError(error)}');
  }
}

Future<void> renamePlaylistAction(
  BuildContext context,
  PlaylistInfo playlist,
) async {
  final name = await showPlaylistNameDialog(
    context,
    title: '重命名歌单',
    actionLabel: '保存',
    initialName: playlist.name,
    hint: '输入新的歌单名称',
  );
  if (name == null || name.trim().isEmpty || !context.mounted) return;
  final trimmed = name.trim();
  if (trimmed == playlist.name) return;
  try {
    await context.read<LibraryController>().renamePlaylist(playlist, trimmed);
    if (context.mounted) _toast(context, '歌单已重命名为「$trimmed」');
  } catch (error) {
    if (context.mounted) _toast(context, '重命名失败：${friendlyError(error)}');
  }
}

/// Confirms and deletes a local playlist without touching tracks or favorites.
Future<bool> deletePlaylistAction(
  BuildContext context,
  PlaylistInfo playlist,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('删除歌单？'),
      content: Text(
        '将删除歌单「${playlist.name}」，其中的 ${playlist.trackCount} 首曲目关联也会移除；本地曲目、收藏和其他歌单不受影响。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  try {
    await context.read<LibraryController>().deletePlaylist(playlist.id);
    if (context.mounted) _toast(context, '已删除歌单「${playlist.name}」');
    return true;
  } catch (error) {
    if (context.mounted) _toast(context, '删除歌单失败：${friendlyError(error)}');
    return false;
  }
}

/// Removes one track association from a playlist, keeping the track in the
/// library and favorites untouched.
Future<bool> removeTrackFromPlaylistAction(
  BuildContext context,
  int playlistId,
  LocalTrack track,
) async {
  try {
    await context.read<LibraryController>().removeFromPlaylist(
      playlistId,
      track,
    );
    if (context.mounted) _toast(context, '已从歌单移除「${track.title}」');
    return true;
  } catch (error) {
    if (context.mounted) _toast(context, '移出歌单失败：${friendlyError(error)}');
    return false;
  }
}

/// Shows a reusable playlist picker. Pass [excludePlaylistId] when moving
/// tracks out of the current playlist.
Future<PlaylistInfo?> showPlaylistPicker(
  BuildContext context, {
  String title = '添加到歌单',
  int? excludePlaylistId,
}) {
  final library = context.read<LibraryController>();
  final available = [
    for (final playlist in library.playlists)
      if (playlist.id != excludePlaylistId) playlist,
  ];
  if (available.isEmpty) return Future.value(null);
  return showModalBottomSheet<PlaylistInfo>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(title: Text(title)),
          for (final playlist in available)
            ListTile(
              leading: const Icon(Icons.queue_music_rounded),
              title: Text(playlist.name),
              subtitle: Text('${playlist.trackCount} 首曲目'),
              onTap: () => Navigator.pop(sheetContext, playlist),
            ),
        ],
      ),
    ),
  );
}

/// Adds the selected local tracks to another playlist after explicit choice.
Future<bool> addTracksToPlaylistAction(
  BuildContext context, {
  required List<LocalTrack> tracks,
  int? excludePlaylistId,
}) async {
  if (tracks.isEmpty) return false;
  final library = context.read<LibraryController>();
  final available = library.playlists.where(
    (playlist) => playlist.id != excludePlaylistId,
  );
  if (available.isEmpty) {
    _toast(context, excludePlaylistId == null ? '先创建一个歌单' : '还没有其他歌单，请先新建歌单');
    return false;
  }
  final selected = await showPlaylistPicker(
    context,
    title: '添加 ${tracks.length} 首曲目到歌单',
    excludePlaylistId: excludePlaylistId,
  );
  if (selected == null || !context.mounted) return false;
  try {
    await library.addTracksToPlaylist(selected, tracks);
    if (context.mounted) {
      _toast(context, '已将 ${tracks.length} 首曲目加入「${selected.name}」');
    }
    return true;
  } catch (error) {
    if (context.mounted) _toast(context, '加入歌单失败：${friendlyError(error)}');
    return false;
  }
}

class _PlaylistNameDialog extends StatefulWidget {
  const _PlaylistNameDialog({
    required this.title,
    required this.actionLabel,
    required this.hint,
    this.initialName,
  });

  final String title;
  final String actionLabel;
  final String hint;
  final String? initialName;

  @override
  State<_PlaylistNameDialog> createState() => _PlaylistNameDialogState();
}

class _PlaylistNameDialogState extends State<_PlaylistNameDialog> {
  late final TextEditingController _name;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialName ?? '';
    _name = TextEditingController(text: initial)
      ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _name,
      autofocus: true,
      maxLength: 60,
      decoration: InputDecoration(hintText: widget.hint),
      onSubmitted: (value) => Navigator.pop(context, value),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _name.text),
        child: Text(widget.actionLabel),
      ),
    ],
  );
}
