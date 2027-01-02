import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/android_library_bridge.dart';
import '../../core/api_client.dart';
import '../../core/library_completion.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';

/// Batch tool for filling missing local covers and online lyrics.
class LibraryGapsPage extends StatefulWidget {
  const LibraryGapsPage({super.key});

  @override
  State<LibraryGapsPage> createState() => _LibraryGapsPageState();
}

class _LibraryGapsPageState extends State<LibraryGapsPage> {
  LibraryGaps? _gaps;
  bool _loading = true;
  String? _loadError;
  final Set<String> _selected = {};
  bool _running = false;
  bool _cancelRequested = false;
  int _processed = 0;
  int _total = 0;
  String _currentLabel = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      var gaps = await context.read<ApiClient>().libraryGaps();
      if (gaps.tracks.any((item) => item.contentLyricsCheck)) {
        const bridge = AndroidLibraryBridge();
        final adjusted = <LibraryGapTrack>[];
        var missingCover = 0;
        var missingLyrics = 0;
        for (final item in gaps.tracks) {
          var lyricsMissing = item.missingLyrics;
          if (item.contentLyricsCheck) {
            lyricsMissing = false;
            if (bridge.isAndroid) {
              try {
                lyricsMissing = (await bridge.readTrackLyrics(item.track.path))
                    .trim()
                    .isEmpty;
              } catch (_) {
                // An unreadable provider stays out of the gap list rather
                // than producing a misleading missing-lyrics badge.
                lyricsMissing = false;
              }
            }
          }
          if (item.missingCover) missingCover++;
          if (lyricsMissing) missingLyrics++;
          if (item.missingCover || lyricsMissing) {
            adjusted.add(
              LibraryGapTrack(
                track: item.track,
                missingCover: item.missingCover,
                missingLyrics: lyricsMissing,
                contentLyricsCheck: item.contentLyricsCheck,
              ),
            );
          }
        }
        gaps = LibraryGaps(
          tracks: adjusted,
          missingCover: missingCover,
          missingLyrics: missingLyrics,
          total: adjusted.length,
          truncated: gaps.truncated,
        );
      }
      if (!mounted) return;
      final available = {for (final item in gaps.tracks) item.track.path};
      setState(() {
        _gaps = gaps;
        _selected.removeWhere((path) => !available.contains(path));
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = friendlyError(error);
        _loading = false;
      });
    }
  }

  List<LocalTrack> _targets({required bool cover}) {
    final items = _gaps?.tracks ?? const <LibraryGapTrack>[];
    return [
      for (final item in items)
        if (_selected.contains(item.track.path) &&
            (cover ? item.missingCover : item.missingLyrics))
          item.track,
    ];
  }

  bool _hasSources(OnlineController online, {required bool lyrics}) {
    return online.activeSources.any(
      (source) =>
          source.search &&
          source.capabilities?.previewOnly != true &&
          (lyrics
              ? source.capabilities?.lyrics == true
              : source.capabilities?.metadata == true),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String actionLabel,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: SizedBox(width: 420, child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(actionLabel),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _runCoverCompletion() async {
    final targets = _targets(cover: true);
    if (targets.isEmpty || _running) return;
    final online = context.read<OnlineController>();
    if (!online.online.enabled) {
      _showMessage('请先在「设置 → 音源与账号」中开启在线功能');
      return;
    }
    if (!_hasSources(online, lyrics: false)) {
      _showMessage('当前没有支持元数据搜索的在线音源');
      return;
    }
    final confirmed = await _confirm(
      title: '补全缺失封面？',
      message:
          '将从已启用的在线音源搜索 ${targets.length} 首曲目，并把匹配到的封面保存到本地封面缓存。'
          '不会修改音频文件本身。',
      actionLabel: '开始补全',
    );
    if (confirmed != true || !mounted) return;
    final api = context.read<ApiClient>();
    await _runBatch(
      jobLabel: '封面补全',
      targets: targets,
      process: (track) async {
        final match = await findCompletionMatch(
          online,
          track,
          requireCover: true,
        );
        if (match == null) return '未找到带封面的匹配曲目';
        await api.saveTrackCover(
          path: track.path,
          coverUrl: match.cover,
          coverSource: match.source,
        );
        return null;
      },
    );
  }

  Future<void> _runLyricsCompletion() async {
    final targets = _targets(cover: false);
    if (targets.isEmpty || _running) return;
    final online = context.read<OnlineController>();
    if (!online.online.enabled) {
      _showMessage('请先在「设置 → 音源与账号」中开启在线功能');
      return;
    }
    if (!_hasSources(online, lyrics: true)) {
      _showMessage('当前没有支持歌词的在线音源');
      return;
    }
    final confirmed = await _confirm(
      title: '补全缺失歌词？',
      message:
          '将从已启用的在线音源匹配 ${targets.length} 首曲目的歌词，并保存为音频文件旁的 `.lrc` 歌词文件。'
          '已存在的歌词文件不会被覆盖，音频文件本身不会被修改。',
      actionLabel: '开始补全',
    );
    if (confirmed != true || !mounted) return;
    final api = context.read<ApiClient>();
    await _runBatch(
      jobLabel: '歌词补全',
      targets: targets,
      process: (track) async {
        final match = await findCompletionMatch(
          online,
          track,
          requireLyrics: true,
        );
        if (match == null) return '未找到匹配的歌词音源';
        final lyrics = await online.fetchLyrics(match);
        if (lyrics.trim().isEmpty) return '匹配到的音源未返回歌词';
        if (track.path.trim().toLowerCase().startsWith('content://')) {
          if (!const AndroidLibraryBridge().isAndroid) {
            return '仅 Android 支持保存内容 URI 歌词';
          }
          try {
            await const AndroidLibraryBridge().writeTrackLyrics(
              uri: track.path,
              lyrics: lyrics,
            );
          } on PlatformException catch (error) {
            return switch (error.code) {
              'already_exists' => '歌词文件已存在，未覆盖',
              'unsupported_operation' => '该曲目不在支持创建歌词的 SAF 文件夹中',
              'permission_denied' => '缺少文件夹写入权限，请重新选择音乐文件夹授权',
              _ => '写入歌词失败',
            };
          }
        } else {
          await api.saveTrackLyrics(path: track.path, lyrics: lyrics);
        }
        return null;
      },
    );
  }

  Future<void> _runBatch({
    required String jobLabel,
    required List<LocalTrack> targets,
    required Future<String?> Function(LocalTrack track) process,
  }) async {
    setState(() {
      _running = true;
      _cancelRequested = false;
      _processed = 0;
      _total = targets.length;
      _currentLabel = '';
    });
    var succeeded = 0;
    final failures = <String>[];
    for (var index = 0; index < targets.length; index++) {
      if (_cancelRequested) break;
      final track = targets[index];
      final name = track.title.trim().isEmpty
          ? track.filename
          : track.title.trim();
      if (mounted) setState(() => _currentLabel = name);
      try {
        final failure = await process(track);
        if (failure == null) {
          succeeded++;
        } else {
          failures.add('$name：$failure');
        }
      } catch (error) {
        failures.add('$name：${friendlyError(error)}');
      }
      if (mounted) setState(() => _processed = index + 1);
    }
    if (!mounted) return;
    final cancelled = _cancelRequested;
    final processed = succeeded + failures.length;
    final remaining = targets.length - processed;
    setState(() {
      _running = false;
      _cancelRequested = false;
      _currentLabel = '';
    });
    if (succeeded > 0) {
      try {
        await context.read<LibraryController>().refresh();
      } catch (_) {
        // Files/caches are already updated; a later refresh can resync.
      }
    }
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    final summary = [
      '$jobLabel：成功 $succeeded 首',
      if (failures.isNotEmpty) '失败 ${failures.length} 首',
      if (remaining > 0) '${cancelled ? '已取消，' : ''}未处理 $remaining 首',
    ].join('，');
    if (failures.isEmpty) {
      _showMessage(summary);
      return;
    }
    final lines = [for (final failure in failures.take(8)) failure];
    final extra = failures.length > 8
        ? '\n另有 ${failures.length - 8} 首失败曲目未列出。'
        : '';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('补全完成（部分失败）'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Text('$summary\n\n${lines.join('\n')}$extra'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final online = context.watch<OnlineController>();
    final gaps = _gaps;
    final items = gaps?.tracks ?? const <LibraryGapTrack>[];
    final selectedCover = _targets(cover: true);
    final selectedLyrics = _targets(cover: false);
    final allSelected = items.isNotEmpty && _selected.length == items.length;
    final someSelected = _selected.isNotEmpty && !allSelected;
    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        title: const Text('补全封面与歌词'),
        actions: [
          IconButton(
            tooltip: '重新检查',
            onPressed: _loading || _running ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: QilvLoadingView(label: '正在检查缺失的封面与歌词…'))
          : _loadError != null
          ? ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                QilvErrorBanner(
                  message: '无法检查曲库缺失项：$_loadError',
                  onRetry: _load,
                ),
              ],
            )
          : items.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: QilvEmptyState(
                  icon: Icons.auto_awesome_rounded,
                  title: '暂未发现缺少封面或歌词的曲目',
                  message: '扫描或导入新曲目后可以再来检查。',
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: QilvNoteCard(
                    icon: Icons.info_outline_rounded,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '发现 ${gaps!.missingCover} 首缺少封面、${gaps.missingLyrics} 首缺少歌词。'
                          ' Android 的 content:// 曲目可补全封面；SAF 文件夹曲目还可将歌词保存为同目录 .lrc，'
                          '需要文件夹写入权限，MediaStore 曲目暂不支持保存歌词。',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                          ),
                        ),
                        if (!online.online.enabled) ...[
                          const SizedBox(height: 4),
                          Text(
                            '在线功能未开启，请先在「设置 → 音源与账号」中开启并同意在线条款。',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ],
                        if (gaps.truncated) ...[
                          const SizedBox(height: 4),
                          Text(
                            '缺失曲目较多，当前仅列出前 ${items.length} 首。',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (_running)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Column(
                      children: [
                        LinearProgressIndicator(
                          value: _total > 0 ? _processed / _total : null,
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '正在处理 $_processed / $_total'
                                '${_currentLabel.isEmpty ? '' : ' · $_currentLabel'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                            TextButton(
                              onPressed: _cancelRequested
                                  ? null
                                  : () =>
                                        setState(() => _cancelRequested = true),
                              child: Text(_cancelRequested ? '正在取消…' : '取消'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 12, 0),
                  child: Row(
                    children: [
                      Checkbox(
                        tristate: true,
                        value: allSelected
                            ? true
                            : (someSelected ? null : false),
                        onChanged: _running
                            ? null
                            : (value) {
                                setState(() {
                                  if (value == true) {
                                    _selected.addAll(
                                      items.map((item) => item.track.path),
                                    );
                                  } else {
                                    _selected.clear();
                                  }
                                });
                              },
                      ),
                      Expanded(
                        child: Text(
                          '全选（已选 ${_selected.length} / 共 ${items.length} 首）',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final track = item.track;
                      final selected = _selected.contains(track.path);
                      final subtitle = [
                        if (track.artist.trim().isNotEmpty) track.artist.trim(),
                        if (track.album.trim().isNotEmpty) track.album.trim(),
                      ].join(' · ');
                      return CheckboxListTile(
                        value: selected,
                        onChanged: _running
                            ? null
                            : (checked) {
                                setState(() {
                                  if (checked == true) {
                                    _selected.add(track.path);
                                  } else {
                                    _selected.remove(track.path);
                                  }
                                });
                              },
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 0,
                        ),
                        title: Text(
                          track.title.trim().isEmpty
                              ? track.filename
                              : track.title.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (subtitle.isNotEmpty)
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 11.5,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            const SizedBox(height: 2),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                if (item.missingCover)
                                  const _GapBadge(label: '缺封面'),
                                if (item.missingLyrics)
                                  const _GapBadge(label: '缺歌词'),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
      bottomNavigationBar: items.isEmpty
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _running || selectedCover.isEmpty
                            ? null
                            : _runCoverCompletion,
                        icon: const Icon(Icons.image_outlined, size: 18),
                        label: Text('补全封面（${selectedCover.length}）'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _running || selectedLyrics.isEmpty
                            ? null
                            : _runLyricsCompletion,
                        icon: const Icon(Icons.lyrics_outlined, size: 18),
                        label: Text('补全歌词（${selectedLyrics.length}）'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _GapBadge extends StatelessWidget {
  const _GapBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: .8),
        borderRadius: BorderRadius.circular(8),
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
