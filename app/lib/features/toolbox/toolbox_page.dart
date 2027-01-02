import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/android_library_bridge.dart';
import '../../core/api_client.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../library/track_organize_actions.dart';
import '../shared/mobile_ui.dart';
import '../shared/qilv_layout.dart';
import 'backup_page.dart';
import 'cache_page.dart';
import 'downloads_page.dart';
import 'duplicates_page.dart';
import 'library_gaps_page.dart';
import 'playlist_files_page.dart';
import 'stats_page.dart';

/// Toolbox dashboard. Long lists live on dedicated secondary pages so this
/// surface stays a compact set of entry points and summaries.
class ToolboxPage extends StatefulWidget {
  const ToolboxPage({super.key});

  @override
  State<ToolboxPage> createState() => _ToolboxPageState();
}

class _ToolboxPageState extends State<ToolboxPage> {
  late Future<List<List<LocalTrack>>> _duplicates;
  late Future<PlaybackCacheInfo> _cache;

  @override
  void initState() {
    super.initState();
    _duplicates = context.read<ApiClient>().duplicates();
    _cache = const AndroidLibraryBridge().cacheInfo();
  }

  Future<void> _reload() async {
    final duplicates = context.read<ApiClient>().duplicates();
    final cache = const AndroidLibraryBridge().cacheInfo();
    setState(() {
      _duplicates = duplicates;
      _cache = cache;
    });
    try {
      await duplicates;
    } catch (_) {}
    try {
      await cache;
    } catch (_) {}
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 620;
    final isAndroid = const AndroidLibraryBridge().isAndroid;
    final playlists = context.select<LibraryController, List<PlaylistInfo>>(
      (library) => library.playlists,
    );
    final jobs = context.select<OnlineController, List<DownloadJob>>(
      (online) => online.downloads,
    );
    final children = <Widget>[
      const _SectionLabel('听歌记录'),
      _card(theme, [_statsTile(context)]),
      const _SectionLabel('在线与存储'),
      _card(theme, [
        _downloadsTile(context, jobs),
        if (isAndroid) _cacheTile(context),
      ]),
      const _SectionLabel('整理与备份'),
      _card(theme, [
        _completeMediaTile(context),
        _duplicatesTile(context),
        _undoOrganizeTile(context),
        _playlistsTile(context, playlists),
        _backupTile(context),
      ]),
    ];
    if (compact) {
      return RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: children,
        ),
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              QilvPageHeader(
                title: '工具箱',
                trailing: OutlinedButton.icon(
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('重新检查'),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 20),
                    children: children,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(ThemeData theme, List<Widget> tiles) {
    return QilvMobileCard(
      padding: EdgeInsets.zero,
      radius: 22,
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  indent: 62,
                  color: theme.dividerColor.withValues(alpha: .7),
                ),
              tiles[i],
            ],
          ],
        ),
      ),
    );
  }

  Widget _downloadsTile(BuildContext context, List<DownloadJob> jobs) {
    final parts = <String>['${jobs.length} 个任务'];
    final active = jobs.where((job) => job.isActive || job.isPaused).length;
    final done = jobs.where((job) => job.isCompleted).length;
    final failed = jobs.where((job) => job.isFailed).length;
    if (active > 0) parts.add('进行中 $active');
    if (done > 0) parts.add('已完成 $done');
    if (failed > 0) parts.add('失败 $failed');
    return _ToolboxEntryTile(
      icon: Icons.cloud_download_outlined,
      title: '在线下载',
      subtitle: jobs.isEmpty ? '暂无下载任务' : parts.join(' · '),
      onTap: () => _open(const DownloadsPage()),
    );
  }

  Widget _cacheTile(BuildContext context) {
    return FutureBuilder<PlaybackCacheInfo>(
      future: _cache,
      builder: (context, snapshot) {
        final info = snapshot.data;
        final loading = snapshot.connectionState != ConnectionState.done;
        final subtitle = snapshot.hasError
            ? '读取缓存信息失败'
            : loading
            ? '正在读取缓存占用…'
            : '${info!.count} 个临时文件 · ${info.sizeLabel} / ${info.limitLabel}';
        return _ToolboxEntryTile(
          icon: Icons.sd_storage_outlined,
          title: '播放缓存',
          subtitle: subtitle,
          onTap: () => _open(const CachePage()),
        );
      },
    );
  }

  Widget _completeMediaTile(BuildContext context) {
    return _ToolboxEntryTile(
      icon: Icons.auto_awesome_outlined,
      title: '补全封面与歌词',
      subtitle: '批量查找缺失的本地封面与在线歌词',
      onTap: () => _open(const LibraryGapsPage()),
    );
  }

  Widget _duplicatesTile(BuildContext context) {
    return FutureBuilder<List<List<LocalTrack>>>(
      future: _duplicates,
      builder: (context, snapshot) {
        final loading = snapshot.connectionState != ConnectionState.done;
        final groups = snapshot.data ?? const <List<LocalTrack>>[];
        final files = groups.fold<int>(0, (sum, group) => sum + group.length);
        final subtitle = snapshot.hasError
            ? '检查失败，点击进入重试'
            : loading
            ? '正在检查重复曲目…'
            : groups.isEmpty
            ? '暂未发现重复候选'
            : '发现 ${groups.length} 组候选 · $files 个文件';
        return _ToolboxEntryTile(
          icon: Icons.copy_all_rounded,
          title: '疑似重复曲目',
          subtitle: subtitle,
          onTap: () => _open(const DuplicatesPage()),
        );
      },
    );
  }

  Widget _undoOrganizeTile(BuildContext context) {
    return _ToolboxEntryTile(
      icon: Icons.undo_rounded,
      title: '撤销文件整理',
      subtitle: '恢复最近一次整理前的文件路径',
      onTap: () => undoLocalTrackOrganize(context),
    );
  }

  Widget _playlistsTile(BuildContext context, List<PlaylistInfo> playlists) {
    return _ToolboxEntryTile(
      icon: Icons.playlist_play_rounded,
      title: '歌单文件',
      subtitle: playlists.isEmpty
          ? '导入或导出 M3U 歌单'
          : '${playlists.length} 个本地歌单 · M3U 导入导出',
      onTap: () => _open(const PlaylistFilesPage()),
    );
  }

  Widget _backupTile(BuildContext context) {
    return _ToolboxEntryTile(
      icon: Icons.inventory_2_outlined,
      title: '备份与恢复',
      subtitle: '导出或合并导入 JSON 备份',
      onTap: () => _open(const BackupPage()),
    );
  }

  Widget _statsTile(BuildContext context) {
    return _ToolboxEntryTile(
      icon: Icons.insights_rounded,
      title: '听歌统计',
      subtitle: '时长、连续天数、常听音乐与本周回顾',
      onTap: () => _open(const StatsPage()),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: .3,
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _ToolboxEntryTile extends StatelessWidget {
  const _ToolboxEntryTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 19, color: theme.colorScheme.primary),
      ),
      title: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 20,
        color: theme.colorScheme.onSurfaceVariant,
      ),
      onTap: onTap,
    );
  }
}
