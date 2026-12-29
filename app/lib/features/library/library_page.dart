import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/android_library_bridge.dart';
import '../../core/apple_library_bridge.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/api_client.dart';
import '../shared/state_views.dart';
import 'track_row.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _search = TextEditingController();
  bool _showFavorites = false;
  int? _playlistId;
  Future<List<LocalTrack>>? _playlistRequest;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<LibraryController>(
      builder: (context, library, _) {
        final tracks = _showFavorites ? library.favorites : library.tracks;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            MediaQuery.sizeOf(context).width > 900 ? 36 : 20,
            26,
            MediaQuery.sizeOf(context).width > 900 ? 36 : 20,
            12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header(context, library),
              const SizedBox(height: 24),
              _searchBar(context, library),
              SizedBox(
                height: MediaQuery.sizeOf(context).width < 620 ? 14 : 18,
              ),
              if (MediaQuery.sizeOf(context).width >= 620) ...[
                _libraryStats(context, library),
                const SizedBox(height: 15),
              ],
              _filters(context, library),
              if (library.error != null) _errorBanner(context, library.error!),
              const SizedBox(height: 8),
              Expanded(
                child: library.loading
                    ? const QilvLoadingView(label: '正在读取本地曲库…')
                    : _playlistId != null
                    ? _playlistContents(context)
                    : tracks.isEmpty
                    ? _emptyState(context, library)
                    : _trackList(context, tracks),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, LibraryController library) {
    final theme = Theme.of(context);
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '你的音乐，已经安顿好。',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -.4,
          ),
        ),
        const SizedBox(height: 5),
        ValueListenableBuilder<int>(
          valueListenable: AndroidLibraryBridge.scanProgress,
          builder: (context, found, _) => Semantics(
            liveRegion: library.scanning,
            child: Text(
              library.scanning
                  ? '正在扫描音乐文件夹… 已发现 $found 首'
                  : library.roots.isEmpty
                  ? '添加一个音乐文件夹，开始建立自己的曲库。'
                  : '${library.roots.length} 个音乐文件夹 · ${library.tracks.length} 首曲目',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );
    final canCancel =
        library.scanning && const AndroidLibraryBridge().isAndroid;
    final scanButton = OutlinedButton.icon(
      onPressed: library.scanning
          ? (canCancel ? () => _cancelScan(context, library) : null)
          : () => _scan(context, library),
      icon: library.scanning
          ? (canCancel
                ? const Icon(Icons.stop_circle_outlined, size: 18)
                : const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ))
          : const Icon(Icons.refresh_rounded, size: 18),
      label: Text(library.scanning ? (canCancel ? '取消扫描' : '正在扫描') : '重新扫描'),
    );
    final addFolderButton = FilledButton.icon(
      onPressed: library.scanning ? null : () => _addFolder(context, library),
      icon: const Icon(Icons.add_rounded, size: 18),
      label: const Text('添加文件夹'),
    );
    final createPlaylistButton = IconButton(
      tooltip: '新建歌单',
      onPressed: () => _createPlaylist(context, library),
      icon: const Icon(Icons.playlist_add_rounded),
    );
    final isNarrow = MediaQuery.sizeOf(context).width < 620;
    if (isNarrow) {
      return Row(
        children: [
          Expanded(
            child: Text(
              '本地曲库',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -.3,
              ),
            ),
          ),
          IconButton(
            tooltip: '扫描',
            onPressed: library.scanning
                ? (canCancel ? () => _cancelScan(context, library) : null)
                : () => _scan(context, library),
            icon: library.scanning
                ? (canCancel
                      ? const Icon(Icons.stop_circle_outlined)
                      : const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ))
                : const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: '添加文件夹',
            onPressed: library.scanning
                ? null
                : () => _addFolder(context, library),
            icon: const Icon(Icons.add_rounded),
          ),
          createPlaylistButton,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: title),
        const SizedBox(width: 12),
        scanButton,
        const SizedBox(width: 8),
        addFolderButton,
        const SizedBox(width: 8),
        createPlaylistButton,
      ],
    );
  }

  Widget _searchBar(BuildContext context, LibraryController library) {
    return TextField(
      controller: _search,
      onChanged: library.setQuery,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: '搜索曲名、歌手、专辑或文件名',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: '清空搜索',
                onPressed: () {
                  _search.clear();
                  library.setQuery('');
                },
                icon: const Icon(Icons.close_rounded),
              ),
      ),
    );
  }

  Widget _libraryStats(BuildContext context, LibraryController library) {
    final theme = Theme.of(context);
    final totalSize = library.tracks.fold<int>(
      0,
      (sum, track) => sum + track.size,
    );
    final sizeLabel = totalSize > 1024 * 1024 * 1024
        ? '${(totalSize / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB'
        : '${(totalSize / (1024 * 1024)).toStringAsFixed(0)} MB';
    return Row(
      children: [
        _stat(theme, '${library.tracks.length}', '首曲目'),
        const SizedBox(width: 24),
        _stat(theme, '${library.favorites.length}', '首收藏'),
        const SizedBox(width: 24),
        _stat(theme, sizeLabel, '已索引'),
      ],
    );
  }

  Widget _stat(ThemeData theme, String value, String label) => Row(
    children: [
      Text(
        value,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );

  Widget _filters(BuildContext context, LibraryController library) {
    final narrow = MediaQuery.sizeOf(context).width < 620;
    final totalCount = _showFavorites
        ? library.favorites.length
        : library.tracks.length;
    final selectedPlaylist = library.playlists
        .where((playlist) => playlist.id == _playlistId)
        .firstOrNull;
    final tabs = <Widget>[
      _filterTab(
        context,
        label: '全部歌曲',
        count: library.tracks.length,
        selected: !_showFavorites && _playlistId == null,
        onTap: () => setState(() {
          _showFavorites = false;
          _playlistId = null;
        }),
      ),
      _filterTab(
        context,
        label: '我的收藏',
        count: library.favorites.length,
        selected: _showFavorites,
        onTap: () => setState(() {
          _showFavorites = true;
          _playlistId = null;
        }),
      ),
      if (library.playlists.isNotEmpty)
        PopupMenuButton<int>(
          tooltip: '打开歌单',
          onSelected: (id) => setState(() {
            _showFavorites = false;
            _playlistId = id;
            _playlistRequest = context.read<ApiClient>().playlistTracks(id);
          }),
          itemBuilder: (context) => [
            for (final playlist in library.playlists)
              PopupMenuItem(
                value: playlist.id,
                child: Text('${playlist.name} · ${playlist.trackCount} 首'),
              ),
          ],
          child: _filterTab(
            context,
            label: selectedPlaylist?.name ?? '歌单',
            selected: _playlistId != null,
            trailing: Icons.expand_more_rounded,
          ),
        ),
    ];

    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: _withGaps(tabs, 18)),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  _playlistId != null
                      ? (selectedPlaylist?.name ?? '歌单')
                      : (_showFavorites ? '我的收藏' : '全部歌曲'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.2,
                  ),
                ),
              ),
              Text(
                _playlistId != null ? '歌单' : '$totalCount 首',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: _withGaps(tabs, 8)),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          _playlistId != null ? '歌单' : '$totalCount 首',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _filterTab(
    BuildContext context, {
    required String label,
    required bool selected,
    VoidCallback? onTap,
    int? count,
    IconData? trailing,
  }) {
    final theme = Theme.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 620;
    final color = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    final child = Padding(
      padding: EdgeInsets.symmetric(vertical: narrow ? 10 : 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: narrow ? 14 : 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 4),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    color: selected
                        ? theme.colorScheme.primary.withValues(alpha: .8)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (trailing != null) ...[
                const SizedBox(width: 2),
                Icon(trailing, size: 16, color: color),
              ],
            ],
          ),
          const SizedBox(height: 8),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 2,
            width: selected ? 28 : 0,
            decoration: BoxDecoration(
              color: theme.colorScheme.secondary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return child;
    return Semantics(
      button: true,
      selected: selected,
      label: count == null ? label : '$label，$count 首',
      onTap: onTap,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: child,
        ),
      ),
    );
  }

  List<Widget> _withGaps(List<Widget> children, double gap) {
    final result = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) result.add(SizedBox(width: gap));
      result.add(children[i]);
    }
    return result;
  }

  Widget _errorBanner(BuildContext context, String error) {
    return QilvErrorBanner(
      message: error,
      margin: const EdgeInsets.only(top: 12),
      onRetry: () => context.read<LibraryController>().load(),
    );
  }

  Widget _emptyState(BuildContext context, LibraryController library) {
    final hasRoots = library.roots.isNotEmpty;
    final searching = library.query.trim().isNotEmpty;
    final favorites = _showFavorites;
    if (searching) {
      return QilvEmptyState(
        icon: Icons.search_off_rounded,
        title: '没有找到「${library.query.trim()}」',
        message: '试试其他关键词，或清空搜索查看全部曲目。',
        action: OutlinedButton.icon(
          onPressed: () {
            _search.clear();
            library.setQuery('');
          },
          icon: const Icon(Icons.close_rounded),
          label: const Text('清空搜索'),
        ),
      );
    }
    if (favorites) {
      return const QilvEmptyState(
        icon: Icons.favorite_border_rounded,
        title: '还没有收藏歌曲',
        message: '在曲目菜单中选择「加入收藏」，喜欢的歌会出现在这里。',
      );
    }
    if (hasRoots) {
      return const QilvEmptyState(
        icon: Icons.album_rounded,
        title: '曲库中暂时没有可显示的曲目',
        message: '重新扫描音乐文件夹，或检查文件夹里是否有受支持的音频文件。',
      );
    }
    return QilvEmptyState(
      icon: Icons.album_rounded,
      title: '先把音乐带进来',
      message: '栖律只索引你选择的文件夹，不会移动音乐文件。',
      action: FilledButton.icon(
        onPressed: library.scanning ? null : () => _addFolder(context, library),
        icon: const Icon(Icons.folder_open_rounded),
        label: const Text('选择音乐文件夹'),
      ),
    );
  }

  Widget _trackList(BuildContext context, List<LocalTrack> tracks) {
    return ListView.separated(
      itemCount: tracks.length,
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 64),
      itemBuilder: (context, index) =>
          TrackRow(track: tracks[index], queue: tracks),
    );
  }

  Widget _playlistContents(BuildContext context) {
    final request = _playlistRequest;
    if (request == null) return const SizedBox.shrink();
    return FutureBuilder<List<LocalTrack>>(
      future: request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const QilvLoadingView(label: '正在打开歌单…');
        }
        if (snapshot.hasError) {
          return QilvErrorBanner(
            message: '无法打开歌单：${snapshot.error}',
            onRetry: () => setState(() {
              _playlistRequest = context.read<ApiClient>().playlistTracks(
                _playlistId!,
              );
            }),
          );
        }
        final tracks = snapshot.data ?? const <LocalTrack>[];
        if (tracks.isEmpty) {
          return const QilvEmptyState(
            icon: Icons.queue_music_rounded,
            title: '这个歌单还是空的',
            message: '回到全部歌曲，在曲目菜单中选择「加入歌单」。',
          );
        }
        return _trackList(context, tracks);
      },
    );
  }

  Future<void> _addFolder(
    BuildContext context,
    LibraryController library,
  ) async {
    try {
      const androidBridge = AndroidLibraryBridge();
      if (androidBridge.isAndroid) {
        final count = await library.scanWith(
          androidBridge.pickAndScanMusicDirectory,
        );
        if (count == null || !context.mounted) return;
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('已索引 $count 首曲目')));
        }
        return;
      }
      const appleBridge = AppleLibraryBridge();
      if (appleBridge.isIOS) {
        final directory = await appleBridge.importAudioFiles();
        if (directory == null || !context.mounted) return;
        final count = await library.scan(directory);
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('已导入并索引 $count 首曲目')));
        }
        return;
      }
      final directory = await FilePicker.pickDirectory(dialogTitle: '选择音乐文件夹');
      if (directory == null || !context.mounted) return;
      if (directory.scheme != 'file') {
        throw const FormatException(
          '此平台返回的目录授权暂不支持扫描；当前支持桌面路径与 Android 系统目录授权。',
        );
      }
      final count = await library.scan(directory.toFilePath());
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('已索引 $count 首曲目')));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('添加文件夹失败：$error')));
      }
    }
  }

  Future<void> _cancelScan(
    BuildContext context,
    LibraryController library,
  ) async {
    try {
      await const AndroidLibraryBridge().cancelScan();
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('取消扫描失败：$error')));
      }
    }
  }

  Future<void> _scan(BuildContext context, LibraryController library) async {
    try {
      final androidBridge = const AndroidLibraryBridge();
      final count = androidBridge.isAndroid
          ? await library.scanWith(androidBridge.scanMusicRoots)
          : await library.scan('');
      if (count == null) return;
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('扫描完成，检查了 $count 首曲目')));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('扫描失败：$error')));
      }
    }
  }

  Future<void> _createPlaylist(
    BuildContext context,
    LibraryController library,
  ) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => const _CreatePlaylistDialog(),
    );
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    try {
      await library.createPlaylist(name);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('歌单「$name」已创建')));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('创建歌单失败：$error')));
      }
    }
  }
}

class _CreatePlaylistDialog extends StatefulWidget {
  const _CreatePlaylistDialog();

  @override
  State<_CreatePlaylistDialog> createState() => _CreatePlaylistDialogState();
}

class _CreatePlaylistDialogState extends State<_CreatePlaylistDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('新建歌单'),
    content: TextField(
      controller: _name,
      autofocus: true,
      maxLength: 60,
      decoration: const InputDecoration(hintText: '例如：夜晚慢听'),
      onSubmitted: (value) => Navigator.pop(context, value),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _name.text),
        child: const Text('创建'),
      ),
    ],
  );
}
