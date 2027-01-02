import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/music_playlist.dart';
import '../../core/online_controller.dart';
import 'qr_login_dialog.dart';
import '../online/remote_collection_page.dart';
import '../shared/cover_art.dart';
import '../../core/user_error.dart';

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

  Future<void> _load({bool refresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final online = context.read<OnlineController>();
      final items = await online.api.sourceUserPlaylists(
        widget.sourceId,
        cookie: online.cookieFor(widget.sourceId),
        refresh: refresh,
      );
      if (!mounted) return;
      setState(() => _playlists = items);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(RemotePlaylist playlist) async {
    final source = playlist.source.isNotEmpty
        ? playlist.source
        : widget.sourceId;
    await openMusicPlaylistPage(
      context,
      MusicPlaylist.fromRemotePlaylist(playlist, sourceId: source),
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
                  onPressed: _loading ? null : () => _load(refresh: true),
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
