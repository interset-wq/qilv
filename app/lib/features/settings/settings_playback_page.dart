import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/settings_controller.dart';
import 'settings_widgets.dart';

class SettingsPlaybackPage extends StatelessWidget {
  const SettingsPlaybackPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    return SettingsPageScaffold(
      title: '播放与导航',
      children: [
        const SettingsSectionLabel('播放'),
        SettingsCardColumn(
          children: [
            SettingsSwitchTile(
              icon: Icons.queue_music_rounded,
              title: '启动时恢复播放队列',
              subtitle: '关闭后每次启动从空白队列开始，不自动恢复上次播放进度',
              value: settings.restorePlaybackQueue,
              onChanged: settings.setRestorePlaybackQueue,
            ),
            SettingsSwitchTile(
              icon: Icons.swap_horiz_rounded,
              title: '歌曲交叉淡化',
              subtitle: '歌曲结束前 4 秒淡出并与下一首淡入过渡',
              value: settings.crossfadeEnabled,
              onChanged: settings.setCrossfadeEnabled,
            ),
            SettingsSwitchTile(
              icon: Icons.graphic_eq_rounded,
              title: '统一音量',
              subtitle: '按曲目响度自动调整播放音量，减少不同音源和格式之间的音量差异',
              value: settings.volumeNormalization,
              onChanged: settings.setVolumeNormalization,
            ),
            SettingsSwitchTile(
              icon: Icons.sync_alt_rounded,
              title: '试听自动换源',
              subtitle: '当前音源只有试听片段时，自动尝试其他音源播放完整版；找不到时继续播放试听',
              value: settings.autoSwitchPreviewSource,
              onChanged: settings.setAutoSwitchPreviewSource,
            ),
          ],
        ),
        const SettingsSectionLabel('导航'),
        SettingsCardColumn(
          children: [
            SettingsSwitchTile(
              icon: Icons.build_outlined,
              title: '显示工具箱',
              subtitle: '在底部导航和侧边栏显示工具箱',
              value: settings.showToolbox,
              onChanged: settings.setShowToolbox,
            ),
            SettingsSwitchTile(
              icon: Icons.forum_outlined,
              title: '显示栖律助手',
              subtitle: '在底部导航和侧边栏显示栖律助手',
              value: settings.showAssistant,
              onChanged: settings.setShowAssistant,
            ),
          ],
        ),
      ],
    );
  }
}
