import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../core/user_error.dart';
import '../shared/mobile_ui.dart';
import '../shared/qilv_layout.dart';
import '../shared/source_logo.dart';

/// Compact online-mode status bar shared by desktop and mobile source pages.
class SourceOnlineStatusBar extends StatelessWidget {
  const SourceOnlineStatusBar({
    super.key,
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

/// Up/down priority controls shared by source cards.
class SourcePriorityControls extends StatelessWidget {
  const SourcePriorityControls({
    super.key,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
  });

  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _button(
          Icons.keyboard_arrow_up_rounded,
          '提高优先级',
          canMoveUp ? onMoveUp : null,
        ),
        _button(
          Icons.keyboard_arrow_down_rounded,
          '降低优先级',
          canMoveDown ? onMoveDown : null,
        ),
      ],
    );
  }

  Widget _button(IconData icon, String tooltip, VoidCallback? onPressed) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 19),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 30, height: 32),
    );
  }
}

/// Concise source summary card shared across source management layouts.
class SourceAccountCard extends StatelessWidget {
  const SourceAccountCard({
    super.key,
    required this.online,
    required this.source,
    required this.enabled,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onEnabledChanged,
    required this.onOpenDetails,
  });

  final OnlineController online;
  final MusicSource source;
  final bool enabled;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final ValueChanged<bool> onEnabledChanged;
  final VoidCallback onOpenDetails;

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
    final statusLabel = !enabled
        ? '已停用'
        : switch (source.status.state) {
            'online' => '可用',
            'offline' => '不可用',
            'cooldown' => '冷却中',
            _ => cap?.previewOnly == true ? '仅试听' : '未检测',
          };
    final capabilityLabels = sourceCapabilityLabels(cap);
    final visibleLabels = capabilityLabels.take(6).toList();
    final moreCount = capabilityLabels.length - visibleLabels.length;
    return QilvMobileCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 10),
      radius: 20,
      onTap: onOpenDetails,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: enabled
                      ? theme.colorScheme.primaryContainer
                      : theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: QilvSourceLogo(
                  source: source.id,
                  size: 23,
                  color: enabled
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 10),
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
                        color: enabled
                            ? theme.colorScheme.onSurface
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: enabled
                            ? statusColor
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              SourcePriorityControls(
                canMoveUp: canMoveUp,
                canMoveDown: canMoveDown,
                onMoveUp: onMoveUp,
                onMoveDown: onMoveDown,
              ),
              Switch.adaptive(value: enabled, onChanged: onEnabledChanged),
            ],
          ),
          if (enabled) ...[
            if (visibleLabels.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final label in visibleLabels)
                    _CapabilityTag(label: label),
                  if (moreCount > 0) _CapabilityTag(label: '+$moreCount'),
                ],
              ),
            ],
            if (requiresCookie && !hasCookie) ...[
              const SizedBox(height: 7),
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
                      '需要配置凭据',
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
              const SizedBox(height: 5),
              Text(
                friendlyError(
                  source.status.lastError,
                  fallback: '音源暂时不可用，请稍后重试。',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Row(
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
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: .7,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CapabilityTag extends StatelessWidget {
  const _CapabilityTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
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
}

List<String> sourceCapabilityLabels(SourceCapability? cap) {
  if (cap == null) return const [];
  return [
    if (cap.search) '搜索',
    if (cap.stream) '播放',
    if (cap.download) '下载',
    if (cap.lyrics) '歌词',
    if (cap.parseLink) '解析链接',
    if (cap.ranking) '榜单',
    if (cap.playlist) '歌单',
    if (cap.album) '专辑',
    if (cap.recommended) '推荐',
    if (cap.hotSongs) '热歌',
    if (cap.category) '分类',
    if (cap.userPlaylist) '我的歌单',
    if (cap.qrLogin) '扫码登录',
    if (cap.accountStatus) '账号检测',
    if (cap.previewOnly) '仅试听',
  ];
}

Future<void> showSourceDetailSheet(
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
  final labels = sourceCapabilityLabels(capability);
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
                  child: QilvSourceLogo(
                    source: source.id,
                    size: 22,
                    color: theme.colorScheme.primary,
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
              if (labels.isNotEmpty) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final label in labels) _CapabilityTag(label: label),
                  ],
                ),
                const SizedBox(height: 12),
              ],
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
                    '需要先保存凭据才能播放或下载。',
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
            TextField(
              controller: controller,
              minLines: 1,
              maxLines: 3,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                labelText: _credentialLabel(source),
                hintText: _credentialHint(source),
                isDense: true,
                hintMaxLines: 2,
              ),
            ),
            const SizedBox(height: 8),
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
                    onPressed: () =>
                        onSaveCredential(source.id, controller.text),
                    child: const Text('保存凭据'),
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

String _credentialLabel(MusicSource source) => switch (source.id) {
  'spotify' => 'Spotify 凭据',
  'apple' => 'Apple Music 配置',
  _ => 'Cookie',
};

String _credentialHint(MusicSource source) => switch (source.id) {
  'spotify' =>
    '{"client_id":"…","client_secret":"…","market":"CN"} 或 key=value',
  'apple' => 'media-user-token=…; storefront=cn',
  _ => '仅保存在本机安全存储',
};
