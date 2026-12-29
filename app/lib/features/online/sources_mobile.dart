import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../shared/mobile_ui.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';

/// Mobile source manager: provider cards with capability summaries and bottom
/// sheets for full details and credential editing.
class MobileSourcesView extends StatelessWidget {
  const MobileSourcesView({
    super.key,
    required this.online,
    required this.checking,
    required this.accountStatuses,
    required this.controllerFor,
    required this.onRefresh,
    required this.onEnable,
    required this.onDisable,
    required this.onSaveCredential,
    required this.onCheckAccount,
    required this.onQRLogin,
    required this.onUserPlaylists,
  });

  final OnlineController online;
  final Set<String> checking;
  final Map<String, AccountStatus> accountStatuses;
  final TextEditingController Function(String sourceId) controllerFor;
  final VoidCallback onRefresh;
  final VoidCallback onEnable;
  final VoidCallback onDisable;
  final Future<void> Function(String sourceId, String value) onSaveCredential;
  final Future<void> Function(MusicSource source) onCheckAccount;
  final Future<void> Function(MusicSource source) onQRLogin;
  final void Function(MusicSource source) onUserPlaylists;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 26),
      children: [
        QilvMobileSectionTitle(
          title: '在线音源',
          subtitle: '${online.sources.length} 个已接入来源',
          actionLabel: online.loading ? '刷新中' : '刷新',
          actionIcon: Icons.refresh_rounded,
          onAction: online.loading ? null : onRefresh,
        ),
        const SizedBox(height: 10),
        if (online.error != null) ...[
          QilvErrorBanner(message: online.error!, onRetry: online.load),
          const SizedBox(height: 10),
        ],
        _ConsentStatus(
          enabled: online.online.enabled,
          onEnable: onEnable,
          onDisable: onDisable,
        ),
        const SizedBox(height: 14),
        if (online.loading && online.sources.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: QilvLoadingView(label: '正在读取音源目录…'),
          )
        else
          for (final source in online.sources)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _MobileSourceCard(
                online: online,
                source: source,
                checking: checking,
                accountStatuses: accountStatuses,
                controllerFor: controllerFor,
                onSaveCredential: onSaveCredential,
                onCheckAccount: onCheckAccount,
                onQRLogin: onQRLogin,
                onUserPlaylists: onUserPlaylists,
              ),
            ),
        const SizedBox(height: 4),
        Text(
          'Cookie / Token 只保存在本机安全存储，不进入日志、备份或诊断信息。各音源的能力、登录与地区限制以运行时能力矩阵为准。',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 11,
            height: 1.5,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: .85),
          ),
        ),
      ],
    );
  }
}

class _ConsentStatus extends StatelessWidget {
  const _ConsentStatus({
    required this.enabled,
    required this.onEnable,
    required this.onDisable,
  });

  final bool enabled;
  final VoidCallback onEnable;
  final VoidCallback onDisable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: .62),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            enabled ? Icons.verified_user_outlined : Icons.lock_outline_rounded,
            size: 18,
            color: enabled
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              enabled ? '在线播放与下载已开启' : '在线播放与下载未开启',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          TextButton(
            onPressed: enabled ? onDisable : onEnable,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 32),
            ),
            child: Text(enabled ? '关闭' : '开启'),
          ),
        ],
      ),
    );
  }
}

class _MobileSourceCard extends StatelessWidget {
  const _MobileSourceCard({
    required this.online,
    required this.source,
    required this.checking,
    required this.accountStatuses,
    required this.controllerFor,
    required this.onSaveCredential,
    required this.onCheckAccount,
    required this.onQRLogin,
    required this.onUserPlaylists,
  });

  final OnlineController online;
  final MusicSource source;
  final Set<String> checking;
  final Map<String, AccountStatus> accountStatuses;
  final TextEditingController Function(String sourceId) controllerFor;
  final Future<void> Function(String sourceId, String value) onSaveCredential;
  final Future<void> Function(MusicSource source) onCheckAccount;
  final Future<void> Function(MusicSource source) onQRLogin;
  final void Function(MusicSource source) onUserPlaylists;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cap = source.capabilities;
    final hasCookie = online.cookieFor(source.id).isNotEmpty;
    final requiresCookie = (cap?.login ?? '').contains('required');
    final statusColor = switch (source.status.state) {
      'online' => theme.colorScheme.primary,
      'offline' => theme.colorScheme.error,
      'cooldown' => theme.colorScheme.tertiary,
      _ => theme.colorScheme.onSurfaceVariant,
    };
    final statusLabel = switch (source.status.state) {
      'online' => '可用',
      'offline' => '不可用',
      'cooldown' => '冷却中',
      _ => cap?.previewOnly == true ? '仅试听' : '未检测',
    };
    final capabilityLabels = <String>[
      if (cap?.search == true) '搜索',
      if (cap?.stream == true) '播放',
      if (cap?.download == true) '下载',
      if (cap?.lyrics == true) '歌词',
      if (cap?.parseLink == true) '解析链接',
      if (cap?.ranking == true) '榜单',
      if (cap?.playlist == true) '歌单',
      if (cap?.album == true) '专辑',
      if (cap?.recommended == true) '推荐',
      if (cap?.hotSongs == true) '热歌',
    ];
    final visibleLabels = capabilityLabels.take(6).toList();
    final moreCount = capabilityLabels.length - visibleLabels.length;
    return QilvMobileCard(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 8),
      radius: 22,
      onTap: () => showMobileSourceDetailSheet(
        context,
        online: online,
        source: source,
        checking: checking,
        accountStatuses: accountStatuses,
        controllerFor: controllerFor,
        onSaveCredential: onSaveCredential,
        onCheckAccount: onCheckAccount,
        onQRLogin: onQRLogin,
        onUserPlaylists: onUserPlaylists,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  source.name.trim().isEmpty
                      ? '音'
                      : source.name.trim().substring(0, 1),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      source.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${source.id} · ${cap?.loginLabel ?? '登录要求未知'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: .11),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  statusLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: statusColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final label in visibleLabels)
                _mobileCapabilityTag(context, label),
              if (moreCount > 0) _mobileCapabilityTag(context, '+$moreCount'),
            ],
          ),
          if (requiresCookie && !hasCookie) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    '播放或下载前需要先配置凭据',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (source.status.lastError.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              source.status.lastError,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  hasCookie ? '凭据已配置' : '未配置凭据',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: hasCookie
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => showMobileCredentialSheet(
                  context,
                  online: online,
                  source: source,
                  controller: controllerFor(source.id),
                  onSaveCredential: onSaveCredential,
                ),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                ),
                child: const Text('配置'),
              ),
              if (cap?.qrLogin == true)
                TextButton(
                  onPressed: () => onQRLogin(source),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                  ),
                  child: const Text('扫码登录'),
                ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: .7),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Widget _mobileCapabilityTag(BuildContext context, String label) {
  final theme = Theme.of(context);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: theme.colorScheme.secondaryContainer.withValues(alpha: .72),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Text(
      label,
      style: theme.textTheme.labelSmall?.copyWith(
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        color: theme.colorScheme.onSecondaryContainer,
      ),
    ),
  );
}

Future<void> showMobileCredentialSheet(
  BuildContext context, {
  required OnlineController online,
  required MusicSource source,
  required TextEditingController controller,
  required Future<void> Function(String sourceId, String value)
  onSaveCredential,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          0,
          18,
          18 + MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${source.name} 凭据',
              style: Theme.of(sheetContext).textTheme.titleLarge
                  ?.copyWith(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              '仅保存在本机安全存储，不写入数据库或日志。',
              style: Theme.of(sheetContext).textTheme.bodySmall
                  ?.copyWith(fontSize: 12),
            ),
            const SizedBox(height: 14),
            _credentialField(source, controller),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      controller.clear();
                      await onSaveCredential(source.id, '');
                    },
                    child: const Text('清除凭据'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      await onSaveCredential(source.id, controller.text);
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                    },
                    child: const Text('保存'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showMobileSourceDetailSheet(
  BuildContext context, {
  required OnlineController online,
  required MusicSource source,
  required Set<String> checking,
  required Map<String, AccountStatus> accountStatuses,
  required TextEditingController Function(String sourceId) controllerFor,
  required Future<void> Function(String sourceId, String value)
  onSaveCredential,
  required Future<void> Function(MusicSource source) onCheckAccount,
  required Future<void> Function(MusicSource source) onQRLogin,
  required void Function(MusicSource source) onUserPlaylists,
}) {
  final theme = Theme.of(context);
  final capability = source.capabilities;
  final controller = controllerFor(source.id);
  final requiresCookie = (capability?.login ?? '').contains('required');
  final hasCookie = online.cookieFor(source.id).isNotEmpty;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .76,
        minChildSize: .45,
        maxChildSize: .94,
        builder: (context, scrollController) => ListView(
          controller: scrollController,
          padding: EdgeInsets.fromLTRB(
            18,
            0,
            18,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    source.name.trim().isEmpty
                        ? '音'
                        : source.name.trim().substring(0, 1),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    source.name,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (capability != null) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _capabilityChips(context, capability),
              ),
              const SizedBox(height: 12),
              Text(
                '登录要求：${capability.loginLabel}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: requiresCookie && !hasCookie
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurface,
                ),
              ),
              if (requiresCookie && !hasCookie)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '此音源播放或下载前需要先保存凭据。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              if (capability.previewOnly) ...[
                const SizedBox(height: 10),
                QilvNoteCard(
                  padding: const EdgeInsets.all(11),
                  icon: Icons.info_outline_rounded,
                  child: Text(
                    '仅支持授权预览播放与元数据，不提供完整下载或 DRM 绕过。',
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                  ),
                ),
              ],
              for (final note in capability.notes)
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Text(
                    '· $note',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      height: 1.55,
                    ),
                  ),
                ),
              if (capability.region.isNotEmpty) ...[
                const SizedBox(height: 9),
                Text(
                  '地区：${capability.region}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    height: 1.5,
                  ),
                ),
              ],
              if (capability.authorization.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  capability.authorization,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    height: 1.5,
                  ),
                ),
              ],
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                if (capability?.qrLogin == true)
                  OutlinedButton.icon(
                    onPressed: () => onQRLogin(source),
                    icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                    label: const Text('扫码登录'),
                  ),
                if (capability?.accountStatus == true)
                  OutlinedButton.icon(
                    onPressed: checking.contains(source.id)
                        ? null
                        : () => onCheckAccount(source),
                    icon: checking.contains(source.id)
                        ? const SizedBox.square(
                            dimension: 13,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.verified_user_outlined, size: 16),
                    label: const Text('检测连接'),
                  ),
                if (capability?.userPlaylist == true)
                  OutlinedButton.icon(
                    onPressed: hasCookie ? () => onUserPlaylists(source) : null,
                    icon: const Icon(Icons.library_music_outlined, size: 16),
                    label: const Text('我的歌单'),
                  ),
              ],
            ),
            if (accountStatuses[source.id] case final account?) ...[
              const SizedBox(height: 9),
              Text(
                !account.hasCookie
                    ? '未填写凭据'
                    : !account.checked
                    ? '已填写凭据（该源不支持会员状态检测）'
                    : account.vip
                    ? '连接正常 · 会员账号'
                    : '连接正常 · 非会员账号',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  color: account.checked && account.vip
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: _credentialField(source, controller)),
                IconButton(
                  tooltip: '清除 ${source.name} 的凭据',
                  onPressed: () {
                    controller.clear();
                    onSaveCredential(source.id, '');
                  },
                  icon: const Icon(Icons.clear_rounded),
                ),
                IconButton(
                  tooltip: '保存 ${source.name} 的凭据',
                  onPressed: () => onSaveCredential(source.id, controller.text),
                  icon: const Icon(Icons.save_outlined),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _credentialField(MusicSource source, TextEditingController controller) {
  final label = switch (source.id) {
    'spotify' => 'Spotify 凭据（JSON 或 key=value）',
    'apple' => 'Apple Music 配置（token / storefront）',
    _ => 'Cookie（按需填写）',
  };
  final hint = switch (source.id) {
    'spotify' => '例如 {"client_id":"…","client_secret":"…","market":"CN"} 或 client_id=…; client_secret=…',
    'apple' => '例如 media-user-token=…; storefront=cn',
    _ => '仅保存在系统安全存储，不写入数据库',
  };
  return TextField(
    controller: controller,
    minLines: 1,
    maxLines: 3,
    style: const TextStyle(fontSize: 13),
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      isDense: true,
      hintMaxLines: 2,
    ),
  );
}

List<Widget> _capabilityChips(BuildContext context, SourceCapability cap) {
  final items = <(String, bool)>[
    ('搜索', cap.search),
    ('元数据', cap.metadata),
    ('播放', cap.stream),
    ('下载', cap.download),
    ('歌词', cap.lyrics),
    ('解析链接', cap.parseLink),
    ('专辑搜索', cap.searchAlbum),
    ('歌单搜索', cap.searchPlaylist),
    ('专辑', cap.album),
    ('歌单', cap.playlist),
    ('榜单', cap.ranking),
    ('热歌', cap.hotSongs),
    ('分类', cap.category),
    ('推荐', cap.recommended),
    ('我的歌单', cap.userPlaylist),
    ('扫码登录', cap.qrLogin),
    ('账号检测', cap.accountStatus),
  ];
  final labels = <String>[
    for (final (label, enabled) in items)
      if (enabled) label,
    if (cap.previewOnly) '仅预览播放',
  ];
  return [for (final label in labels) _mobileCapabilityTag(context, label)];
}
