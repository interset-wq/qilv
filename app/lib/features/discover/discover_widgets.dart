import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../theme/qilv_art.dart';
import '../shared/qilv_layout.dart';

/// Source information aside shown beside result groups on wide screens.
class DiscoverResultAside extends StatelessWidget {
  const DiscoverResultAside({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: .58),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.shield_outlined,
            size: 20,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 12),
          Text(
            '来源信息，完整保留',
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSecondaryContainer,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            '不同平台可能提供不同的专辑、版本或艺人信息。'
            '栖律会按来源分组呈现，不把它们混成一个结果。',
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              height: 1.7,
            ),
          ),
        ],
      ),
    );
  }
}

/// Search, recent queries, source pills, and link import in one panel.
class DiscoverSearchPanel extends StatelessWidget {
  const DiscoverSearchPanel({
    super.key,
    required this.query,
    required this.searching,
    required this.onSearch,
    required this.searchKind,
    required this.onSearchKindChanged,
    required this.recentQueries,
    required this.onPickRecent,
    this.link,
    this.importingLink = false,
    this.linkError,
    this.onImportLink,
    this.showLinkImport = true,
    required this.sources,
    required this.selectedSourceIds,
    required this.onToggleSource,
    required this.compact,
  });

  final TextEditingController query;
  final bool searching;
  final VoidCallback onSearch;
  final SearchKind searchKind;
  final ValueChanged<SearchKind> onSearchKindChanged;
  final List<String> recentQueries;
  final ValueChanged<String> onPickRecent;
  final TextEditingController? link;
  final bool importingLink;
  final String? linkError;
  final VoidCallback? onImportLink;
  final bool showLinkImport;
  final List<MusicSource> sources;
  final Set<String> selectedSourceIds;
  final void Function(String sourceId, bool selected) onToggleSource;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return QilvPanel(
      padding: EdgeInsets.all(compact ? 14 : 22),
      radius: 17,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: query,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (value) => onSearch(),
                  decoration: const InputDecoration(
                    hintText: '搜索歌名、歌手或专辑',
                    prefixIcon: Icon(Icons.search_rounded, size: 20),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: searching ? null : onSearch,
                style: FilledButton.styleFrom(
                  minimumSize: Size(0, compact ? 42 : 48),
                  padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 18),
                ),
                child: searching
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('搜索'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '搜索类型',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
              ),
              for (final kind in SearchKind.values)
                ChoiceChip(
                  label: Text(kind.label),
                  selected: searchKind == kind,
                  onSelected: (_) => onSearchKindChanged(kind),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
            ],
          ),
          if (recentQueries.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '最近：',
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                ),
                for (final item in recentQueries)
                  ActionChip(
                    label: Text(item),
                    onPressed: () => onPickRecent(item),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          if (compact)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < sources.length; i++) ...[
                    if (i > 0) const SizedBox(width: 7),
                    QilvSourcePill(
                      label: sources[i].name,
                      selected: selectedSourceIds.contains(sources[i].id),
                      onTap: () => onToggleSource(
                        sources[i].id,
                        !selectedSourceIds.contains(sources[i].id),
                      ),
                      compact: true,
                    ),
                  ],
                ],
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '搜索来源',
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                ),
                for (final source in sources)
                  QilvSourcePill(
                    label: source.name,
                    selected: selectedSourceIds.contains(source.id),
                    onTap: () => onToggleSource(
                      source.id,
                      !selectedSourceIds.contains(source.id),
                    ),
                    compact: false,
                  ),
              ],
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.shield_outlined,
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '只搜索你选中的音源，结果信息由各音源提供。',
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                ),
              ),
            ],
          ),
          if (showLinkImport && link != null) ...[
            Divider(height: compact ? 24 : 30, color: theme.dividerColor),
            Text(
              '粘贴分享链接',
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: link,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => onImportLink?.call(),
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: '粘贴歌曲、歌单或专辑链接',
                      prefixIcon: Icon(Icons.link_rounded, size: 19),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: importingLink ? null : onImportLink,
                  style: FilledButton.styleFrom(
                    minimumSize: Size(0, compact ? 40 : 46),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  child: importingLink
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('解析'),
                ),
              ],
            ),
            if (linkError != null) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  linkError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Online playback consent status strip.
class DiscoverOnlineBanner extends StatelessWidget {
  const DiscoverOnlineBanner({
    super.key,
    required this.enabled,
    required this.onManage,
    required this.onEnable,
  });

  final bool enabled;
  final VoidCallback onManage;
  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (enabled) {
      return QilvNoteCard(
        icon: Icons.verified_user_outlined,
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '在线播放与下载已开启；仅用于你有权访问的内容。',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
              ),
            ),
            TextButton(onPressed: onManage, child: const Text('管理音源')),
          ],
        ),
      );
    }
    return QilvNoteCard(
      icon: Icons.lock_outline_rounded,
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '在线播放、歌词与下载未开启；开启前需阅读并同意使用说明。搜索仍可使用。',
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            onPressed: onEnable,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: const Text('查看说明'),
          ),
        ],
      ),
    );
  }
}

/// Single remote track row used by search groups, hot songs, and sheets.
class RemoteTrackRow extends StatelessWidget {
  const RemoteTrackRow({super.key, required this.track, required this.onTap});

  final RemoteTrack track;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cover = track.cover.isNotEmpty
        ? ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Image.network(
              track.cover,
              width: 36,
              height: 36,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => QilvCoverTile(
                seed: track.id.isNotEmpty ? track.id : track.name,
                size: 36,
              ),
            ),
          )
        : QilvCoverTile(
            seed: track.id.isNotEmpty ? track.id : track.name,
            size: 36,
          );
    final subtitle = [
      track.artist,
      track.album,
    ].where((value) => value.isNotEmpty).join(' · ');
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
      minLeadingWidth: 36,
      horizontalTitleGap: 11,
      leading: cover,
      title: Text(
        track.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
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
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onTertiaryContainer,
                ),
              ),
            ),
          const SizedBox(width: 4),
          Icon(
            Icons.more_horiz_rounded,
            size: 19,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}

/// Remote playlist card styled after the design's discovery playlist tiles.
class RemotePlaylistCard extends StatelessWidget {
  const RemotePlaylistCard({
    super.key,
    required this.playlist,
    required this.onTap,
  });

  final RemotePlaylist playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cover = playlist.cover.isNotEmpty
        ? Image.network(
            playlist.cover,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => QilvCoverTile(
              seed: playlist.id.isNotEmpty ? playlist.id : playlist.name,
              size: 91,
              width: double.infinity,
              icon: Icons.queue_music_rounded,
            ),
          )
        : QilvCoverTile(
            seed: playlist.id.isNotEmpty ? playlist.id : playlist.name,
            size: 91,
            width: double.infinity,
            icon: Icons.queue_music_rounded,
          );
    return Material(
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: theme.dividerColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(
                  height: 91,
                  width: double.infinity,
                  child: cover,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                playlist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                [
                  if (playlist.creator.isNotEmpty) playlist.creator,
                  if (playlist.source.isNotEmpty) playlist.source,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared source badge used in Discover headers and sources.
class SourceMark extends StatelessWidget {
  const SourceMark({super.key, required this.label, this.size = 24});

  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trimmed = label.trim();
    final initial = trimmed.isEmpty ? '音' : trimmed.substring(0, 1);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(size * .3),
      ),
      child: Text(
        initial,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: size * .45,
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}
