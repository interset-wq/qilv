import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../shared/download_quality_sheet.dart';

/// Whether the currently playing track can be queued as a remote download.
bool canDownloadPlaybackTrack(OnlineController online, LocalTrack track) {
  if (!track.isRemote || track.remotePayload == null) return false;
  final capability = online.sourceById(track.remoteSource)?.capabilities;
  return capability?.download == true;
}

/// Handles the playback download action using the existing job state so a
/// completed or active download is not silently started again.
Future<void> handlePlaybackDownload(
  BuildContext context,
  LocalTrack track,
  DownloadJob? job,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  void showMessage(String message) {
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  if (job != null) {
    if (job.isCompleted) {
      showMessage('已下载完成，可在工具箱中播放或导出。');
      return;
    }
    if (job.isActive) {
      showMessage('正在下载：${job.statusLabel}');
      return;
    }
    if (job.isPaused) {
      showMessage('下载已暂停，可在工具箱中继续下载。');
      return;
    }
  }
  await downloadPlaybackTrack(context, track);
}

/// Queues the current remote track for download at the global preference or
/// the user-selected quality. Shows user-facing feedback and returns whether
/// a download job was created or deduplicated successfully.
Future<bool> downloadPlaybackTrack(
  BuildContext context,
  LocalTrack track,
) async {
  final online = context.read<OnlineController>();
  final messenger = ScaffoldMessenger.maybeOf(context);
  void showMessage(String message) {
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  if (!online.online.enabled) {
    showMessage('在线播放与下载未开启，请先在「设置 → 音源与账号」中开启。');
    return false;
  }
  final payload = track.remotePayload;
  if (payload == null) {
    showMessage('当前曲目没有可用的在线下载信息。');
    return false;
  }
  final remote = RemoteTrack.fromJson(
    Map<String, dynamic>.from(payload),
    fallbackSource: track.remoteSource,
  );
  final quality = await resolveDownloadQuality(
    context,
    online: online,
    sourceId: remote.source,
    sourceName: online.sourceById(remote.source)?.name ?? remote.source,
    title: track.title,
  );
  if (quality == null || !context.mounted) return false;
  try {
    final job = await online.startDownload(remote, quality);
    showMessage(
      job.duplicate ? '已存在相同下载，未重复保存文件。' : '已加入下载队列，可在工具箱的“在线下载”中查看进度。',
    );
    return true;
  } on ApiException catch (exception) {
    showMessage('下载失败：${exception.friendlyMessage}');
    return false;
  } catch (exception) {
    showMessage('下载失败：${friendlyError(exception)}');
    return false;
  }
}
