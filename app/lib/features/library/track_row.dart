import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../../theme/app_theme.dart';
import 'synced_lyrics.dart';

class TrackRow extends StatelessWidget {
  const TrackRow({required this.track, required this.queue, super.key});

  final LocalTrack track;
  final List<LocalTrack> queue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final player = context.read<PlayerController>();
    final library = context.read<LibraryController>();
    return InkWell(
      onTap: () => player.playTrack(track, from: queue),
      onDoubleTap: () => player.playTrack(track, from: queue),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              height: 40,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: QilvColors.jade.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.graphic_eq_rounded,
                  color: QilvColors.jade.withValues(alpha: .9),
                  size: 19,
                ),
              ),
            ),
            const SizedBox(width: 13),
            IconButton(
              tooltip: '播放 ${track.title}',
              onPressed: () => player.playTrack(track, from: queue),
              icon: const Icon(Icons.play_arrow_rounded),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 3),
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    track.subtitle.isEmpty ? track.filename : track.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (MediaQuery.sizeOf(context).width > 650) ...[
              SizedBox(
                width: 70,
                child: Text(
                  track.format.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    letterSpacing: .08,
                  ),
                ),
              ),
              SizedBox(
                width: 76,
                child: Text(
                  track.sizeLabel,
                  textAlign: TextAlign.right,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            PopupMenuButton<int>(
              tooltip: '更多操作',
              icon: const Icon(Icons.more_horiz_rounded),
              onSelected: (value) async {
                if (value == 1) {
                  await library.toggleFavorite(track);
                } else if (value == 2) {
                  _choosePlaylist(context, track);
                } else if (value == 3) {
                  _editMetadata(context, track, library);
                } else if (value == 4) {
                  _showLyrics(context, track);
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 1,
                  child: Text(track.favorite ? '取消收藏' : '加入收藏'),
                ),
                const PopupMenuItem(value: 2, child: Text('加入歌单')),
                const PopupMenuItem(value: 3, child: Text('编辑曲目信息')),
                const PopupMenuItem(value: 4, child: Text('查看歌词')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editMetadata(
    BuildContext context,
    LocalTrack track,
    LibraryController library,
  ) async {
    final result = await showDialog<_TrackMetadata>(
      context: context,
      builder: (_) => _MetadataDialog(track: track),
    );
    if (result == null || !context.mounted) return;
    try {
      await library.updateTrackMetadata(
        track,
        title: result.title,
        artist: result.artist,
        album: result.album,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('曲目信息已更新')));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('更新曲目信息失败：$error')));
      }
    }
  }

  void _showLyrics(BuildContext context, LocalTrack track) {
    final api = context.read<ApiClient>();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: 460,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${track.title} · 歌词',
                        style: Theme.of(context).textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭歌词',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: FutureBuilder<String>(
                  future: api.trackLyrics(track.path),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return Center(child: Text('读取歌词失败：${snapshot.error}'));
                    }
                    final lyrics = (snapshot.data ?? '').trim();
                    if (lyrics.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            '未找到本地歌词。\n请把同名 .lrc 文件放在音频文件旁；Android 的 content:// 曲目暂不支持读取同目录歌词。',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ),
                      );
                    }
                    return Consumer<PlayerController>(
                      builder: (context, player, _) {
                        final isCurrent = player.current?.path == track.path;
                        return SyncedLyricsView(
                          rawLyrics: lyrics,
                          position: isCurrent ? player.position : Duration.zero,
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _choosePlaylist(BuildContext context, LocalTrack track) async {
    final library = context.read<LibraryController>();
    if (library.playlists.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('先创建一个歌单')));
      return;
    }
    final selected = await showModalBottomSheet<PlaylistInfo>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('添加到歌单')),
            for (final playlist in library.playlists)
              ListTile(
                leading: const Icon(Icons.queue_music_rounded),
                title: Text(playlist.name),
                subtitle: Text('${playlist.trackCount} 首曲目'),
                onTap: () => Navigator.pop(context, playlist),
              ),
          ],
        ),
      ),
    );
    if (selected == null || !context.mounted) return;
    await library.addToPlaylist(selected, track);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已加入「${selected.name}」')));
    }
  }
}

class _TrackMetadata {
  const _TrackMetadata({
    required this.title,
    required this.artist,
    required this.album,
  });

  final String title;
  final String artist;
  final String album;
}

class _MetadataDialog extends StatefulWidget {
  const _MetadataDialog({required this.track});

  final LocalTrack track;

  @override
  State<_MetadataDialog> createState() => _MetadataDialogState();
}

class _MetadataDialogState extends State<_MetadataDialog> {
  late final TextEditingController _title;
  late final TextEditingController _artist;
  late final TextEditingController _album;
  String? _error;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.track.title);
    _artist = TextEditingController(text: widget.track.artist);
    _album = TextEditingController(text: widget.track.album);
  }

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    _album.dispose();
    super.dispose();
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = '曲目名称不能为空');
      return;
    }
    Navigator.of(context).pop(
      _TrackMetadata(
        title: title,
        artist: _artist.text.trim(),
        album: _album.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('编辑曲目信息'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _title,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: '曲目名称',
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _artist,
                decoration: const InputDecoration(labelText: '歌手'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _album,
                decoration: const InputDecoration(labelText: '专辑'),
              ),
              const SizedBox(height: 12),
              Text(
                '只修改栖律曲库里的显示信息，不会改写原始音频文件；之后重新扫描会以音频内嵌标签为准更新显示信息。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }
}
