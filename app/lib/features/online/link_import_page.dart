import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../discover/discover_widgets.dart';
import '../discover/online_dialogs.dart';
import '../discover/remote_track_sheet.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'online_common.dart';
import 'rankings_page.dart';

class LinkImportPage extends StatefulWidget {
  const LinkImportPage({super.key});

  @override
  State<LinkImportPage> createState() => _LinkImportPageState();
}

class _LinkImportPageState extends State<LinkImportPage> {
  final _link = TextEditingController();
  ParsedSourceLink? _parsed;
  bool _parsing = false;
  String? _error;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _parse() async {
    final link = _link.text.trim();
    if (link.isEmpty || _parsing) return;
    final online = context.read<OnlineController>();
    if (!online.online.enabled) {
      setState(() => _error = '在线播放与下载尚未开启；请先阅读并同意在线使用说明，解析链接也需要开启在线功能。');
      return;
    }
    setState(() {
      _parsing = true;
      _error = null;
      _parsed = null;
    });
    try {
      final parsed = await online.parseSourceLink(link);
      if (!mounted) return;
      if (parsed.tracks.isEmpty && parsed.playlist == null) {
        setState(() => _error = '这个链接里没有找到可用的曲目。');
      } else {
        setState(() => _parsed = parsed);
      }
    } on ApiException catch (exception) {
      if (mounted) setState(() => _error = exception.friendlyMessage);
    } catch (exception) {
      if (mounted) setState(() => _error = '$exception');
    } finally {
      if (mounted) setState(() => _parsing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final online = context.watch<OnlineController>();
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 620;
    final horizontal = width > 900 ? 36.0 : (compact ? 16.0 : 24.0);
    final parsed = _parsed;
    final collection =
        parsed != null &&
        (parsed.playlist != null ||
            parsed.kind == 'playlist' ||
            parsed.kind == 'album' ||
            parsed.tracks.length > 1);
    final title = parsed == null
        ? ''
        : (parsed.playlist?.name.trim().isNotEmpty == true
              ? parsed.playlist!.name
              : parsed.tracks.length == 1
              ? parsed.tracks.first.name
              : parsed.kind == 'album'
              ? '解析到的专辑'
              : '解析到的歌单');
    return ListView(
      padding: EdgeInsets.fromLTRB(
        horizontal,
        compact ? 16 : 26,
        horizontal,
        24,
      ),
      children: [
        const QilvPageHeader(
          eyebrow: '从朋友分享的那首歌开始',
          title: '粘贴音乐链接',
          subtitle: '识别音源与内容类型，先展示解析结果；不会因此自动播放、下载或修改曲库。',
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 900;
            final panel = QilvPanel(
              padding: EdgeInsets.all(compact ? 14 : 20),
              radius: 17,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '解析分享链接',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '支持已接入音源的歌曲、专辑或歌单链接。播放权限与链接解析分别判断。',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(fontSize: 11, height: 1.55),
                  ),
                  const SizedBox(height: 13),
                  if (compact)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _linkField(context),
                        const SizedBox(height: 8),
                        _parseButton(),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Expanded(child: _linkField(context)),
                        const SizedBox(width: 8),
                        _parseButton(),
                      ],
                    ),
                  if (!online.online.enabled) ...[
                    const SizedBox(height: 12),
                    QilvNoteCard(
                      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                      icon: Icons.lock_outline_rounded,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '链接解析与在线播放需要先开启在线功能。',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(fontSize: 11.5),
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                showOnlineConsentDialog(context, online),
                            child: const Text('开启'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    QilvErrorBanner(message: _error!, onRetry: _parse),
                  ],
                  if (parsed != null) ...[
                    const SizedBox(height: 14),
                    if (collection)
                      RemoteCollectionHero(
                        title: title,
                        sourceId: parsed.source,
                        tracks: parsed.tracks,
                        playlist: parsed.playlist,
                        album: parsed.kind == 'album',
                        compact: compact,
                      )
                    else
                      _singleTrackCard(context, parsed.tracks.first),
                    if (collection && parsed.tracks.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      QilvPanel(
                        padding: EdgeInsets.zero,
                        radius: 15,
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(15, 12, 15, 9),
                              child: QilvSectionHeading(
                                title: '解析结果',
                                meta: '${parsed.tracks.length} 首',
                              ),
                            ),
                            const Divider(height: 1),
                            for (var i = 0; i < parsed.tracks.length; i++) ...[
                              if (i > 0) const Divider(height: 1),
                              RemoteTrackRow(
                                track: parsed.tracks[i],
                                onTap: () => showRemoteTrackSheet(
                                  context,
                                  parsed.tracks[i],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            );
            final aside = const _LinkAside();
            if (!wide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [panel, const SizedBox(height: 12), aside],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: panel),
                const SizedBox(width: 20),
                const SizedBox(width: 245, child: _LinkAside()),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        const SourceNotice(
          label: '解析说明',
          text: '链接解析只读取目录信息；可播放、下载与导入能力按当前音源与账号权限分别判断，不会静默切换音源或降级。',
        ),
      ],
    );
  }

  Widget _linkField(BuildContext context) {
    return TextField(
      controller: _link,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.go,
      onSubmitted: (_) => _parse(),
      decoration: const InputDecoration(
        hintText: '粘贴音乐分享链接，例如 https://music.163.com/#/playlist?id=…',
        prefixIcon: Icon(Icons.link_rounded, size: 19),
      ),
    );
  }

  Widget _parseButton() {
    return FilledButton.icon(
      onPressed: _parsing ? null : _parse,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 16),
      ),
      icon: _parsing
          ? const SizedBox.square(
              dimension: 15,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.link_rounded, size: 17),
      label: Text(_parsing ? '正在解析…' : '解析链接'),
    );
  }

  Widget _singleTrackCard(BuildContext context, RemoteTrack track) {
    return QilvPanel(
      padding: EdgeInsets.zero,
      radius: 15,
      child: Column(
        children: [
          RemoteTrackRow(
            track: track,
            onTap: () => showRemoteTrackSheet(context, track),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => playRemoteTracks(context, [track]),
                  icon: const Icon(Icons.play_arrow_rounded, size: 17),
                  label: const Text('播放'),
                ),
                OutlinedButton.icon(
                  onPressed: () => showRemoteTrackSheet(context, track),
                  icon: const Icon(Icons.tune_rounded, size: 16),
                  label: const Text('查看曲目操作'),
                ),
                OutlinedButton.icon(
                  onPressed: () => downloadRemoteTracks(context, [track]),
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text('下载'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkAside extends StatelessWidget {
  const _LinkAside();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: .58),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.shield_outlined,
            size: 20,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 11),
          Text(
            '导入由你确认',
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSecondaryContainer,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            '链接解析只读取目录信息。导入歌单不会自动把同名曲目视为同一录音；'
            '无效、过期或不支持的链接会说明原因。',
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              height: 1.7,
            ),
          ),
        ],
      ),
    );
  }
}
