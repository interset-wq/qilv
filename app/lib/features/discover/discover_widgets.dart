import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../core/playback_source.dart';
import '../shared/mobile_ui.dart';
import '../shared/playlist_locate.dart';
import '../shared/source_logo.dart';
import '../shared/qilv_layout.dart';
import '../shared/cover_art.dart';
import '../shell/shell_navigation.dart';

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
  final List<MusicSource> sources;
  final Set<String> selectedSourceIds;
  final void Function(String sourceId, bool selected) onToggleSource;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (compact) return _compactPanel(context, theme);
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
                    hintText: '搜索歌名、歌手或专辑，或粘贴分享链接',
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
                      sourceId: sources[i].id,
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
                    sourceId: source.id,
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
        ],
      ),
    );
  }

  Widget _compactPanel(BuildContext context, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        QilvTaobaoSearchBox(
          controller: query,
          hintText: '搜索歌曲，或粘贴分享链接',
          searching: searching,
          onSubmitted: (_) => onSearch(),
        ),
        const SizedBox(height: 8),
        QilvElasticTabs(
          labels: [for (final kind in SearchKind.values) kind.label],
          selectedIndex: searchKind.index,
          onSelected: (index) => onSearchKindChanged(SearchKind.values[index]),
          height: 38,
          fontSize: 13.5,
        ),
        if (recentQueries.isNotEmpty) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: recentQueries.length,
              separatorBuilder: (_, _) => const SizedBox(width: 7),
              itemBuilder: (_, index) => QilvMobilePill(
                label: recentQueries[index],
                icon: index == 0 ? Icons.history_rounded : null,
                selected: false,
                onTap: () => onPickRecent(recentQueries[index]),
              ),
            ),
          ),
        ],
        if (sources.isNotEmpty) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: sources.length,
              separatorBuilder: (_, _) => const SizedBox(width: 7),
              itemBuilder: (_, index) {
                final source = sources[index];
                return QilvSourcePill(
                  label: source.name,
                  sourceId: source.id,
                  compact: true,
                  selected: selectedSourceIds.contains(source.id),
                  onTap: () => onToggleSource(
                    source.id,
                    !selectedSourceIds.contains(source.id),
                  ),
                );
              },
            ),
          ),
        ],
      ],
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
  const RemoteTrackRow({
    super.key,
    required this.track,
    required this.onTap,
    this.sourceLabel = '',
  });

  final RemoteTrack track;
  final VoidCallback onTap;
  final String sourceLabel;

  @override
  Widget build(BuildContext context) {
    return CurrentTrackMatcher(
      matches: (player) => isCurrentRemoteTrack(player.current, track),
      builder: (context, highlighted) => _buildRow(context, highlighted),
    );
  }

  Widget _buildRow(BuildContext context, bool highlighted) {
    final theme = Theme.of(context);
    final seed = track.id.isNotEmpty ? track.id : track.name;
    final cover = QilvCoverArt(
      seed: seed,
      size: 46,
      radius: 12,
      coverUrl: track.cover,
      source: track.source,
    );
    final subtitle = [
      track.artist,
      if (sourceLabel.isNotEmpty) sourceLabel,
      track.album,
    ].where((value) => value.isNotEmpty).join(' · ');
    return Material(
      color: highlighted
          ? theme.colorScheme.primaryContainer.withValues(alpha: .55)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
          child: Row(
            children: [
              cover,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      track.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 14.5,
                        fontWeight: highlighted
                            ? FontWeight.w700
                            : FontWeight.w600,
                        height: 1.25,
                        color: highlighted ? theme.colorScheme.primary : null,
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
              if (track.isVip)
                Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    'VIP',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
              const SizedBox(width: 2),
              Icon(
                highlighted
                    ? Icons.graphic_eq_rounded
                    : Icons.more_horiz_rounded,
                size: highlighted ? 18 : 20,
                color: highlighted
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant.withValues(alpha: .7),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Remote playlist card styled as a borderless album tile for mobile grids.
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
    final seed = playlist.id.isNotEmpty ? playlist.id : playlist.name;
    var sourceName = playlist.source;
    if (sourceName.isNotEmpty) {
      try {
        final online = context.read<OnlineController>();
        sourceName = online.sourceById(sourceName)?.name ?? sourceName;
      } catch (_) {
        // Cards can render in isolated previews/tests without online state.
      }
    }
    final subtitle = [
      if (playlist.creator.isNotEmpty) playlist.creator,
      if (sourceName.isNotEmpty) sourceName,
    ].join(' · ');
    return Semantics(
      button: true,
      label: playlist.name,
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      QilvCoverArt(
                        seed: seed,
                        size: 120,
                        width: double.infinity,
                        radius: 16,
                        coverUrl: playlist.cover,
                        source: playlist.source,
                      ),
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .48),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            size: 19,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  playlist.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared source badge used in Discover headers and sources.
class SourceMark extends StatelessWidget {
  const SourceMark({
    super.key,
    required this.label,
    this.sourceId = '',
    this.size = 24,
  });

  final String label;
  final String sourceId;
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
      child: QilvSourceLogo(
        source: sourceId.isNotEmpty ? sourceId : label,
        size: size * .64,
        color: theme.colorScheme.primary,
        fallback: Text(
          initial,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: size * .45,
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

/// Bordered shortcut tile used by the desktop Discover overview.
class OnlineShortcutCard extends StatelessWidget {
  const OnlineShortcutCard({
    super.key,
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
    return Material(
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: theme.dividerColor),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 61),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 17, color: theme.colorScheme.primary),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact entry to the synced lyrics screen kept outside the online top tabs.
class DiscoverLyricsEntry extends StatelessWidget {
  const DiscoverLyricsEntry({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => ShellScope.of(context).navigate(ShellScreen.lyrics),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: 14,
            vertical: compact ? 11 : 14,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: .48,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: .45),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.lyrics_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '同步歌词',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '查看当前曲目的原文、翻译与罗马音',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal provider chips for a multi-source Discover feed section.
class DiscoverSourceFilter extends StatelessWidget {
  const DiscoverSourceFilter({
    super.key,
    required this.sources,
    required this.selectedSourceId,
    required this.onSelected,
  });

  final List<MusicSource> sources;
  final String selectedSourceId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    if (sources.length <= 1) return const SizedBox.shrink();
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          QilvMobilePill(
            label: '全部',
            selected: selectedSourceId == 'all',
            onTap: () => onSelected('all'),
          ),
          for (final source in sources) ...[
            const SizedBox(width: 7),
            QilvSourcePill(
              label: source.name,
              sourceId: source.id,
              compact: true,
              selected: selectedSourceId == source.id,
              onTap: () => onSelected(source.id),
            ),
          ],
        ],
      ),
    );
  }
}
