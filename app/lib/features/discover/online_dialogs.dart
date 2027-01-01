import 'package:material_ui/material_ui.dart';

import '../../core/online_controller.dart';

const _fallbackNotice =
    '在线搜索使用 music-lib 与第三方音源接口。请仅播放和下载你有权访问的内容，'
    '并遵守音源服务条款与当地法律。栖律不会绕过 DRM 或抓取未授权内容，也不会把 Cookie 写入数据库。';

/// Shows the explicit online usage notice and enables online playback/download
/// only after the user accepts it.
Future<bool> showOnlineConsentDialog(
  BuildContext context,
  OnlineController online,
) async {
  final notice = online.online.notice.trim().isNotEmpty
      ? online.online.notice
      : _fallbackNotice;
  final accepted = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('开启在线播放与下载'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('开启后，你可以按音源能力解析在线播放流并下载曲目。请先阅读以下说明：'),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(dialogContext)
                    .colorScheme
                    .surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                notice,
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('暂不开启'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('同意并开启'),
        ),
      ],
    ),
  );
  if (accepted != true) return false;
  final enabled = await online.enableOnline();
  if (!context.mounted) return enabled;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(enabled ? '已开启在线播放与下载' : online.error ?? '开启失败，请稍后重试'),
    ),
  );
  return enabled;
}
