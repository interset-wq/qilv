import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/project_info.dart';
import '../../core/update_checker.dart';
import '../../core/user_error.dart';
import 'legal_document_page.dart';
import 'settings_about_section.dart';
import 'settings_widgets.dart';

class SettingsAboutPage extends StatefulWidget {
  const SettingsAboutPage({
    super.key,
    this.openExternalUrl,
    this.updateChecker,
    this.versionLoader,
  });

  final Future<bool> Function(Uri uri)? openExternalUrl;
  final Future<UpdateCheckResult> Function(String currentVersion)?
  updateChecker;
  final Future<ProjectVersion> Function()? versionLoader;

  @override
  State<SettingsAboutPage> createState() => _SettingsAboutPageState();
}

class _SettingsAboutPageState extends State<SettingsAboutPage> {
  ProjectVersion _version = const ProjectVersion(version: '');
  bool _checkingUpdate = false;
  String _updateStatus = '';

  @override
  void initState() {
    super.initState();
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
      _toast(friendlyError(error));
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

  @override
  Widget build(BuildContext context) {
    return SettingsPageScaffold(
      title: '关于',
      children: [
        SettingsAboutSection(
          version: _version,
          updateStatus: _updateStatus,
          checkingUpdate: _checkingUpdate,
          onCheckUpdates: _checkUpdates,
          onOpenLink: _openLink,
          onOpenLicense: () =>
              _openLegalDocument(title: '开源许可证', assetPath: qilvLicenseAsset),
          onOpenDependencies: () => _openLegalDocument(
            title: '依赖许可证',
            assetPath: qilvThirdPartyNoticesAsset,
            showFlutterLicenses: true,
          ),
        ),
      ],
    );
  }
}
