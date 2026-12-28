import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/discovery_controller.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import 'online_dialogs.dart';
import 'remote_track_sheet.dart';

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  final _query = TextEditingController();
  final _link = TextEditingController();
  bool _importingLink = false;
  String? _linkError;
  bool _loadingHot = false;
  String? _hotError;
  List<RemoteTrack> _hotSongs = const [];
  String? _hotSource;
  bool _loadingCategories = false;
  String? _categoryError;
  List<PlaylistCategory> _categories = const [];
  PlaylistCategory? _selectedCategory;
  bool _loadingPlaylists = false;
  String? _playlistError;
  List<RemotePlaylist> _playlists = const [];

  @override
  void dispose() {
    _query.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _loadHotSongs({String? source}) async {
    final discovery = context.read<DiscoveryController>();
    final online = context.read<OnlineController>();
    final picked =
        source ??
        (discovery.selectedSourceIds.isNotEmpty
            ? discovery.selectedSourceIds.first
            : (discovery.sources.isNotEmpty
                  ? discovery.sources.first.id
                  : null));
    if (picked == null || _loadingHot) return;
    setState(() {
      _loadingHot = true;
      _hotError = null;
      _hotSource = picked;
    });
    try {
      final songs = await online.api.sourceHotSongs(picked);
      if (!mounted) return;
      setState(() => _hotSongs = songs);
    } catch (e) {
      if (!mounted) return;
      setState(() => _hotError = e.toString());
    } finally {
      if (mounted) setState(() => _loadingHot = false);
    }
  }

  String? _pickSource(DiscoveryController discovery) {
    if (discovery.selectedSourceIds.isNotEmpty) {
      return discovery.selectedSourceIds.first;
    }
    if (discovery.sources.isNotEmpty) {
      return discovery.sources.first.id;
    }
    return null;
  }

  Future<void> _loadCategories({String? source}) async {
    final discovery = context.read<DiscoveryController>();
    final online = context.read<OnlineController>();
    final picked = source ?? _pickSource(discovery);
    if (picked == null || _loadingCategories) return;
    setState(() {
      _loadingCategories = true;
      _categoryError = null;
      _hotSource = picked;
    });
    try {
      final items = await online.api.sourcePlaylistCategories(picked);
      if (!mounted) return;
      setState(() {
        _categories = items;
        _selectedCategory = items.isNotEmpty ? items.first : null;
      });
      if (items.isNotEmpty) {
        await _loadCategoryPlaylists(category: items.first, source: picked);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _categoryError = e.toString());
    } finally {
      if (mounted) setState(() => _loadingCategories = false);
    }
  }

  Future<void> _loadCategoryPlaylists({
    PlaylistCategory? category,
    String? source,
  }) async {
    final discovery = context.read<DiscoveryController>();
    final online = context.read<OnlineController>();
    final picked = source ?? _pickSource(discovery);
    if (picked == null || _loadingPlaylists) return;
    setState(() {
      _loadingPlaylists = true;
      _playlistError = null;
      _selectedCategory = category ?? _selectedCategory;
    });
    try {
      final items = await online.api.sourceCategoryPlaylists(
        picked,
        categoryId: (category ?? _selectedCategory)?.id ?? '',
      );
      if (!mounted) return;
      setState(() => _playlists = items);
    } catch (e) {
      if (!mounted) return;
      setState(() => _playlistError = e.toString());
    } finally {
      if (mounted) setState(() => _loadingPlaylists = false);
    }
  }

  Future<void> _saveRemotePlaylist(
    RemotePlaylist playlist,
    List<RemoteTrack> tracks,
  ) async {
    final online = context.read<OnlineController>();
    final messenger = ScaffoldMessenger.of(context);
    final name = playlist.name.trim().isEmpty
        ? 'Imported playlist'
        : playlist.name.trim();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save playlist'),
        content: Text(
          'Create local playlist "$name"? (${tracks.length} tracks will be queued for download)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save & download'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await online.api.createPlaylist(name);
      await _downloadTracks(tracks);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('Playlist "$name" saved')));
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _downloadTracks(List<RemoteTrack> tracks) async {
    final online = context.read<OnlineController>();
    final messenger = ScaffoldMessenger.of(context);
    int ok = 0;
    int fail = 0;
    for (final track in tracks.take(50)) {
      try {
        await online.api.createDownload(
          source: track.source,
          track: track,
          quality: 'standard',
        );
        ok++;
      } catch (_) {
        fail++;
      }
    }
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Download queued: $ok${fail > 0 ? ', failed: $fail' : ''}',
        ),
      ),
    );
  }

  Future<void> _openRemotePlaylist(RemotePlaylist playlist) async {
    final online = context.read<OnlineController>();
    final source = playlist.source.isNotEmpty
        ? playlist.source
        : (_pickSource(context.read<DiscoveryController>()) ?? '');
    if (source.isEmpty) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final songs = await online.api.sourcePlaylistSongs(source, playlist.id);
      if (!mounted) return;
      Navigator.of(context).pop();
      if (songs.isEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Playlist is empty')));
        return;
      }
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.7,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              itemCount: songs.length + 1,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            playlist.name,
                            style: Theme.of(sheetContext).textTheme.titleMedium,
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            Navigator.of(sheetContext).pop();
                            await _saveRemotePlaylist(playlist, songs);
                          },
                          child: const Text('Save'),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            Navigator.of(sheetContext).pop();
                            await _downloadTracks(songs);
                          },
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: const Text('Download'),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${songs.length}',
                          style: Theme.of(sheetContext).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  );
                }
                final track = songs[index - 1];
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
                    Navigator.of(sheetContext).pop();
                    showRemoteTrackSheet(context, track);
                  },
                );
              },
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _importLink() async {
    final link = _link.text.trim();
    if (link.isEmpty || _importingLink) return;
    setState(() {
      _importingLink = true;
      _linkError = null;
    });
    try {
      final api = context.read<OnlineController>().api;
      final tracks = await api.parseSourceLink(link);
      if (!mounted) return;
      if (tracks.isEmpty) {
        setState(() => _linkError = 'No tracks found for this link.');
      } else if (tracks.length == 1) {
        await showRemoteTrackSheet(context, tracks.first);
      } else {
        await showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (sheetContext) => SafeArea(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              itemCount: tracks.length + 1,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Imported ${tracks.length} tracks',
                            style: Theme.of(sheetContext).textTheme.titleMedium,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            Navigator.of(sheetContext).pop();
                            await _downloadTracks(tracks);
                          },
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: const Text('Download all'),
                        ),
                      ],
                    ),
                  );
                }
                final track = tracks[index - 1];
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
                    Navigator.of(sheetContext).pop();
                    showRemoteTrackSheet(context, track);
                  },
                );
              },
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _linkError = e.toString());
    } finally {
      if (mounted) setState(() => _importingLink = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<DiscoveryController, OnlineController>(
      builder: (context, discovery, online, _) => Padding(
        padding: EdgeInsets.fromLTRB(
          MediaQuery.sizeOf(context).width > 900 ? 36 : 20,
          28,
          MediaQuery.sizeOf(context).width > 900 ? 36 : 20,
          12,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '去外面的曲库找找',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '跨源搜索由 music-lib 提供，搜索结果会保留各音源自己的顺序、元数据和错误。',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: '在线与音源设置',
                  onPressed: () => showSourceSettingsSheet(context),
                  icon: const Icon(Icons.cloud_outlined),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _onlineBanner(context, online),
            const SizedBox(height: 14),
            _searchBox(context, discovery),
            if (discovery.recentQueries.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 34,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: discovery.recentQueries.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final q = discovery.recentQueries[i];
                    return ActionChip(
                      label: Text(q),
                      onPressed: () {
                        _query.text = q;
                        context.read<DiscoveryController>().search(q);
                      },
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 10),
            _linkImport(context),
            const SizedBox(height: 12),
            _sources(context, discovery, online),
            if (discovery.error != null) _error(context, discovery.error!),
            if (online.error != null && !online.online.enabled)
              _error(context, online.error!),
            const SizedBox(height: 14),
            Expanded(child: _results(context, discovery)),
          ],
        ),
      ),
    );
  }

  Widget _onlineBanner(BuildContext context, OnlineController online) {
    final theme = Theme.of(context);
    if (online.online.enabled) {
      return Row(
        children: [
          Icon(
            Icons.verified_user_outlined,
            size: 17,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '在线播放与下载已开启；仅用于你有权访问的内容。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            onPressed: () => showSourceSettingsSheet(context),
            child: const Text('管理音源'),
          ),
        ],
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_outline_rounded, size: 19),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '在线播放、歌词与下载未开启；开启前需阅读并同意使用说明。搜索仍可使用。',
              style: theme.textTheme.bodySmall,
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            onPressed: () => showOnlineConsentDialog(context, online),
            child: const Text('查看说明'),
          ),
        ],
      ),
    );
  }

  Widget _linkImport(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _link,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _importLink(),
                decoration: const InputDecoration(
                  hintText: 'Paste a song/playlist/album link to import',
                  prefixIcon: Icon(Icons.link_rounded),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(
              onPressed: _importingLink ? null : _importLink,
              child: _importingLink
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Open'),
            ),
          ],
        ),
        if (_linkError != null) ...[
          const SizedBox(height: 6),
          Text(
            _linkError!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }

  Widget _searchBox(BuildContext context, DiscoveryController discovery) {
    return TextField(
      controller: _query,
      textInputAction: TextInputAction.search,
      onSubmitted: (value) => discovery.search(value),
      decoration: InputDecoration(
        hintText: '搜索歌名、歌手或专辑',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: IconButton(
          tooltip: '搜索',
          onPressed: discovery.searching
              ? null
              : () => discovery.search(_query.text),
          icon: discovery.searching
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.arrow_forward_rounded),
        ),
      ),
    );
  }

  Widget _sources(
    BuildContext context,
    DiscoveryController discovery,
    OnlineController online,
  ) {
    final sources = online.sources.isNotEmpty
        ? online.sources.where((source) => source.search).toList()
        : discovery.sources;
    if (sources.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final source in sources)
          FilterChip(
            label: Text(source.name),
            selected: discovery.selectedSourceIds.contains(source.id),
            onSelected: (selected) =>
                discovery.toggleSource(source.id, selected),
          ),
      ],
    );
  }

  Widget _error(BuildContext context, String error) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(error),
    );
  }

  Widget _browseSection(BuildContext context, DiscoveryController discovery) {
    final theme = Theme.of(context);
    final sourceName =
        _hotSource ??
        (discovery.selectedSourceIds.isNotEmpty
            ? discovery.selectedSourceIds.first
            : null);
    return ListView(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Hot songs / charts',
                style: theme.textTheme.titleSmall,
              ),
            ),
            TextButton.icon(
              onPressed: _loadingHot ? null : () => _loadHotSongs(),
              icon: _loadingHot
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded, size: 18),
              label: Text(_hotSongs.isEmpty ? 'Load' : 'Refresh'),
            ),
          ],
        ),
        if (sourceName != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Source: $sourceName',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (_hotError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _hotError!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Playlists / categories',
                style: theme.textTheme.titleSmall,
              ),
            ),
            TextButton.icon(
              onPressed: _loadingCategories ? null : () => _loadCategories(),
              icon: _loadingCategories
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.grid_view_rounded, size: 18),
              label: Text(_categories.isEmpty ? 'Load' : 'Refresh'),
            ),
          ],
        ),
        if (_categoryError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _categoryError!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        if (_categories.isNotEmpty)
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final c = _categories[i];
                final selected = _selectedCategory?.id == c.id;
                return ChoiceChip(
                  label: Text(c.name),
                  selected: selected,
                  onSelected: (_) => _loadCategoryPlaylists(category: c),
                );
              },
            ),
          ),
        if (_playlistError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _playlistError!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        if (_loadingPlaylists)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (!_loadingPlaylists && _playlists.isNotEmpty)
          ..._playlists
              .take(20)
              .map(
                (p) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.queue_music_rounded),
                  title: Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    p.creator.isNotEmpty ? p.creator : p.source,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _openRemotePlaylist(p),
                ),
              ),
        const SizedBox(height: 12),
        Text('Hot songs', style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        if (!_loadingHot && _hotSongs.isEmpty && _hotError == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text(
                'Load hot songs from the selected source, or search above.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        for (final track in _hotSongs) _remoteTrack(context, track),
      ],
    );
  }

  Widget _results(BuildContext context, DiscoveryController discovery) {
    if (discovery.searching && discovery.groups.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (discovery.groups.isEmpty) {
      return _browseSection(context, discovery);
    }
    return ListView(
      children: [
        for (final group in discovery.groups) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 8),
            child: Row(
              children: [
                Text(group.name, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    group.error.isNotEmpty
                        ? group.error
                        : '${group.tracks.length} 首',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: group.error.isNotEmpty
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (group.tracks.isEmpty && group.error.isEmpty)
            const ListTile(dense: true, title: Text('这个音源没有匹配结果')),
          for (final track in group.tracks) _remoteTrack(context, track),
          const Divider(height: 20),
        ],
      ],
    );
  }

  Widget _remoteTrack(BuildContext context, RemoteTrack track) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: SizedBox(
          width: 40,
          height: 40,
          child: track.cover.isNotEmpty
              ? Image.network(
                  track.cover,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    color: theme.colorScheme.secondaryContainer,
                    alignment: Alignment.center,
                    child: const Icon(Icons.music_note_rounded, size: 19),
                  ),
                )
              : Container(
                  color: theme.colorScheme.secondaryContainer,
                  alignment: Alignment.center,
                  child: const Icon(Icons.music_note_rounded, size: 19),
                ),
        ),
      ),
      title: Text(track.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          track.artist,
          track.album,
        ].where((value) => value.isNotEmpty).join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (track.isVip)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: theme.colorScheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'VIP',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onTertiaryContainer,
                ),
              ),
            ),
          const SizedBox(width: 4),
          const Icon(Icons.more_horiz_rounded, size: 19),
        ],
      ),
      onTap: () => showRemoteTrackSheet(context, track),
    );
  }
}
