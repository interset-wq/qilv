import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/online_controller.dart';
import 'qr_login_dialog.dart';
import 'user_playlists_sheet.dart';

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

Future<void> showSourceSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const FractionallySizedBox(
      heightFactor: 0.9,
      child: SourceSettingsSheet(),
    ),
  );
}

class SourceSettingsSheet extends StatefulWidget {
  const SourceSettingsSheet({super.key});

  @override
  State<SourceSettingsSheet> createState() => _SourceSettingsSheetState();
}

class _SourceSettingsSheetState extends State<SourceSettingsSheet> {
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, AccountStatus> _accountStatuses = {};
  final Set<String> _checkingAccount = {};

  Future<void> _checkAccount(
    OnlineController online,
    MusicSource source,
  ) async {
    if (_checkingAccount.contains(source.id)) return;
    setState(() => _checkingAccount.add(source.id));
    try {
      final status = await online.accountStatus(source.id);
      if (!mounted) return;
      setState(() => _accountStatuses[source.id] = status);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _checkingAccount.remove(source.id));
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(
    OnlineController online,
    String sourceId,
  ) {
    return _controllers.putIfAbsent(
      sourceId,
      () => TextEditingController(text: online.cookieFor(sourceId)),
    );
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
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(online.error ?? '已关闭在线播放与下载')));
  }

  Future<void> _saveCookie(
    OnlineController online,
    String sourceId,
    String value,
  ) async {
    await online.saveCookie(sourceId, value);
    if (!mounted) return;
    final message = value.trim().isEmpty
        ? '已清除 $sourceId 的 Cookie'
        : '已保存 $sourceId 的 Cookie';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(online.error ?? message)));
  }

  @override
  Widget build(BuildContext context) {
    final online = context.watch<OnlineController>();
    final theme = Theme.of(context);
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text('在线与音源设置', style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: '刷新音源状态',
                  onPressed: online.loading ? null : online.refreshSources,
                  icon: const Icon(Icons.refresh_rounded),
                ),
                IconButton(
                  tooltip: '关闭设置',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          if (online.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: _ErrorBox(message: online.error!),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          online.online.enabled
                              ? Icons.verified_user_outlined
                              : Icons.lock_outline_rounded,
                          color: online.online.enabled
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            online.online.enabled ? '在线播放与下载已开启' : '在线播放与下载未开启',
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        if (online.online.enabled)
                          TextButton(
                            onPressed: () => _disableOnline(online),
                            child: const Text('关闭'),
                          )
                        else
                          FilledButton.tonal(
                            onPressed: () =>
                                showOnlineConsentDialog(context, online),
                            child: const Text('查看说明并开启'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      online.online.notice.trim().isNotEmpty
                          ? online.online.notice
                          : _fallbackNotice,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (online.online.acceptedAt.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        '同意时间：${online.online.acceptedAt}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              children: [
                if (online.loading && online.sources.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                for (final source in online.sources)
                  _sourceCard(context, online, source),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sourceCard(
    BuildContext context,
    OnlineController online,
    MusicSource source,
  ) {
    final theme = Theme.of(context);
    final capability = source.capabilities;
    final controller = _controllerFor(online, source.id);
    final requiresCookie = (capability?.login ?? '').contains('required');
    final hasCookie = online.cookieFor(source.id).isNotEmpty;
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(source.name, style: theme.textTheme.titleMedium),
                ),
                _statusChip(context, source.status),
              ],
            ),
            if (source.status.lastError.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '最近错误：${source.status.lastError}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            if (source.status.cooldownUntil.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '冷却至：${source.status.cooldownUntil}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.tertiary,
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (capability != null) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _capabilityChip(context, '搜索', capability.search),
                  _capabilityChip(context, '元数据', capability.metadata),
                  _capabilityChip(context, '播放', capability.stream),
                  _capabilityChip(context, '下载', capability.download),
                  _capabilityChip(context, '歌词', capability.lyrics),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '登录要求：${capability.loginLabel}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: requiresCookie && !hasCookie
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (requiresCookie && !hasCookie)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '此音源播放或下载前需要先在下方保存 Cookie。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              if (capability.authorization.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  capability.authorization,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (source.id == 'spotify') ...[
                const SizedBox(height: 8),
                Text(
                  'Spotify 配置：可在 Cookie/Token 字段粘贴 music-lib 支持的凭据字符串（如 client_id/client_secret/access_token/refresh_token/market 组合）；仅用于授权预览/元数据，保存在系统安全存储。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (source.id == 'apple') ...[
                const SizedBox(height: 8),
                Text(
                  'Apple Music 配置：可按需填写 storefront/media-user-token 相关 Cookie/Token；QILV 仅提供授权预览与元数据，不支持 DRM 绕过。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (capability.region.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '地区：${capability.region}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (capability.rateLimit.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '频率限制：${capability.rateLimit}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              for (final note in capability.notes)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '· $note',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (capability.qrLogin ||
                  capability.accountStatus ||
                  capability.userPlaylist) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (capability.qrLogin)
                      OutlinedButton.icon(
                        onPressed: () async {
                          await showQRLoginDialog(
                            context,
                            source.id,
                            sourceName: source.name,
                          );
                          if (mounted) {
                            controller.text = online.cookieFor(source.id);
                          }
                        },
                        icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                        label: const Text('扫码登录'),
                      ),
                    if (capability.accountStatus)
                      OutlinedButton.icon(
                        onPressed: _checkingAccount.contains(source.id)
                            ? null
                            : () => _checkAccount(online, source),
                        icon: _checkingAccount.contains(source.id)
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.verified_user_outlined,
                                size: 18,
                              ),
                        label: const Text('检测连接'),
                      ),
                    if (capability.userPlaylist)
                      OutlinedButton.icon(
                        onPressed: hasCookie
                            ? () => showUserPlaylistsSheet(
                                context,
                                source.id,
                                sourceName: source.name,
                              )
                            : null,
                        icon: const Icon(
                          Icons.library_music_outlined,
                          size: 18,
                        ),
                        label: const Text('我的歌单'),
                      ),
                  ],
                ),
                if (_accountStatuses[source.id] case final account?) ...[
                  const SizedBox(height: 8),
                  Text(
                    !account.hasCookie
                        ? '未填写 Cookie'
                        : !account.checked
                        ? '已填写 Cookie（该源不支持会员状态检测）'
                        : account.vip
                        ? '连接正常 · 会员账号'
                        : '连接正常 · 非会员账号',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: account.checked && account.vip
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ],
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    minLines: 1,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Cookie（按需填写）',
                      hintText: '仅保存在系统安全存储，不写入数据库',
                      isDense: true,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '保存 ${source.name} 的 Cookie',
                  onPressed: () =>
                      _saveCookie(online, source.id, controller.text),
                  icon: const Icon(Icons.save_outlined),
                ),
                IconButton(
                  tooltip: '清除 ${source.name} 的 Cookie',
                  onPressed: () {
                    controller.clear();
                    _saveCookie(online, source.id, '');
                  },
                  icon: const Icon(Icons.clear_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusChip(BuildContext context, SourceStatus status) {
    final theme = Theme.of(context);
    final color = switch (status.state) {
      'online' => theme.colorScheme.primary,
      'offline' => theme.colorScheme.error,
      'cooldown' => theme.colorScheme.tertiary,
      _ => theme.colorScheme.onSurfaceVariant,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        style: theme.textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }

  Widget _capabilityChip(BuildContext context, String label, bool enabled) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: enabled
            ? theme.colorScheme.secondaryContainer
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            enabled ? Icons.check_rounded : Icons.remove_rounded,
            size: 13,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 3),
          Text(label, style: theme.textTheme.labelSmall),
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(message),
    );
  }
}
