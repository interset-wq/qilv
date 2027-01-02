import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/android_library_bridge.dart';
import '../../core/project_info.dart';
import '../../core/settings_controller.dart';
import '../../core/update_checker.dart';
import '../shared/mobile_ui.dart';
import '../shared/qilv_layout.dart';
import 'settings_about_page.dart';
import 'settings_assistant_page.dart';
import 'settings_library_page.dart';
import 'settings_online_page.dart';
import 'settings_playback_page.dart';
import 'settings_storage_page.dart';
import 'settings_widgets.dart';

/// Opens the full-screen settings page above the shell.
Future<void> openSettingsPage(
  BuildContext context, {
  VoidCallback? onOpenSources,
  VoidCallback? onOpenToolbox,
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => SettingsPage(
        onOpenSources: onOpenSources,
        onOpenToolbox: onOpenToolbox,
      ),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, .03),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    this.onOpenSources,
    this.onOpenToolbox,
    this.embedded = false,
    this.openExternalUrl,
    this.updateChecker,
    this.versionLoader,
  });

  final VoidCallback? onOpenSources;
  final VoidCallback? onOpenToolbox;
  final bool embedded;

  /// Test hooks; production uses url_launcher, GitHub releases, and package
  /// metadata by default.
  final Future<bool> Function(Uri uri)? openExternalUrl;
  final Future<UpdateCheckResult> Function(String currentVersion)?
  updateChecker;
  final Future<ProjectVersion> Function()? versionLoader;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool get _isAndroid => const AndroidLibraryBridge().isAndroid;

  void _openPage(Widget page) {
    Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  void _openShellPage(VoidCallback callback) {
    if (!widget.embedded) Navigator.of(context).maybePop();
    callback();
  }

  void _openSourcesFromSecondary() {
    final callback = widget.onOpenSources;
    if (callback == null) return;
    _openShellPage(callback);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsController>();
    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    widget.embedded ? 16 : 12,
                    6,
                    16,
                    6,
                  ),
                  child: Row(
                    children: [
                      if (!widget.embedded) ...[
                        QilvMobileIconButton(
                          icon: Icons.arrow_back_rounded,
                          tooltip: '返回',
                          size: 40,
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                        const SizedBox(width: 6),
                      ],
                      const Expanded(child: QilvPageTitle('设置')),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    children: [
                      const SettingsSectionLabel('外观'),
                      _appearanceCard(context, settings),
                      const SettingsSectionLabel('更多设置'),
                      SettingsCardColumn(
                        children: [
                          SettingsEntryTile(
                            icon: Icons.play_circle_outline_rounded,
                            title: '播放与导航',
                            subtitle: '播放恢复、交叉淡化、统一音量与导航显示',
                            onTap: () =>
                                _openPage(const SettingsPlaybackPage()),
                          ),
                          SettingsEntryTile(
                            icon: Icons.library_music_outlined,
                            title: '曲库与扫描',
                            subtitle: '曲库统计、扫描目录与重新扫描',
                            onTap: () => _openPage(const SettingsLibraryPage()),
                          ),
                          SettingsEntryTile(
                            icon: Icons.cloud_outlined,
                            title: '在线与下载',
                            subtitle: '在线开关、音源账号、下载音质与格式',
                            onTap: () => _openPage(
                              SettingsOnlinePage(
                                onOpenSources: widget.onOpenSources == null
                                    ? null
                                    : _openSourcesFromSecondary,
                              ),
                            ),
                          ),
                          SettingsEntryTile(
                            icon: Icons.auto_awesome_outlined,
                            title: '栖律助手',
                            subtitle: '可选启用、API 地址、模型与 API Key',
                            onTap: () =>
                                _openPage(const SettingsAssistantPage()),
                          ),
                          if (_isAndroid)
                            SettingsEntryTile(
                              icon: Icons.sd_storage_outlined,
                              title: '存储',
                              subtitle: '播放缓存占用与清理',
                              onTap: () =>
                                  _openPage(const SettingsStoragePage()),
                            ),
                          if (settings.showToolbox)
                            SettingsEntryTile(
                              icon: Icons.build_outlined,
                              title: '工具箱与备份',
                              subtitle: '备份与恢复、重复曲目检查、歌单导出',
                              onTap: widget.onOpenToolbox == null
                                  ? null
                                  : () => _openShellPage(widget.onOpenToolbox!),
                            ),
                          SettingsEntryTile(
                            icon: Icons.info_outline_rounded,
                            title: '关于',
                            subtitle: '版本、更新、仓库与许可证',
                            onTap: () => _openPage(
                              SettingsAboutPage(
                                openExternalUrl: widget.openExternalUrl,
                                updateChecker: widget.updateChecker,
                                versionLoader: widget.versionLoader,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _appearanceCard(BuildContext context, SettingsController settings) {
    final theme = Theme.of(context);
    const modes = [ThemeMode.system, ThemeMode.light, ThemeMode.dark];
    final selected = modes.indexOf(settings.themeMode);
    return QilvMobileCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SettingsIcon(Icons.palette_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '主题模式',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '切换后立即生效并保存在此设备',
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
          const SizedBox(height: 12),
          QilvMobileSegmented(
            labels: const ['跟随系统', '浅色', '深色'],
            selectedIndex: selected < 0 ? 0 : selected,
            onChanged: (index) => settings.setThemeMode(modes[index]),
          ),
        ],
      ),
    );
  }
}
