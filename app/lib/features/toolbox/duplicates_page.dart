import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/playback_source.dart';
import '../../core/player_controller.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';

/// Secondary page listing duplicate track candidates and safe index removal.
class DuplicatesPage extends StatefulWidget {
  const DuplicatesPage({super.key});

  @override
  State<DuplicatesPage> createState() => _DuplicatesPageState();
}

class _DuplicatesPageState extends State<DuplicatesPage> {
  late Future<List<List<LocalTrack>>> _duplicates;
  List<IgnoredDuplicateGroup> _ignored = const [];

  @override
  void initState() {
    super.initState();
    _duplicates = context.read<ApiClient>().duplicates();
    _loadIgnored();
  }

  Future<void> _loadIgnored() async {
    try {
      final ignored = await context.read<ApiClient>().ignoredDuplicateGroups();
      if (mounted) setState(() => _ignored = ignored);
    } catch (_) {
      // The ignored list is supplementary; keep the inspector usable offline.
    }
  }

  void _reload() {
    setState(() {
      _duplicates = context.read<ApiClient>().duplicates();
    });
    _loadIgnored();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _playDuplicate(LocalTrack track, List<LocalTrack> group) async {
    try {
      await context.read<PlayerController>().playTrack(track, from: group);
    } catch (error) {
      _showMessage('试听失败：${friendlyError(error)}');
    }
  }

  Future<void> _keepDuplicate(LocalTrack track, List<LocalTrack> group) async {
    final others = [
      for (final item in group)
        if (item.path != track.path) item,
    ];
    if (others.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('保留这个文件并清理其他记录？'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Text(
              '将保留：\n${track.path}\n\n并从曲库索引和歌单中移除以下 ${others.length} 条重复记录：\n'
              '${others.map((item) => item.path).join('\n')}\n\n'
              '只移除曲库记录，不会删除磁盘上的原文件；重新扫描曲库后，仍在磁盘上的文件会再次被索引。',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('保留并移除其余记录'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final removed = await context
          .read<LibraryController>()
          .deleteTracksFromLibrary([for (final item in others) item.path]);
      if (!mounted) return;
      _reload();
      _showMessage(
        removed > 0 ? '已保留“${track.title}”，移除 $removed 条曲库记录' : '其余重复记录已不存在',
      );
    } catch (error) {
      _showMessage('清理重复记录失败：${friendlyError(error)}');
    }
  }

  Future<void> _removeDuplicateFromLibrary(LocalTrack track) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('从曲库移除这条记录？'),
        content: Text(
          '只会从栖律曲库索引和歌单中移除“${track.title}”，不会删除磁盘上的原文件。\n\n${track.path}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('移除记录'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final removed = await context
          .read<LibraryController>()
          .deleteTracksFromLibrary([track.path]);
      if (!mounted) return;
      _reload();
      _showMessage(removed > 0 ? '已从曲库移除记录' : '该记录已不存在');
    } catch (error) {
      _showMessage('移除失败：${friendlyError(error)}');
    }
  }

  Future<void> _ignoreGroup(List<LocalTrack> tracks) async {
    try {
      await context.read<ApiClient>().ignoreDuplicateGroup([
        for (final track in tracks) track.path,
      ]);
      if (!mounted) return;
      _reload();
      _showMessage('已忽略这组候选，可在右上角“已忽略”中恢复');
    } catch (error) {
      _showMessage('忽略失败：${friendlyError(error)}');
    }
  }

  Future<void> _showIgnored() async {
    var groups = List<IgnoredDuplicateGroup>.of(_ignored);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '已忽略的重复候选',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '恢复后会重新出现在重复检查结果中。',
                  style: Theme.of(sheetContext).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                if (groups.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: Text('暂未忽略任何候选')),
                  )
                else
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final group in groups)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              '《${group.title}》${group.artist.trim().isEmpty ? '' : ' · ${group.artist}'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${group.size < 1024 * 1024 ? '${(group.size / 1024).toStringAsFixed(0)} KB' : '${(group.size / (1024 * 1024)).toStringAsFixed(1)} MB'} · 已忽略',
                            ),
                            trailing: TextButton(
                              onPressed: () async {
                                try {
                                  await context
                                      .read<ApiClient>()
                                      .unignoreDuplicateGroup(
                                        title: group.title,
                                        artist: group.artist,
                                        size: group.size,
                                      );
                                  if (!sheetContext.mounted) return;
                                  setSheetState(() => groups.remove(group));
                                  _reload();
                                  _showMessage('已恢复这组候选的提示');
                                } catch (error) {
                                  _showMessage('恢复失败：${friendlyError(error)}');
                                }
                              },
                              child: const Text('恢复'),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      appBar: AppBar(
        title: const Text('疑似重复曲目'),
        actions: [
          if (_ignored.isNotEmpty)
            TextButton(
              onPressed: _showIgnored,
              child: Text('已忽略 ${_ignored.length}'),
            ),
          IconButton(
            tooltip: '重新检查',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<List<List<LocalTrack>>>(
        future: _duplicates,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: QilvLoadingView(label: '正在检查重复曲目…'));
          }
          if (snapshot.hasError) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                QilvErrorBanner(
                  message: '无法检查重复项：${friendlyError(snapshot.error!)}',
                  onRetry: _reload,
                ),
              ],
            );
          }
          final groups = snapshot.data ?? const [];
          if (groups.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: QilvEmptyState(
                  icon: Icons.library_add_check_rounded,
                  title: '暂未发现明显的重复候选',
                  message: '扫描曲库后可以再检查一次。',
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              QilvNoteCard(
                icon: Icons.shield_outlined,
                child: Text(
                  '按文件大小、标题和歌手分组；可先试听并比较格式、时长与码率，再选择保留哪一份。'
                  '移除仅影响曲库记录与歌单，不会删除磁盘文件；重新扫描后磁盘上仍存在的文件会再次入库。',
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                ),
              ),
              const SizedBox(height: 12),
              for (final group in groups)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _duplicateGroup(context, theme, group),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _duplicateGroup(
    BuildContext context,
    ThemeData theme,
    List<LocalTrack> tracks,
  ) {
    final artist = tracks.first.artist.trim();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '《${tracks.first.title}》${artist.isEmpty ? '' : ' · $artist'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '相似候选 · ${tracks.length} 个文件',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                IconButton(
                  tooltip: '忽略此组重复候选',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 34,
                    height: 34,
                  ),
                  onPressed: () => _ignoreGroup(tracks),
                  icon: const Icon(Icons.visibility_off_outlined, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '共同点：标题、歌手与文件大小相同（${tracks.first.sizeLabel}）',
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            for (final track in tracks)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.insert_drive_file_outlined,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.path,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11.5,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _candidateMeta(track),
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '试听此文件',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 34,
                        height: 36,
                      ),
                      onPressed: () => _playDuplicate(track, tracks),
                      icon: const Icon(
                        Icons.play_circle_outline_rounded,
                        size: 20,
                      ),
                    ),
                    IconButton(
                      tooltip: '保留此文件并清理其他记录',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 34,
                        height: 36,
                      ),
                      onPressed: () => _keepDuplicate(track, tracks),
                      icon: const Icon(Icons.task_alt_rounded, size: 19),
                    ),
                    IconButton(
                      tooltip: '仅移除此条记录（不删除文件）',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 34,
                        height: 36,
                      ),
                      onPressed: () => _removeDuplicateFromLibrary(track),
                      icon: const Icon(Icons.playlist_remove_rounded, size: 19),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _candidateMeta(LocalTrack track) {
    final format = track.format.trim().toUpperCase();
    final bitrate = trackBitrateKbps(track);
    return [
      if (format.isNotEmpty) format,
      if (track.duration > 0) track.durationLabel,
      if (bitrate > 0) '$bitrate kbps',
      track.sizeLabel,
    ].join(' · ');
  }
}
