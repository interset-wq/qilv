import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/online_controller.dart';
import 'remote_track_sheet.dart';
import 'qr_login_dialog.dart';
import '../shared/cover_art.dart';

Future<void> showUserPlaylistsSheet(
  BuildContext context,
  String sourceId, {
  String sourceName = '',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.85,
      child: UserPlaylistsSheet(sourceId: sourceId, sourceName: sourceName),
    ),
  );
}

class UserPlaylistsSheet extends StatefulWidget {
  const UserPlaylistsSheet({
    super.key,
    required this.sourceId,
    this.sourceName = '',
  });

  final String sourceId;
  final String sourceName;

  @override
  State<UserPlaylistsSheet> createState() => _UserPlaylistsSheetState();
}

class _UserPlaylistsSheetState extends State<UserPlaylistsSheet> {
  bool _loading = true;
  String? _error;
  List<RemotePlaylist> _playlists = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final online = context.read<OnlineController>();
      final items = await online.api.sourceUserPlaylists(
        widget.sourceId,
        cookie: online.cookieFor(widget.sourceId),
      );
      if (!mounted) return;
      setState(() => _playlists = items);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(RemotePlaylist playlist) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _UserPlaylistDetailSheet(
        sourceId: widget.sourceId,
        playlist: playlist,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = widget.sourceName.isNotEmpty
        ? widget.sourceName
        : widget.sourceId;
    final online = context.watch<OnlineController>();
    final hasCookie = online.cookieFor(widget.sourceId).isNotEmpty;
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '$title · 我的歌单',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: '刷新',
                  onPressed: _loading ? null : _load,
                  icon: const Icon(Icons.refresh_rounded),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : !hasCookie
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.lock_outline_rounded, size: 40),
                          const SizedBox(height: 10),
                          const Text(
                            '查看我的歌单需要先登录或填写 Cookie。',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          FilledButton.tonal(
                            onPressed: () async {
                              Navigator.of(context).pop();
                              await showQRLoginDialog(
                                context,
                                widget.sourceId,
                                sourceName: title,
                              );
                            },
                            child: const Text('扫码登录'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _error!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : _playlists.isEmpty
                ? const Center(child: Text('没有找到歌单'))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemCount: _playlists.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final p = _playlists[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: QilvCoverArt(
                          seed: p.id.isNotEmpty ? p.id : p.name,
                          size: 44,
                          radius: 11,
                          coverUrl: p.cover,
                          source: p.source.isNotEmpty
                              ? p.source
                              : widget.sourceId,
                          icon: Icons.queue_music_rounded,
                        ),
                        title: Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${p.trackCount > 0 ? '${p.trackCount} 首' : '歌单'}${p.creator.isNotEmpty ? ' · ${p.creator}' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _open(p),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _UserPlaylistDetailSheet extends StatefulWidget {
  const _UserPlaylistDetailSheet({
    required this.sourceId,
    required this.playlist,
  });

  final String sourceId;
  final RemotePlaylist playlist;

  @override
  State<_UserPlaylistDetailSheet> createState() =>
      _UserPlaylistDetailSheetState();
}

class _UserPlaylistDetailSheetState extends State<_UserPlaylistDetailSheet> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<RemoteTrack> _songs = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final online = context.read<OnlineController>();
      final source = widget.playlist.source.isNotEmpty
          ? widget.playlist.source
          : widget.sourceId;
      final songs = await online.api.sourcePlaylistSongs(
        source,
        widget.playlist.id,
        cookie: online.cookieFor(widget.sourceId),
      );
      if (!mounted) return;
      setState(() => _songs = songs);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _importAndDownload() async {
    if (_busy || _songs.isEmpty) return;
    final online = context.read<OnlineController>();
    final messenger = ScaffoldMessenger.of(context);
    final name = widget.playlist.name.trim().isEmpty
        ? '导入的歌单'
        : widget.playlist.name.trim();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('导入歌单'),
        content: Text('将创建本地歌单“$name”，并把 ${_songs.length} 首加入下载队列？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('导入并下载'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    int ok = 0;
    int failed = 0;
    try {
      await online.api.createPlaylist(name);
      for (final track in _songs.take(100)) {
        try {
          await online.api.createDownload(
            source: track.source.isNotEmpty ? track.source : widget.sourceId,
            track: track,
            quality: 'standard',
            cookie: online.cookieFor(widget.sourceId),
          );
          ok++;
        } catch (_) {
          failed++;
        }
      }
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              '已导入本地歌单“$name”，已加入下载队列 $ok 首${failed > 0 ? '，失败 $failed 首' : ''}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.playlist.name,
                      style: theme.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _busy || _songs.isEmpty
                        ? null
                        : _importAndDownload,
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: Text(_busy ? '导入中…' : '导入并下载'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? Center(
                      child: Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    )
                  : _songs.isEmpty
                  ? const Center(child: Text('歌单为空'))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: _songs.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, index) {
                        final track = _songs[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            track.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${track.artist}${track.album.isEmpty ? '' : ' · ${track.album}'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () {
                            Navigator.of(context).pop();
                            showRemoteTrackSheet(context, track);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
