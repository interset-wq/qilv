import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import 'metadata_editor.dart';
import '../../core/user_error.dart';

/// Opens the metadata calibration dialog for a local track, saves the result
/// to the library, and refreshes the live playback queue when applicable.
Future<bool> editLocalTrackMetadata(
  BuildContext context,
  LocalTrack track, {
  bool startOnlineMatch = false,
}) async {
  if (track.isRemote) return false;
  final result = await showTrackMetadataEditor(
    context,
    track,
    startOnlineMatch: startOnlineMatch,
  );
  if (result == null || !context.mounted) return false;
  try {
    final library = context.read<LibraryController>();
    final updated = await library.updateTrackMetadata(
      track,
      title: result.title,
      artist: result.artist,
      album: result.album,
      coverUrl: result.coverUrl,
      coverSource: result.coverSource,
    );
    if (!context.mounted) return true;
    try {
      await context.read<PlayerController>().updateTrackMetadata(updated);
    } catch (_) {
      // Playback may not be initialized in preview-only surfaces.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.coverUrl.isEmpty ? '歌曲信息已更新' : '歌曲信息与封面已更新'),
        ),
      );
    }
    return true;
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('更新歌曲信息失败：${friendlyError(error)}')),
      );
    }
    return false;
  }
}
