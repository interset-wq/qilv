import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../../theme/qilv_art.dart';
import 'synced_lyrics.dart';
import 'track_actions.dart';

class TrackRow extends StatelessWidget {
  const TrackRow({
    required this.track,
    required this.queue,
    this.index,
    super.key,
  });

  final LocalTrack track;
  final List<LocalTrack> queue;
  final int? index;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerController>();
    final library = context.read<LibraryController>();
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 560;
        final showAlbum = constraints.maxWidth >= 620;
        return Selector<PlayerController, bool>(
          selector: (_, value) => value.current?.path == track.path,
          builder: (context, isCurrent, _) {
            final theme = Theme.of(context);
            return Material(
              color: isCurrent
                  ? theme.colorScheme.primaryContainer.withValues(alpha: .55)
                  : Colors.transparent,
              child: InkWell(
                onTap: () => player.playTrack(track, from: queue),
                onDoubleTap: () => player.playTrack(track, from: queue),
                child: SizedBox(
                  height: compact ? 72 : 61,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 13),
                    child: Row(
                      children: [
                        if (!compact) ...[
                          SizedBox(
                            width: 26,
                            child: Center(
                              child: isCurrent
                                  ? Icon(
                                      Icons.graphic_eq_rounded,
                                      size: 17,
                                      color: theme.colorScheme.primary,
                                    )
                                  : Text(
                                      index == null
                                          ? '—'
                                          : index!.toString().padLeft(2, '0'),
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontSize: 11,
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        QilvCoverTile(
                          seed: track.path.isNotEmpty
                              ? track.path
                              : track.title,
                          size: compact ? 48 : 36,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 5,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontSize: compact ? 14 : 12,
                                  fontWeight: FontWeight.w600,
                                  color: isCurrent
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.onSurface,
                                ),
                              ),
                              SizedBox(height: compact ? 5 : 4),
                              Text(
                                track.subtitle.isEmpty
                                    ? track.filename
                                    : track.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: compact ? 12 : 11,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (showAlbum)
                          Expanded(
                            flex: 3,
                            child: Padding(
                              padding: const EdgeInsets.only(left: 12),
                              child: Text(
                                track.album.isEmpty ? '—' : track.album,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: compact ? 32 : 42,
                          child: Text(
                            track.durationLabel,
                            textAlign: TextAlign.right,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: compact ? 10 : 11,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (!track.isRemote)
                          IconButton(
                            tooltip: track.favorite ? '取消收藏' : '加入收藏',
                            onPressed: () => library.toggleFavorite(track),
                            icon: Icon(
                              track.favorite
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              size: 19,
                              color: track.favorite
                                  ? const Color(0xFFD27D79)
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            constraints: BoxConstraints.tightFor(
                              width: compact ? 38 : 34,
                              height: compact ? 38 : 34,
                            ),
                          ),
                        SizedBox(
                          width: compact ? 36 : 34,
                          height: 36,
                          child: PopupMenuButton<int>(
                            tooltip: '更多操作',
                            padding: EdgeInsets.zero,
                            iconSize: 20,
                            position: PopupMenuPosition.under,
                            onSelected: (value) async {
                              if (value == 1) {
                                await player.playNext(track);
                                if (context.mounted) {
                                  _toast(context, '已设为下一首播放');
                                }
                              } else if (value == 5) {
                                await player.addToQueue([track]);
                                if (context.mounted) {
                                  _toast(context, '已加入播放队列');
                                }
                              } else if (value == 2) {
                                await addTrackToPlaylist(context, track);
                              } else if (value == 3) {
                                await _editMetadata(context, track, library);
                              } else if (value == 4) {
                                _showLyrics(context, track);
                              }
                            },
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: 1,
                                child: Text('下一首播放'),
                              ),
                              const PopupMenuItem(
                                value: 5,
                                child: Text('加入播放队列'),
                              ),
                              if (!track.isRemote) ...[
                                const PopupMenuItem(
                                  value: 2,
                                  child: Text('加入歌单'),
                                ),
                                const PopupMenuItem(
                                  value: 3,
                                  child: Text('编辑曲目信息'),
                                ),
                                const PopupMenuItem(
                                  value: 4,
                                  child: Text('查看歌词'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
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

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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
