import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../core/playback_source.dart';
import '../../core/player_controller.dart';
import '../shared/source_logo.dart';

/// Opens the source and audio quality switcher from the now-playing header.
Future<void> showPlayerSourceSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => const PlayerSourceSheet(),
  );
}

/// Tappable source + bitrate pill shown at the top of the now-playing view.
class PlaybackSourcePill extends StatelessWidget {
  const PlaybackSourcePill({
    super.key,
    required this.player,
    required this.track,
  });

  final PlayerController player;
  final LocalTrack track;

  @override
  Widget build(BuildContext context) {
    final online = context.watch<OnlineController>();
    final sourceId = trackSourceKey(track);
    final sourceName = track.isRemote
        ? (online.sourceById(track.remoteSource)?.name ??
              (track.remoteSource.isEmpty ? '在线音源' : track.remoteSource))
        : '本地';
    final quality = playbackQualityBadge(
      track,
      resolvedFormat: player.resolvedFormat,
      resolvedQuality: player.resolvedQuality,
      qualities: online.cachedQualities(sourceId),
    );
    final summary = quality.isEmpty ? sourceName : '$sourceName · $quality';
    final maxWidth = (MediaQuery.sizeOf(context).width - 144).clamp(
      150.0,
      420.0,
    );
    return Tooltip(
      message: '音源与音质：$summary（点击切换）',
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: InkWell(
          onTap: () => showPlayerSourceSheet(context),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: .14)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                QilvSourceLogo(
                  source: sourceId,
                  size: 15,
                  color: Colors.white.withValues(alpha: .88),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    sourceName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .9),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (quality.isNotEmpty) ...[
                  Container(
                    width: 1,
                    height: 12,
                    margin: const EdgeInsets.symmetric(horizontal: 7),
                    color: Colors.white.withValues(alpha: .22),
                  ),
                  Flexible(
                    child: Text(
                      quality,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF7CD5C2),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 4),
                Icon(
                  Icons.unfold_more_rounded,
                  size: 14,
                  color: Colors.white.withValues(alpha: .52),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PlayerSourceSheet extends StatefulWidget {
  const PlayerSourceSheet({super.key});

  @override
  State<PlayerSourceSheet> createState() => _PlayerSourceSheetState();
}

class _PlayerSourceSheetState extends State<PlayerSourceSheet> {
  static const _autoQuality = QualityOption(
    value: 'auto',
    label: '自动（音源默认）',
    format: '',
    bitrate: 0,
    vip: false,
  );

  List<QualityOption> _qualities = const [_autoQuality];
  String? _loadedSource;
  bool _loadingQualities = false;
  String? _qualitiesError;
  String? _switchingSource;
  String? _applyingQuality;
  String? _actionError;

  void _scheduleQualities() {
    final track = context.read<PlayerController>().current;
    final online = context.read<OnlineController>();
    if (track == null ||
        !track.isRemote ||
        !online.online.enabled ||
        _loadingQualities ||
        _loadedSource == track.remoteSource) {
      return;
    }
    final sourceId = track.remoteSource;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadQualities(sourceId);
    });
  }

  Future<void> _loadQualities(String sourceId) async {
    if (!mounted) return;
    setState(() {
      _loadedSource = sourceId;
      _loadingQualities = true;
      _qualitiesError = null;
      _qualities = const [_autoQuality];
    });
    try {
      final options = await context.read<OnlineController>().fetchQualities(
        sourceId,
      );
      if (!mounted) return;
      setState(() {
        _qualities = [
          _autoQuality,
          ...options.where((option) => option.value != 'auto'),
        ];
      });
    } on ApiException catch (exception) {
      if (mounted) {
        setState(() => _qualitiesError = exception.friendlyMessage);
      }
    } catch (exception) {
      if (mounted) setState(() => _qualitiesError = friendlyError(exception));
    } finally {
      if (mounted) setState(() => _loadingQualities = false);
    }
  }

  Future<void> _applyQuality(QualityOption option) async {
    final player = context.read<PlayerController>();
    final online = context.read<OnlineController>();
    final track = player.current;
    if (track == null || !track.isRemote) return;
    final selected = track.remoteQuality.trim().isEmpty
        ? 'auto'
        : track.remoteQuality.trim();
    if (selected == option.value || _applyingQuality != null) return;
    setState(() {
      _applyingQuality = option.value;
      _actionError = null;
    });
    final failure = await player.changeRemoteQuality(option.value);
    if (!mounted) return;
    if (failure != null) {
      final message = '切换音质失败：$failure';
      setState(() {
        _applyingQuality = null;
        _actionError = message;
      });
      _showToast(message);
      return;
    }
    final now = player.current;
    final badge = now == null
        ? ''
        : playbackQualityBadge(
            now,
            resolvedFormat: player.resolvedFormat,
            resolvedQuality: player.resolvedQuality,
            qualities: online.cachedQualities(now.remoteSource),
          );
    final label = badge.isEmpty ? option.displayLabel : badge;
    _showToast('已切换音质：$label');
    Navigator.of(context).maybePop();
  }

  Future<void> _switchToSource(MusicSource source) async {
    final player = context.read<PlayerController>();
    final online = context.read<OnlineController>();
    final track = player.current;
    if (track == null || _switchingSource != null || _applyingQuality != null) {
      return;
    }
    final currentSource = trackSourceKey(track);
    if (currentSource == source.id) return;
    setState(() {
      _switchingSource = source.id;
      _actionError = null;
    });
    String? failure;
    try {
      final query = [
        track.title,
        track.artist,
      ].where((part) => part.trim().isNotEmpty).join(' ').trim();
      final candidates = await online.searchTracksOnSource(source.id, query);
      if (!mounted) return;
      final match = bestSourceMatch(
        candidates,
        title: track.title,
        artist: track.artist,
        duration: track.duration,
        sourceId: source.id,
      );
      if (match == null) {
        failure = '${source.name} 里没有找到匹配的歌曲';
      } else {
        final replacement = LocalTrack(
          path: '',
          title: match.name,
          artist: match.artist,
          album: match.album,
          format: match.ext,
          size: 0,
          duration: match.duration,
          favorite: false,
          cover: match.cover,
          remoteSource: match.source,
          remoteId: match.id,
          remoteQuality: 'auto',
          remotePayload: match.toJson(),
        );
        final error = await player.replaceCurrent(replacement);
        if (!mounted) return;
        if (error != null) {
          failure = '切换到 ${source.name} 失败：$error';
        } else {
          final now = player.current;
          final badge = now == null
              ? ''
              : playbackQualityBadge(
                  now,
                  resolvedFormat: player.resolvedFormat,
                  resolvedQuality: player.resolvedQuality,
                );
          _showToast('已切换到 ${source.name}${badge.isEmpty ? '' : ' · $badge'}');
        }
      }
    } on ApiException catch (exception) {
      failure = '搜索 ${source.name} 失败：${exception.friendlyMessage}';
    } catch (exception) {
      failure = '切换到 ${source.name} 失败：${friendlyError(exception)}';
    }
    if (!mounted) return;
    setState(() {
      _switchingSource = null;
      _actionError = failure;
    });
    if (failure == null) {
      Navigator.of(context).maybePop();
    } else {
      _showToast(failure);
    }
  }

  void _showToast(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    _scheduleQualities();
    final player = context.watch<PlayerController>();
    final online = context.watch<OnlineController>();
    final theme = Theme.of(context);
    final track = player.current;
    if (track == null) return const SizedBox.shrink();
    final sourceId = trackSourceKey(track);
    final source = track.isRemote
        ? online.sourceById(track.remoteSource)
        : null;
    final sourceName = track.isRemote
        ? (source?.name ??
              (track.remoteSource.isEmpty ? '在线音源' : track.remoteSource))
        : '本地';
    final capability = source?.capabilities;
    final previewOnly = capability?.previewOnly == true;
    final qualities = online.cachedQualities(track.remoteSource);
    final format = trackPlaybackFormat(
      track,
      resolvedFormat: player.resolvedFormat,
      qualities: qualities,
    );
    final bitrate = trackBitrateKbps(track, qualities: qualities);
    final detail = playbackQualityDetail(
      track,
      resolvedFormat: player.resolvedFormat,
      resolvedQuality: player.resolvedQuality,
      qualities: qualities,
    );
    final rawSize = (track.remotePayload?['size'] as num?)?.toInt() ?? 0;
    final size = track.isRemote ? rawSize : track.size;
    final switching = _switchingSource != null || _applyingQuality != null;
    final onlineSources = online.activeSources
        .where(
          (item) =>
              item.supportsSearchKind(SearchKind.song) &&
              (item.capabilities?.stream ?? false),
        )
        .toList();
    final selectedQuality = track.remoteQuality.trim().isEmpty
        ? 'auto'
        : track.remoteQuality.trim();

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          2,
          20,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '音源与音质',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            Text(
              [
                track.title,
                track.artist,
              ].where((part) => part.trim().isNotEmpty).join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_actionError != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _actionError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: .62,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      QilvSourceLogo(
                        source: sourceId,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '当前来源 $sourceName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (track.isRemote)
                        Text(
                          previewOnly ? '仅试听' : '在线播放',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: previewOnly
                                ? theme.colorScheme.tertiary
                                : theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    detail.isEmpty ? '未知音质' : detail,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (format.isNotEmpty ||
                      bitrate > 0 ||
                      size > 0 ||
                      track.duration > 0) ...[
                    const SizedBox(height: 9),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        if (format.isNotEmpty)
                          _InfoPill(
                            icon: Icons.audio_file_rounded,
                            label: format.toUpperCase(),
                          ),
                        if (bitrate > 0)
                          _InfoPill(
                            icon: Icons.speed_rounded,
                            label: '$bitrate kbps',
                            tone: theme.colorScheme.primary,
                          ),
                        if (isLosslessFormat(format))
                          const _InfoPill(
                            icon: Icons.high_quality_rounded,
                            label: '无损',
                          ),
                        if (size > 0)
                          _InfoPill(
                            icon: Icons.sd_storage_outlined,
                            label: _formatBytes(size),
                          ),
                        if (track.duration > 0)
                          _InfoPill(
                            icon: Icons.schedule_rounded,
                            label: _durationLabel(track.duration),
                          ),
                      ],
                    ),
                  ],
                  if (previewOnly) ...[
                    const SizedBox(height: 10),
                    Text(
                      '该音源仅提供授权试听片段（约 30–90 秒），不提供完整音质下载或 DRM 绕过。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            _SectionLabel(label: '切换音源', trailing: '当前 $sourceName'),
            const SizedBox(height: 9),
            if (!online.online.enabled) ...[
              _NoticeCard(
                icon: Icons.lock_outline_rounded,
                text: '在线播放与下载未开启。开启后可在播放页直接切换音源与音质。',
              ),
            ] else if (onlineSources.isEmpty) ...[
              Text(
                '暂无可用于切换的在线音源。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ] else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in onlineSources)
                    _SourceChip(
                      source: item,
                      selected: item.id == sourceId,
                      busy: _switchingSource == item.id,
                      onTap: switching || item.id == sourceId
                          ? null
                          : () => _switchToSource(item),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                track.isRemote
                    ? '同名歌曲在不同音源可能是不同版本、码率和格式；切换后会保留当前队列与播放进度，实际音质以播放结果为准。'
                    : '将从在线音源中匹配同名歌曲，并用它替换当前本地曲目；切换后保留播放进度，可随时再切回在线音源内的其他版本。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
            ],
            const SizedBox(height: 18),
            _SectionLabel(
              label: '音质',
              trailing: track.isRemote ? sourceName : '本地文件',
            ),
            const SizedBox(height: 9),
            if (!track.isRemote) ...[
              _NoticeCard(
                icon: Icons.library_music_rounded,
                text: bitrate > 0
                    ? '本地文件直接播放，当前约 $bitrate kbps；音质由文件本身决定。切换到在线音源后可按该音源选择音质档位。'
                    : '本地文件直接播放，音质由文件本身决定。切换到在线音源后可按该音源选择音质档位。',
              ),
            ] else if (!online.online.enabled) ...[
              _NoticeCard(
                icon: Icons.lock_outline_rounded,
                text: '开启在线播放与下载后，可按当前账号权益切换音质档位。',
              ),
            ] else ...[
              if (_loadingQualities)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      const SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '正在读取 $sourceName 可用音质…',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in _qualities)
                    ChoiceChip(
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_applyingQuality == option.value) ...[
                            const SizedBox.square(
                              dimension: 12,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Text(option.displayLabel),
                        ],
                      ),
                      selected: selectedQuality == option.value,
                      onSelected: switching
                          ? null
                          : (_) => _applyQuality(option),
                    ),
                ],
              ),
              if (_qualitiesError != null) ...[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        '无法读取音质列表：$_qualitiesError（仍可使用自动音质或切换音源）',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _loadedSource = null;
                        _qualitiesError = null;
                      }),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ],
              if (!_loadingQualities &&
                  _qualitiesError == null &&
                  _qualities.length <= 1) ...[
                const SizedBox(height: 8),
                Text(
                  '该音源未返回可选音质档位，将使用音源默认音质。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                '切换音质会从当前位置重新解析播放流，并保留暂停或播放状态；无损、Hi-Res、母带等档位需要对应账号权益。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _formatBytes(int value) {
    if (value < 1024) return '$value B';
    if (value < 1024 * 1024) return '${(value / 1024).toStringAsFixed(0)} KB';
    return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static String _durationLabel(int seconds) {
    final minutes = seconds ~/ 60;
    final rest = seconds % 60;
    return '$minutes:${rest.toString().padLeft(2, '0')}';
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label, this.trailing = ''});

  final String label;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            trailing,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.label, this.tone});

  final IconData icon;
  final String label;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = tone ?? theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: .24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceChip extends StatelessWidget {
  const _SourceChip({
    required this.source,
    required this.selected,
    required this.busy,
    this.onTap,
  });

  final MusicSource source;
  final bool selected;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    return Material(
      color: selected
          ? accent.withValues(alpha: .14)
          : theme.colorScheme.surfaceContainerHighest.withValues(alpha: .62),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected
              ? accent.withValues(alpha: .5)
              : theme.colorScheme.outlineVariant.withValues(alpha: .7),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy)
                const SizedBox.square(
                  dimension: 13,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                QilvSourceLogo(
                  source: source.id,
                  size: 15,
                  color: selected ? accent : theme.colorScheme.onSurfaceVariant,
                ),
              const SizedBox(width: 6),
              Text(
                source.name,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: selected ? accent : theme.colorScheme.onSurface,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
