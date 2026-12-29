import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../core/player_controller.dart';
import '../library/synced_lyrics.dart';
import 'online_dialogs.dart';
import '../shared/cover_art.dart';

Future<void> showRemoteTrackSheet(BuildContext context, RemoteTrack track) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => RemoteTrackSheet(track: track),
  );
}

class RemoteTrackSheet extends StatefulWidget {
  const RemoteTrackSheet({super.key, required this.track});

  final RemoteTrack track;

  @override
  State<RemoteTrackSheet> createState() => _RemoteTrackSheetState();
}

class _RemoteTrackSheetState extends State<RemoteTrackSheet> {
  static const _autoQuality = QualityOption(
    value: 'auto',
    label: '自动（音源默认）',
    format: '',
    bitrate: 0,
    vip: false,
  );

  List<QualityOption> _qualities = const [_autoQuality];
  String _quality = 'auto';
  bool _loadingQualities = false;
  String? _qualitiesError;
  bool _playingOnline = false;
  bool _downloading = false;
  bool _loadingLyrics = false;
  String? _actionError;
  String? _infoMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadQualities());
  }

  Future<void> _loadQualities() async {
    if (!mounted) return;
    final online = context.read<OnlineController>();
    if (!online.online.enabled) return;
    final capability = online.sourceById(widget.track.source)?.capabilities;
    if (capability == null || (!capability.stream && !capability.download)) {
      return;
    }
    setState(() {
      _loadingQualities = true;
      _qualitiesError = null;
    });
    try {
      final options = await online.fetchQualities(widget.track.source);
      if (!mounted) return;
      setState(() {
        _qualities = [
          _autoQuality,
          ...options.where((option) => option.value != 'auto'),
        ];
        if (!_qualities.any((option) => option.value == _quality)) {
          _quality = 'auto';
        }
      });
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() => _qualitiesError = exception.friendlyMessage);
      }
    } catch (exception) {
      if (mounted) setState(() => _qualitiesError = '$exception');
    } finally {
      if (mounted) setState(() => _loadingQualities = false);
    }
  }

  Future<void> _play(OnlineController online) async {
    setState(() {
      _playingOnline = true;
      _actionError = null;
      _infoMessage = null;
    });
    try {
      final player = context.read<PlayerController>();
      final stream = await online.resolveStream(widget.track, _quality);
      if (stream.url.trim().isEmpty) {
        throw const ApiException('音源未返回可用的播放地址。');
      }
      await player.playTrack(
        LocalTrack(
          path: stream.url,
          title: widget.track.name,
          artist: widget.track.artist,
          album: widget.track.album,
          format: stream.format.isEmpty
              ? (widget.track.ext.isEmpty ? 'mp3' : widget.track.ext)
              : stream.format,
          size: 0,
          duration: widget.track.duration,
          favorite: false,
          cover: widget.track.cover,
          remoteSource: widget.track.source,
          remoteId: widget.track.id,
          remoteQuality: _quality,
          remotePayload: widget.track.toJson(),
        ),
      );
      if (!mounted) return;
      setState(() {
        _infoMessage = '已在播放器中打开在线音频流（${stream.quality}）。';
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _actionError = exception.friendlyMessage);
    } catch (exception) {
      if (mounted) setState(() => _actionError = '播放失败：$exception');
    } finally {
      if (mounted) setState(() => _playingOnline = false);
    }
  }

  Future<void> _download(OnlineController online) async {
    setState(() {
      _downloading = true;
      _actionError = null;
      _infoMessage = null;
    });
    try {
      final job = await online.startDownload(widget.track, _quality);
      if (!mounted) return;
      final selected = _qualities.where((option) => option.value == _quality);
      final qualityLabel = selected.isEmpty
          ? _quality
          : selected.first.displayLabel;
      setState(() {
        _infoMessage = job.duplicate
            ? '已存在相同下载（按曲目/校验和去重），未重复保存文件。'
            : '已按「$qualityLabel」加入下载队列，可在工具箱的“在线下载”中查看进度。';
      });
    } on ApiException catch (exception) {
      if (mounted) setState(() => _actionError = exception.friendlyMessage);
    } catch (exception) {
      if (mounted) setState(() => _actionError = '创建下载失败：$exception');
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _showLyrics(OnlineController online) async {
    setState(() {
      _loadingLyrics = true;
      _actionError = null;
    });
    try {
      final lyrics = await online.fetchLyrics(widget.track);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('歌词 · ${widget.track.name}'),
          content: SizedBox(
            width: double.maxFinite,
            height: 360,
            child: Consumer<PlayerController>(
              builder: (context, player, _) {
                final isCurrent = player.current?.title == widget.track.name;
                return SyncedLyricsView(
                  rawLyrics: lyrics.trim().isEmpty ? '该音源暂未返回歌词。' : lyrics,
                  position: isCurrent ? player.position : Duration.zero,
                  padding: EdgeInsets.zero,
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
    } on ApiException catch (exception) {
      if (mounted) setState(() => _actionError = exception.friendlyMessage);
    } catch (exception) {
      if (mounted) setState(() => _actionError = '获取歌词失败：$exception');
    } finally {
      if (mounted) setState(() => _loadingLyrics = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final online = context.watch<OnlineController>();
    final theme = Theme.of(context);
    final track = widget.track;
    final source = online.sourceById(track.source);
    final capability = source?.capabilities;
    final enabled = online.online.enabled;
    final hasCookie = online.cookieFor(track.source).isNotEmpty;
    final requiresCookie =
        (capability?.login ?? '').contains('required') && !hasCookie;
    final canStream = capability?.stream == true;
    final canDownload = capability?.download == true;
    final canLyrics = capability?.lyrics == true;
    final previewOnly = capability?.previewOnly == true;
    final bitrate = (track.raw['bitrate'] as num?)?.toInt() ?? 0;
    final size = (track.raw['size'] as num?)?.toInt() ?? 0;
    final subtitle = [
      track.artist,
      track.album,
    ].where((value) => value.isNotEmpty).join(' · ');
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          22,
          6,
          22,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  QilvCoverArt(
                    seed: track.id.isNotEmpty ? track.id : track.name,
                    size: 76,
                    radius: 18,
                    coverUrl: track.cover,
                    source: track.source,
                    icon: Icons.album_rounded,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                track.name,
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                            if (track.isVip)
                              Container(
                                margin: const EdgeInsets.only(left: 8, top: 3),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.tertiaryContainer,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'VIP',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color:
                                        theme.colorScheme.onTertiaryContainer,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            subtitle,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _tag(context, '来源 ${source?.name ?? track.source}'),
                  if (track.duration > 0)
                    _tag(context, _durationLabel(track.duration)),
                  if (track.ext.isNotEmpty)
                    _tag(context, track.ext.toUpperCase()),
                  if (bitrate > 0) _tag(context, '$bitrate kbps'),
                  if (size > 0)
                    _tag(
                      context,
                      size >= 1024 * 1024
                          ? '${(size / (1024 * 1024)).toStringAsFixed(1)} MB'
                          : '${(size / 1024).toStringAsFixed(0)} KB',
                    ),
                  if (previewOnly) _tag(context, '仅试听片段'),
                  if (capability != null) _tag(context, capability.loginLabel),
                ],
              ),
              if (previewOnly) ...[
                const SizedBox(height: 10),
                _banner(
                  context,
                  '该音源在栖律中仅支持授权试听片段（约 30–90 秒），不提供完整音质下载或 DRM 绕过。',
                  theme.colorScheme.tertiaryContainer,
                  theme.colorScheme.onTertiaryContainer,
                ),
              ],
              if (requiresCookie) ...[
                const SizedBox(height: 10),
                Text(
                  '此音源播放或下载需要登录 Cookie，请在“在线与音源设置”中填写。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (!enabled) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.lock_outline_rounded, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '在线播放与下载未开启',
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '开启前需要阅读并同意在线使用说明；在线功能仅对你有权访问的内容可用。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonal(
                        onPressed: () async {
                          final ok = await showOnlineConsentDialog(
                            context,
                            online,
                          );
                          if (ok && mounted) await _loadQualities();
                        },
                        child: const Text('查看说明并开启'),
                      ),
                    ],
                  ),
                ),
              ] else if (capability == null ||
                  (!canStream && !canDownload && !canLyrics)) ...[
                Text(
                  '该音源暂不支持在线播放、下载或歌词。',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ] else ...[
                if (canStream || canDownload) ...[
                  Row(
                    children: [
                      Text('音质', style: theme.textTheme.labelLarge),
                      const SizedBox(width: 10),
                      if (_loadingQualities)
                        const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final option in _qualities)
                        ChoiceChip(
                          label: Text(option.displayLabel),
                          selected: _quality == option.value,
                          onSelected: (_) =>
                              setState(() => _quality = option.value),
                        ),
                    ],
                  ),
                  if (_qualitiesError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      '无法读取音质列表：$_qualitiesError（仍可尝试自动音质）',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                ],
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (canStream)
                      FilledButton.icon(
                        onPressed: _playingOnline || !enabled
                            ? null
                            : () => _play(online),
                        icon: _playingOnline
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.play_arrow_rounded),
                        label: Text(_playingOnline ? '正在解析…' : '在线播放'),
                      ),
                    if (canDownload)
                      FilledButton.tonalIcon(
                        onPressed: _downloading || !enabled
                            ? null
                            : () => _download(online),
                        icon: _downloading
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.download_rounded),
                        label: Text(_downloading ? '正在创建…' : '下载'),
                      ),
                    if (canLyrics)
                      OutlinedButton.icon(
                        onPressed: _loadingLyrics || !enabled
                            ? null
                            : () => _showLyrics(online),
                        icon: _loadingLyrics
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.lyrics_outlined),
                        label: const Text('歌词'),
                      ),
                  ],
                ),
              ],
              if (_infoMessage != null) ...[
                const SizedBox(height: 12),
                _banner(
                  context,
                  _infoMessage!,
                  theme.colorScheme.primaryContainer,
                  theme.colorScheme.onPrimaryContainer,
                ),
              ],
              if (_actionError != null) ...[
                const SizedBox(height: 12),
                _banner(
                  context,
                  _actionError!,
                  theme.colorScheme.errorContainer,
                  theme.colorScheme.onErrorContainer,
                ),
              ],
              if (capability != null &&
                  capability.authorization.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  capability.authorization,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _tag(BuildContext context, String label) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(label, style: theme.textTheme.labelSmall),
    );
  }

  Widget _banner(
    BuildContext context,
    String message,
    Color background,
    Color foreground,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(message, style: TextStyle(color: foreground)),
    );
  }

  String _durationLabel(int seconds) {
    final minutes = seconds ~/ 60;
    final rest = seconds % 60;
    return '$minutes:${rest.toString().padLeft(2, '0')}';
  }
}
