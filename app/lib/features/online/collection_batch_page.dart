import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/music_playlist.dart';
import '../shared/cover_art.dart';
import 'online_common.dart';

/// Opens the batch selection page for a remote playlist, album, or chart.
Future<void> openCollectionBatchPage(
  BuildContext context, {
  required MusicPlaylist playlist,
  required List<RemoteTrack> songs,
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => CollectionBatchPage(playlist: playlist, songs: songs),
    ),
  );
}

class CollectionBatchPage extends StatefulWidget {
  const CollectionBatchPage({
    super.key,
    required this.playlist,
    required this.songs,
  });

  final MusicPlaylist playlist;
  final List<RemoteTrack> songs;

  @override
  State<CollectionBatchPage> createState() => _CollectionBatchPageState();
}

class _CollectionBatchPageState extends State<CollectionBatchPage> {
  final Set<int> _selected = {};

  bool get _allSelected =>
      widget.songs.isNotEmpty && _selected.length == widget.songs.length;

  List<RemoteTrack> get _selectedTracks => [
    for (var i = 0; i < widget.songs.length; i++)
      if (_selected.contains(i)) widget.songs[i],
  ];

  void _toggle(int index) {
    setState(() {
      if (!_selected.add(index)) _selected.remove(index);
    });
  }

  void _toggleAll() {
    setState(() {
      if (_allSelected) {
        _selected.clear();
      } else {
        _selected.addAll(List.generate(widget.songs.length, (index) => index));
      }
    });
  }

  Future<void> _runAction(
    Future<void> Function(List<RemoteTrack>) action,
  ) async {
    final tracks = _selectedTracks;
    if (tracks.isEmpty) return;
    await action(tracks);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final caps = widget.playlist.capabilities;
    final enabled = _selected.isNotEmpty;
    final hasActions = caps.canEnqueue || caps.canImport || caps.canDownload;
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: const Text('批量操作'),
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: '返回',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: _toggleAll,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Checkbox(
                              value: _allSelected,
                              onChanged: (_) => _toggleAll(),
                            ),
                            Text(
                              '全选',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '已选择 ${_selected.length} / ${widget.songs.length} 首',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: widget.songs.isEmpty
                    ? Center(
                        child: Text(
                          '没有可操作的曲目',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: widget.songs.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) =>
                            _trackRow(context, index),
                      ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: hasActions
          ? SafeArea(
              top: false,
              child: Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(
                    top: BorderSide(
                      color: theme.dividerColor.withValues(alpha: .7),
                    ),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(16, 9, 16, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      enabled
                          ? '将对已勾选的 ${_selected.length} 首曲目执行操作'
                          : '请先勾选要操作的曲目',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: enabled
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                        fontWeight: enabled ? FontWeight.w600 : null,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (caps.canEnqueue)
                          Expanded(
                            child: _actionButton(
                              context,
                              icon: Icons.queue_music_rounded,
                              label: '入队',
                              onPressed: enabled
                                  ? () => _runAction(
                                      (tracks) =>
                                          enqueueRemoteTracks(context, tracks),
                                    )
                                  : null,
                            ),
                          ),
                        if (caps.canEnqueue &&
                            (caps.canImport || caps.canDownload))
                          const SizedBox(width: 8),
                        if (caps.canImport)
                          Expanded(
                            child: _actionButton(
                              context,
                              icon: Icons.playlist_add_rounded,
                              label: '导入',
                              onPressed: enabled
                                  ? () => _runAction(
                                      (tracks) => importRemoteCollection(
                                        context,
                                        name: widget.playlist.title,
                                        tracks: tracks,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        if (caps.canImport && caps.canDownload)
                          const SizedBox(width: 8),
                        if (caps.canDownload)
                          Expanded(
                            child: _actionButton(
                              context,
                              icon: Icons.download_rounded,
                              label: '下载',
                              onPressed: enabled
                                  ? () => _runAction(
                                      (tracks) =>
                                          downloadRemoteTracks(context, tracks),
                                    )
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _trackRow(BuildContext context, int index) {
    final theme = Theme.of(context);
    final track = widget.songs[index];
    final selected = _selected.contains(index);
    final subtitle = [
      track.artist,
      track.album,
    ].where((value) => value.trim().isNotEmpty).join(' · ');
    return Material(
      color: selected
          ? theme.colorScheme.primaryContainer.withValues(alpha: .45)
          : Colors.transparent,
      child: InkWell(
        onTap: () => _toggle(index),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 7, 16, 7),
          child: Row(
            children: [
              Checkbox(value: selected, onChanged: (_) => _toggle(index)),
              QilvCoverArt(
                seed: track.id.isNotEmpty ? track.id : track.name,
                size: 44,
                radius: 11,
                coverUrl: track.cover,
                source: track.source,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (track.duration > 0)
                Text(
                  _durationLabel(track.duration),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
  }) {
    return FilledButton.tonalIcon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }

  String _durationLabel(int seconds) {
    if (seconds <= 0) return '';
    final minutes = seconds ~/ 60;
    final remain = seconds % 60;
    return '$minutes:${remain.toString().padLeft(2, '0')}';
  }
}
