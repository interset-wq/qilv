import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/discovery_controller.dart';
import '../../core/models.dart';

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<DiscoveryController>(
      builder: (context, discovery, _) => Padding(
        padding: EdgeInsets.fromLTRB(
          MediaQuery.sizeOf(context).width > 900 ? 36 : 20,
          28,
          MediaQuery.sizeOf(context).width > 900 ? 36 : 20,
          12,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('去外面的曲库找找', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text(
              '跨源搜索由 music-lib 提供。搜索结果会保留各音源自己的顺序和信息。',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 22),
            _searchBox(context, discovery),
            const SizedBox(height: 12),
            _sources(context, discovery),
            if (discovery.error != null) _error(context, discovery.error!),
            const SizedBox(height: 14),
            Expanded(child: _results(context, discovery)),
          ],
        ),
      ),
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

  Widget _sources(BuildContext context, DiscoveryController discovery) {
    if (discovery.sources.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final source in discovery.sources)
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

  Widget _results(BuildContext context, DiscoveryController discovery) {
    if (discovery.searching && discovery.groups.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (discovery.groups.isEmpty) {
      return Center(
        child: Text(
          '搜索结果会按音源分组显示。',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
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
                Text(
                  group.error.isNotEmpty
                      ? group.error
                      : '${group.tracks.length} 首',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: group.error.isNotEmpty
                        ? Theme.of(context).colorScheme.error
                        : Theme.of(context).colorScheme.onSurfaceVariant,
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
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(11),
        ),
        child: const Icon(Icons.music_note_rounded, size: 19),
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
      trailing: const Icon(Icons.open_in_new_rounded, size: 17),
      onTap: () => _showInfo(context, track),
    );
  }

  void _showInfo(BuildContext context, RemoteTrack track) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(track.name, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text('${track.artist} · ${track.album}'.trim()),
              const SizedBox(height: 16),
              Text(
                '来源：${track.source}。此版本用于发现与筛选结果；播放和下载能力将按音源授权及可用接口逐步接入。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
