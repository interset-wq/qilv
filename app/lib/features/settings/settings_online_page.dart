import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/online_controller.dart';
import '../shared/mobile_ui.dart';
import 'download_settings_tiles.dart';
import 'settings_widgets.dart';

class SettingsOnlinePage extends StatelessWidget {
  const SettingsOnlinePage({super.key, this.onOpenSources});

  final VoidCallback? onOpenSources;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final online = context.watch<OnlineController>();
    final enabled = online.online.enabled;
    return SettingsPageScaffold(
      title: '在线与下载',
      children: [
        const SettingsSectionLabel('在线与音源'),
        QilvMobileCard(
          padding: const EdgeInsets.all(14),
          radius: 22,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SettingsIcon(
                    enabled
                        ? Icons.cloud_done_outlined
                        : Icons.cloud_off_outlined,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '在线播放与下载',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          enabled
                              ? '已开启 · ${online.activeSources.length} / ${online.sources.length} 个音源启用'
                              : '未开启 · 可在音源页查看说明并开启',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: onOpenSources == null
                    ? null
                    : () {
                        Navigator.of(context).maybePop();
                        onOpenSources!();
                      },
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: const Text('管理音源与账号'),
              ),
            ],
          ),
        ),
        const SettingsSectionLabel('下载'),
        QilvMobileCard(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          radius: 22,
          child: const DownloadPreferencesTiles(),
        ),
      ],
    );
  }
}
