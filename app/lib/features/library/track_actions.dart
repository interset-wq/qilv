import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/library_controller.dart';
import '../../core/models.dart';

/// Lets the user add a local [track] to one of their playlists.
Future<void> addTrackToPlaylist(BuildContext context, LocalTrack track) async {
  final library = context.read<LibraryController>();
  if (library.playlists.isEmpty) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('先创建一个歌单')));
    return;
  }
  final selected = await showModalBottomSheet<PlaylistInfo>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          const ListTile(title: Text('添加到歌单')),
          for (final playlist in library.playlists)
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
  if (selected == null || !context.mounted) return;
  try {
    await library.addToPlaylist(selected, track);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已加入「${selected.name}」')));
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('加入歌单失败：$error')));
    }
  }
}
