import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/android_library_bridge.dart';
import '../../core/api_client.dart';
import '../../core/download_preferences.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../core/project_info.dart';
import '../../core/settings_controller.dart';
import '../../core/update_checker.dart';
import '../shared/download_quality_sheet.dart';
import '../shared/mobile_ui.dart';
import 'legal_document_page.dart';
import 'settings_about_section.dart';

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
  Future<Map<String, dynamic>>? _summary;
  Future<PlaybackCacheInfo>? _cache;
  ProjectVersion _version = const ProjectVersion(version: '');
  bool _clearingCache = false;
  bool _checkingUpdate = false;
  String _updateStatus = '';

  bool get _isAndroid => const AndroidLibraryBridge().isAndroid;

  @override
  void initState() {
    super.initState();
    _summary = context.read<ApiClient>().librarySummary();
    if (_isAndroid) {
      _cache = const AndroidLibraryBridge().cacheInfo();
    }
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final loader = widget.versionLoader ?? loadProjectVersion;
    final version = await loader();
    if (!mounted) return;
    setState(() => _version = version);
  }

  Future<bool> _launchUri(Uri uri) async {
    final launcher = widget.openExternalUrl;
    if (launcher != null) return launcher(uri);
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  Future<void> _openLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final opened = await _launchUri(uri);
    if (!opened && mounted) _toast('无法打开链接：$url');
  }

  Future<void> _checkUpdates() async {
    if (_checkingUpdate) return;
    setState(() {
      _checkingUpdate = true;
      _updateStatus = '';
    });
    try {
      final current = _version.version.trim().isEmpty
          ? '0.0.0'
          : _version.version.trim();
      final checker =
          widget.updateChecker ??
          ((value) => checkForUpdates(currentVersion: value));
      final result = await checker(current);
      if (!mounted) return;
      setState(() {
        _checkingUpdate = false;
        _updateStatus = result.hasUpdate
            ? '发现新版本 v${result.latestVersion}'
            : '已是最新版本';
      });
      if (result.hasUpdate) {
        await _showUpdateDialog(result);
      } else {
        _toast('当前已是最新版本');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _checkingUpdate = false;
        _updateStatus = '检查更新失败';
      });
      _toast('$error');
    }
  }

  Future<void> _showUpdateDialog(UpdateCheckResult result) async {
    final published = result.publishedAt.trim();
    final name = result.releaseName.trim();
    final openRelease = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('发现新版本'),
        content: Text(
          [
            '当前版本：${_version.label}',
            '最新版本：v${result.latestVersion}',
            if (name.isNotEmpty) '版本名称：$name',
            if (published.isNotEmpty) '发布时间：$published',
            '',
            '前往 GitHub Releases 查看更新内容并下载？',
          ].join('\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('前往下载'),
          ),
        ],
      ),
    );
    if (openRelease == true) await _openLink(result.releaseUrl);
  }

  void _openLegalDocument({
    required String title,
    required String assetPath,
    bool showFlutterLicenses = false,
  }) {
    Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => LegalDocumentPage(
          title: title,
          assetPath: assetPath,
          version: _version,
          showFlutterLicenses: showFlutterLicenses,
        ),
      ),
    );
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _reloadSummary() {
    setState(() {
      _summary = context.read<ApiClient>().librarySummary();
    });
  }

  Future<void> _rescan() async {
    final library = context.read<LibraryController>();
    final settings = context.read<SettingsController>();
    if (library.scanning) return;
    try {
      final count = await library.rescan(
        scanAllRoots: settings.scanAllLibraryRoots,
      );
      if (mounted) {
        _reloadSummary();
        _toast('扫描完成，本次索引 $count 首');
      }
    } catch (error) {
      if (mounted) _toast('扫描失败：$error');
    }
  }

  Future<void> _clearCache() async {
    if (_clearingCache) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清理播放缓存？'),
        content: const Text('已暂存到应用私有目录的在线播放副本会被删除，下次播放时需要重新读取原文件。原音乐文件不会被修改。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清理'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _clearingCache = true);
    try {
      final info = await const AndroidLibraryBridge().clearCache();
      if (!mounted) return;
      setState(() => _cache = Future.value(info));
      _toast('播放缓存已清理');
    } catch (error) {
      if (mounted) _toast('清理缓存失败：$error');
    } finally {
      if (mounted) setState(() => _clearingCache = false);
    }
  }

  void _openShellPage(VoidCallback callback) {
    if (!widget.embedded) Navigator.of(context).maybePop();
    callback();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsController>();
    final online = context.watch<OnlineController>();
    final library = context.watch<LibraryController>();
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
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '设置',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -.5,
                              ),
                            ),
                            Text(
                              '外观、播放、曲库与在线服务',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.5,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    children: [
                      const _SectionLabel('外观'),
                      _appearanceCard(context, settings),
                      const _SectionLabel('导航'),
                      _navigationCard(context, settings),
                      const _SectionLabel('播放'),
                      _playbackCard(context, settings),
                      const _SectionLabel('曲库'),
                      _libraryCard(context, library, settings),
                      const _SectionLabel('在线与音源'),
                      _onlineCard(context, online),
                      if (_isAndroid) ...[
                        const _SectionLabel('存储'),
                        _cacheCard(context),
                      ],
                      if (settings.showToolbox) ...[
                        const _SectionLabel('工具与数据'),
                        _toolsCard(context),
                      ],
                      const _SectionLabel('关于'),
                      SettingsAboutSection(
                        version: _version,
                        updateStatus: _updateStatus,
                        checkingUpdate: _checkingUpdate,
                        onCheckUpdates: _checkUpdates,
                        onOpenLink: _openLink,
                        onOpenLicense: () => _openLegalDocument(
                          title: '开源许可证',
                          assetPath: qilvLicenseAsset,
                        ),
                        onOpenDependencies: () => _openLegalDocument(
                          title: '依赖许可证',
                          assetPath: qilvThirdPartyNoticesAsset,
                          showFlutterLicenses: true,
                        ),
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
              const _SettingIcon(Icons.palette_outlined),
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

  Widget _navigationCard(BuildContext context, SettingsController settings) {
    final theme = Theme.of(context);
    return QilvMobileCard(
      padding: EdgeInsets.zero,
      radius: 22,
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            SwitchListTile(
              secondary: const _SettingIcon(Icons.build_outlined),
              title: Text(
                '显示工具箱',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                '在底部导航和侧边栏显示工具箱',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
              value: settings.showToolbox,
              onChanged: settings.setShowToolbox,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 2,
              ),
            ),
            Divider(
              height: 1,
              indent: 62,
              color: theme.dividerColor.withValues(alpha: .7),
            ),
            SwitchListTile(
              secondary: const _SettingIcon(Icons.forum_outlined),
              title: Text(
                '显示栖律助手',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                '在底部导航和侧边栏显示栖律助手',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
              value: settings.showAssistant,
              onChanged: settings.setShowAssistant,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _playbackCard(BuildContext context, SettingsController settings) {
    final theme = Theme.of(context);
    return QilvMobileCard(
      padding: EdgeInsets.zero,
      radius: 22,
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            SwitchListTile(
              secondary: const _SettingIcon(Icons.queue_music_rounded),
              title: Text(
                '启动时恢复播放队列',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                '关闭后每次启动从空白队列开始，不自动恢复上次播放进度',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
              value: settings.restorePlaybackQueue,
              onChanged: settings.setRestorePlaybackQueue,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 4,
              ),
            ),
            Divider(
              height: 1,
              indent: 62,
              color: theme.dividerColor.withValues(alpha: .7),
            ),
            SwitchListTile(
              secondary: const _SettingIcon(Icons.swap_horiz_rounded),
              title: Text(
                '歌曲交叉淡化',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                '歌曲结束前 4 秒淡出并与下一首淡入过渡',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
              value: settings.crossfadeEnabled,
              onChanged: settings.setCrossfadeEnabled,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _libraryCard(
    BuildContext context,
    LibraryController library,
    SettingsController settings,
  ) {
    final theme = Theme.of(context);
    final scanning = library.scanning;
    return QilvMobileCard(
      padding: const EdgeInsets.all(14),
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SettingIcon(Icons.library_music_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '音乐曲库',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    FutureBuilder<Map<String, dynamic>>(
                      future: _summary,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Text(
                            '读取曲库统计失败',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                              color: theme.colorScheme.error,
                            ),
                          );
                        }
                        final data = snapshot.data;
                        if (data == null) {
                          return Text(
                            '正在读取曲库信息…',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          );
                        }
                        final tracks = (data['trackCount'] as num?)?.toInt();
                        final favorites = (data['favoriteCount'] as num?)
                            ?.toInt();
                        final roots = (data['rootCount'] as num?)?.toInt();
                        return Text(
                          '${tracks ?? library.tracks.length} 首曲目 · '
                          '${favorites ?? library.favorites.length} 首收藏 · '
                          '${roots ?? library.roots.length} 个目录 · '
                          '${library.playlists.length} 个歌单',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Material(
            color: Colors.transparent,
            child: SwitchListTile(
              secondary: const _SettingIcon(Icons.folder_copy_outlined),
              title: Text(
                '扫描所有库目录',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                '关闭时仅扫描 Music 和 Downloads；开启后重新扫描会包含所有已添加的音乐目录',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
              value: settings.scanAllLibraryRoots,
              onChanged: settings.setScanAllLibraryRoots,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 2,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: scanning ? null : _rescan,
                  icon: scanning
                      ? const SizedBox.square(
                          dimension: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(scanning ? '正在扫描…' : '重新扫描曲库'),
                ),
              ),
              if (scanning && _isAndroid) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => const AndroidLibraryBridge().cancelScan(),
                  child: const Text('取消'),
                ),
              ],
            ],
          ),
          if (scanning && _isAndroid) ...[
            const SizedBox(height: 8),
            ValueListenableBuilder<int>(
              valueListenable: AndroidLibraryBridge.scanProgress,
              builder: (context, value, _) => Text(
                '已发现 $value 首曲目',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            '默认扫描 Music 和 Downloads 目录；曲库和目录会持久化保存，启动时不会重复全量扫描。',
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11.5,
              height: 1.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _onlineCard(BuildContext context, OnlineController online) {
    final theme = Theme.of(context);
    final enabled = online.online.enabled;
    return QilvMobileCard(
      padding: const EdgeInsets.all(14),
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SettingIcon(
                enabled ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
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
            onPressed: widget.onOpenSources == null
                ? null
                : () => _openShellPage(widget.onOpenSources!),
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: const Text('管理音源与账号'),
          ),
          const SizedBox(height: 6),
          Divider(height: 1, color: theme.dividerColor.withValues(alpha: .7)),
          ListenableBuilder(
            listenable: DownloadPreferences.instance,
            builder: (context, _) => Material(
              color: Colors.transparent,
              child: ListTile(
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
                  downloadQualityLabel(DownloadPreferences.instance.quality),
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                onTap: () => showDownloadQualityPreferenceSheet(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cacheCard(BuildContext context) {
    final theme = Theme.of(context);
    return QilvMobileCard(
      padding: const EdgeInsets.all(14),
      radius: 22,
      child: FutureBuilder<PlaybackCacheInfo>(
        future: _cache,
        builder: (context, snapshot) {
          final info = snapshot.data;
          final failed = snapshot.hasError;
          final loading =
              snapshot.connectionState != ConnectionState.done && !failed;
          final subtitle = failed
              ? '读取缓存信息失败'
              : loading
              ? '正在读取缓存占用…'
              : '${info!.count} 个临时文件 · ${info.sizeLabel} / 上限 ${info.limitLabel}';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const _SettingIcon(Icons.sd_storage_outlined),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '播放缓存',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: failed
                                ? theme.colorScheme.error
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '刷新缓存信息',
                    onPressed: _clearingCache
                        ? null
                        : () => setState(() {
                            _cache = const AndroidLibraryBridge().cacheInfo();
                          }),
                    icon: const Icon(Icons.refresh_rounded, size: 19),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _clearingCache || failed || (info?.bytes ?? 0) == 0
                      ? null
                      : _clearCache,
                  child: _clearingCache
                      ? const SizedBox.square(
                          dimension: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('清理缓存'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _toolsCard(BuildContext context) {
    final theme = Theme.of(context);
    return QilvMobileCard(
      padding: EdgeInsets.zero,
      radius: 22,
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 4,
          ),
          leading: const _SettingIcon(Icons.build_outlined),
          title: Text(
            '工具箱与备份',
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            '备份与恢复、重复曲目检查、歌单导出',
            style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
          ),
          trailing: const Icon(Icons.chevron_right_rounded, size: 20),
          onTap: widget.onOpenToolbox == null
              ? null
              : () => _openShellPage(widget.onOpenToolbox!),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: .3,
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _SettingIcon extends StatelessWidget {
  const _SettingIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 19, color: theme.colorScheme.primary),
    );
  }
}
