import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../discover/online_dialogs.dart';
import '../discover/qr_login_dialog.dart';
import '../discover/user_playlists_sheet.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'source_widgets.dart';
import '../../core/user_error.dart';

class SourcesPage extends StatefulWidget {
  const SourcesPage({super.key});

  @override
  State<SourcesPage> createState() => _SourcesPageState();
}

class _SourcesPageState extends State<SourcesPage> {
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, AccountStatus> _accountStatuses = {};
  final Set<String> _checking = {};
  final Set<String> _controllerSources = {};

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(OnlineController online, String id) {
    if (_controllerSources.add(id)) {
      _controllers[id] = TextEditingController(text: online.cookieFor(id));
    }
    return _controllers.putIfAbsent(id, TextEditingController.new);
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _saveCredential(
    OnlineController online,
    String sourceId,
    String value,
  ) async {
    await online.saveCookie(sourceId, value);
    if (!mounted) return;
    _toast(
      online.error ??
          (value.trim().isEmpty ? '已清除 $sourceId 的凭据' : '已保存 $sourceId 的凭据'),
    );
  }

  Future<void> _checkAccount(
    OnlineController online,
    MusicSource source,
  ) async {
    if (_checking.contains(source.id)) return;
    setState(() => _checking.add(source.id));
    try {
      final status = await online.accountStatus(source.id);
      if (!mounted) return;
      setState(() => _accountStatuses[source.id] = status);
    } catch (exception) {
      _toast(friendlyError(exception));
    } finally {
      if (mounted) setState(() => _checking.remove(source.id));
    }
  }

  Future<void> _disableOnline(OnlineController online) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('关闭在线播放与下载？'),
        content: const Text('关闭后，在线播放、歌词获取和下载请求都会被本地核心拒绝；本地曲库不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await online.disableOnline();
    if (mounted) _toast(online.error ?? '已关闭在线播放与下载');
  }

  Future<void> _refresh(OnlineController online) async {
    await online.refreshSources();
    if (mounted) _toast(online.error ?? '音源状态已刷新');
  }

  List<Widget> _sourceCards(OnlineController online) {
    final ordered = online.orderedSources;
    return [
      for (var i = 0; i < ordered.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SourceAccountCard(
            online: online,
            source: ordered[i],
            enabled: online.isSourceEnabled(ordered[i].id),
            canMoveUp: i > 0,
            canMoveDown: i < ordered.length - 1,
            onMoveUp: () => online.moveSourcePriority(ordered[i].id, -1),
            onMoveDown: () => online.moveSourcePriority(ordered[i].id, 1),
            onEnabledChanged: (value) =>
                online.setSourceEnabled(ordered[i].id, value),
            onOpenDetails: () => showSourceDetailSheet(
              context,
              online: online,
              source: ordered[i],
              checking: _checking,
              accountStatuses: _accountStatuses,
              controllerFor: (sourceId) => _controllerFor(online, sourceId),
              onSaveCredential: (sourceId, value) =>
                  _saveCredential(online, sourceId, value),
              onCheckAccount: (source) => _checkAccount(online, source),
              onQRLogin: (source) async {
                await showQRLoginDialog(
                  context,
                  source.id,
                  sourceName: source.name,
                );
                if (mounted) {
                  _controllerFor(online, source.id).text = online.cookieFor(
                    source.id,
                  );
                }
              },
              onUserPlaylists: (source) => showUserPlaylistsSheet(
                context,
                source.id,
                sourceName: source.name,
              ),
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final online = context.watch<OnlineController>();
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 620;
    final ordered = online.orderedSources;
    final enabledCount = ordered
        .where((source) => online.isSourceEnabled(source.id))
        .length;
    final list = online.loading && ordered.isEmpty
        ? const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: QilvLoadingView(label: '正在读取音源目录…'),
          )
        : Column(children: _sourceCards(online));
    if (compact) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 26),
        children: [
          Row(
            children: [
              const Expanded(child: QilvPageTitle('音源与账号')),
              TextButton.icon(
                onPressed: online.loading ? null : () => _refresh(online),
                icon: online.loading
                    ? const SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 17),
                label: Text(online.loading ? '刷新中' : '刷新'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (online.error != null) ...[
            QilvErrorBanner(message: online.error!, onRetry: online.load),
            const SizedBox(height: 10),
          ],
          SourceOnlineStatusBar(
            enabled: online.online.enabled,
            onEnable: () => showOnlineConsentDialog(context, online),
            onDisable: () => _disableOnline(online),
          ),
          const SizedBox(height: 14),
          QilvSectionHeading(
            title: '在线音源',
            meta: '$enabledCount / ${ordered.length} 已启用 · 按优先级排序',
          ),
          const SizedBox(height: 10),
          list,
        ],
      );
    }
    final horizontal = width > 900 ? 36.0 : 24.0;
    return ListView(
      padding: EdgeInsets.fromLTRB(horizontal, 26, horizontal, 24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                QilvPageHeader(
                  title: '音源与账号',
                  trailing: OutlinedButton.icon(
                    onPressed: online.loading ? null : () => _refresh(online),
                    icon: online.loading
                        ? const SizedBox.square(
                            dimension: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 17),
                    label: const Text('刷新'),
                  ),
                ),
                const SizedBox(height: 14),
                if (online.error != null) ...[
                  QilvErrorBanner(message: online.error!, onRetry: online.load),
                  const SizedBox(height: 12),
                ],
                SourceOnlineStatusBar(
                  enabled: online.online.enabled,
                  onEnable: () => showOnlineConsentDialog(context, online),
                  onDisable: () => _disableOnline(online),
                ),
                const SizedBox(height: 16),
                QilvSectionHeading(
                  title: '在线音源',
                  meta: '$enabledCount / ${ordered.length} 已启用 · 按优先级排序',
                ),
                const SizedBox(height: 10),
                list,
              ],
            ),
          ),
        ),
      ],
    );
  }
}
