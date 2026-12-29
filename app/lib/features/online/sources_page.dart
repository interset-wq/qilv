import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../discover/online_dialogs.dart';
import '../discover/qr_login_dialog.dart';
import '../discover/user_playlists_sheet.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'rankings_page.dart';
import 'sources_mobile.dart';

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
      _toast('$exception');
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

  @override
  Widget build(BuildContext context) {
    final online = context.watch<OnlineController>();
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 620;
    if (compact) {
      return MobileSourcesView(
        online: online,
        checking: _checking,
        accountStatuses: _accountStatuses,
        controllerFor: (sourceId) => _controllerFor(online, sourceId),
        onRefresh: () => _refresh(online),
        onEnable: () => showOnlineConsentDialog(context, online),
        onDisable: () => _disableOnline(online),
        onSaveCredential: (sourceId, value) =>
            _saveCredential(online, sourceId, value),
        onCheckAccount: (source) => _checkAccount(online, source),
        onQRLogin: (source) async {
          await showQRLoginDialog(context, source.id, sourceName: source.name);
          if (mounted) {
            _controllerFor(online, source.id).text = online.cookieFor(
              source.id,
            );
          }
        },
        onUserPlaylists: (source) =>
            showUserPlaylistsSheet(context, source.id, sourceName: source.name),
      );
    }
    final horizontal = width > 900 ? 36.0 : 24.0;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        horizontal,
        compact ? 16 : 26,
        horizontal,
        24,
      ),
      children: [
        QilvPageHeader(
          eyebrow: '能力、登录与限制都摆在明面上',
          title: '音源与账号',
          subtitle: '各音源的搜索、播放、音质和登录要求不同。未登录时仍可使用其支持的目录功能。',
          trailing: OutlinedButton.icon(
            onPressed: online.loading ? null : () => _refresh(online),
            icon: online.loading
                ? const SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded, size: 17),
            label: const Text('刷新状态'),
          ),
        ),
        const SizedBox(height: 14),
        if (online.error != null) ...[
          QilvErrorBanner(message: online.error!, onRetry: online.load),
          const SizedBox(height: 12),
        ],
        _consentCard(context, online),
        const SizedBox(height: 14),
        if (online.loading && online.sources.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: QilvLoadingView(label: '正在读取音源目录…'),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final twoColumns = constraints.maxWidth >= 720;
              final cardWidth = twoColumns
                  ? (constraints.maxWidth - 11) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 11,
                runSpacing: 11,
                children: [
                  for (final source in online.sources)
                    SizedBox(
                      width: cardWidth,
                      child: _sourceCard(context, online, source),
                    ),
                ],
              );
            },
          ),
        const SizedBox(height: 14),
        const SourceNotice(
          label: '在线使用说明',
          text:
              '在线播放、歌词获取与下载需先阅读并同意在线使用说明。Cookie / Token 只交给本机安全存储，不进入日志、备份或界面诊断；'
              '各音源的具体能力、登录要求与地区限制均以运行时能力矩阵为准。',
        ),
      ],
    );
  }

  Widget _consentCard(BuildContext context, OnlineController online) {
    final theme = Theme.of(context);
    final enabled = online.online.enabled;
    final notice = online.online.notice.trim().isNotEmpty
        ? online.online.notice
        : '在线搜索使用 music-lib 与第三方音源接口。请仅播放和下载你有权访问的内容，并遵守音源服务条款与当地法律。';
    return QilvPanel(
      padding: const EdgeInsets.all(15),
      radius: 15,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                enabled
                    ? Icons.verified_user_outlined
                    : Icons.lock_outline_rounded,
                size: 20,
                color: enabled
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  enabled ? '在线播放与下载已开启' : '在线播放与下载未开启',
                  style: theme.textTheme.titleSmall?.copyWith(fontSize: 13),
                ),
              ),
              if (enabled)
                TextButton(
                  onPressed: () => _disableOnline(online),
                  child: const Text('关闭'),
                )
              else
                FilledButton.tonal(
                  onPressed: () => showOnlineConsentDialog(context, online),
                  child: const Text('查看说明并开启'),
                ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            notice,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              height: 1.55,
            ),
          ),
          if (online.online.acceptedAt.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '同意时间：${online.online.acceptedAt}',
              style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
            ),
          ],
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
    final status = source.status;
    return QilvPanel(
      padding: const EdgeInsets.all(14),
      radius: 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  source.name.trim().isEmpty
                      ? '音'
                      : source.name.trim().substring(0, 1),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      source.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(fontSize: 12),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${source.id} · ${status.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 9.5,
                      ),
                    ),
                  ],
                ),
              ),
              _statusText(context, source),
            ],
          ),
          if (status.lastError.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '最近错误：${status.lastError}',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                color: theme.colorScheme.error,
              ),
            ),
          ],
          if (status.cooldownUntil.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              '冷却至：${status.cooldownUntil}',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                color: theme.colorScheme.tertiary,
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (capability != null) ...[
            Wrap(
              spacing: 5,
              runSpacing: 5,
              children: _capabilityChips(context, capability),
            ),
            const SizedBox(height: 9),
            Text(
              '登录要求：${capability.loginLabel}',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: requiresCookie && !hasCookie
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurface,
              ),
            ),
            if (requiresCookie && !hasCookie)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  '此音源播放或下载前需要先保存凭据。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            if (capability.previewOnly) ...[
              const SizedBox(height: 7),
              QilvNoteCard(
                padding: const EdgeInsets.all(9),
                icon: Icons.info_outline_rounded,
                child: Text(
                  '仅支持授权预览播放与元数据，不提供完整下载或 DRM 绕过。',
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 10.5),
                ),
              ),
            ],
            for (final note in capability.notes)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(
                  '· $note',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    height: 1.45,
                  ),
                ),
              ),
            if (capability.region.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                '地区：${capability.region}',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
              ),
            ],
            if (capability.authorization.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                capability.authorization,
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
              ),
            ],
            if (capability.qrLogin ||
                capability.accountStatus ||
                capability.userPlaylist) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 7,
                runSpacing: 7,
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
                      icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                      label: const Text('扫码登录'),
                    ),
                  if (capability.accountStatus)
                    OutlinedButton.icon(
                      onPressed: _checking.contains(source.id)
                          ? null
                          : () => _checkAccount(online, source),
                      icon: _checking.contains(source.id)
                          ? const SizedBox.square(
                              dimension: 13,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.verified_user_outlined, size: 16),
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
                      icon: const Icon(Icons.library_music_outlined, size: 16),
                      label: const Text('我的歌单'),
                    ),
                ],
              ),
              if (_accountStatuses[source.id] case final account?) ...[
                const SizedBox(height: 7),
                Text(
                  !account.hasCookie
                      ? '未填写凭据'
                      : !account.checked
                      ? '已填写凭据（该源不支持会员状态检测）'
                      : account.vip
                      ? '连接正常 · 会员账号'
                      : '连接正常 · 非会员账号',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    color: account.checked && account.vip
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ],
          const SizedBox(height: 11),
          _credentialField(context, online, source, controller),
        ],
      ),
    );
  }

  Widget _credentialField(
    BuildContext context,
    OnlineController online,
    MusicSource source,
    TextEditingController controller,
  ) {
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            minLines: 1,
            maxLines: 3,
            style: const TextStyle(fontSize: 12),
            decoration: InputDecoration(
              labelText: label,
              hintText: hint,
              isDense: true,
              hintMaxLines: 2,
            ),
          ),
        ),
        IconButton(
          tooltip: '保存 ${source.name} 的凭据',
          onPressed: () => _saveCredential(online, source.id, controller.text),
          icon: const Icon(Icons.save_outlined, size: 19),
        ),
        IconButton(
          tooltip: '清除 ${source.name} 的凭据',
          onPressed: () {
            controller.clear();
            _saveCredential(online, source.id, '');
          },
          icon: const Icon(Icons.clear_rounded, size: 19),
        ),
      ],
    );
  }

  Widget _statusText(BuildContext context, MusicSource source) {
    final theme = Theme.of(context);
    final color = switch (source.status.state) {
      'online' => theme.colorScheme.primary,
      'offline' => theme.colorScheme.error,
      'cooldown' => theme.colorScheme.tertiary,
      _ => theme.colorScheme.onSurfaceVariant,
    };
    final label = switch (source.status.state) {
      'online' => '可用',
      'offline' => '不可用',
      'cooldown' => '冷却中',
      _ => source.capabilities?.previewOnly == true ? '仅试听' : '可搜索',
    };
    return Text(
      label,
      style: theme.textTheme.labelSmall?.copyWith(
        fontSize: 10,
        color: color,
        fontWeight: FontWeight.w600,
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
    return [
      for (final (label, enabled) in items)
        if (enabled) _capabilityChip(context, label, true),
      if (cap.previewOnly) _capabilityChip(context, '仅预览播放', true),
    ];
  }

  Widget _capabilityChip(BuildContext context, String label, bool enabled) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: enabled
            ? theme.colorScheme.secondaryContainer
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 9.5,
          color: enabled
              ? theme.colorScheme.onSecondaryContainer
              : theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
