import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../discover/online_dialogs.dart';
import '../discover/remote_track_sheet.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'online_common.dart';
import 'rankings_mobile.dart';
import '../shared/cover_art.dart';

class RankingsPage extends StatefulWidget {
  const RankingsPage({super.key});

  @override
  State<RankingsPage> createState() => _RankingsPageState();
}

class _RankingsPageState extends State<RankingsPage> {
  String? _source;
  List<RemoteTopList> _topLists = const [];
  RemoteTopList? _selected;
  List<RemoteTrack> _songs = const [];
  bool _loadingLists = false;
  bool _loadingSongs = false;
  String? _error;
  String? _songsError;
  bool _initialized = false;
  int _listsRequest = 0;
  int _songsRequest = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final online = context.watch<OnlineController>();
    if (_initialized || !online.online.enabled || online.sources.isEmpty) {
      return;
    }
    _initialized = true;
    final source = _firstRankingSource(online.sources);
    if (source != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _selectSource(source),
      );
    }
  }

  String? _firstRankingSource(List<MusicSource> sources) {
    for (final source in sources) {
      if (source.capabilities?.ranking == true && source.search) {
        return source.id;
      }
    }
    return null;
  }

  Future<void> _selectSource(String sourceId) async {
    final request = ++_listsRequest;
    _songsRequest++;
    setState(() {
      _source = sourceId;
      _loadingLists = true;
      _error = null;
      _topLists = const [];
      _selected = null;
      _songs = const [];
      _songsError = null;
      _loadingSongs = false;
    });
    final online = context.read<OnlineController>();
    try {
      final lists = await online.api.sourceTopLists(
        sourceId,
        cookie: online.cookieFor(sourceId),
      );
      if (!mounted || request != _listsRequest) return;
      setState(() {
        _topLists = lists;
        _selected = lists.isNotEmpty ? lists.first : null;
      });
      if (lists.isNotEmpty) {
        unawaited(_loadSongs(lists.first.id));
      }
    } on ApiException catch (exception) {
      if (mounted && request == _listsRequest) {
        setState(() => _error = exception.friendlyMessage);
      }
    } catch (exception) {
      if (mounted && request == _listsRequest) {
        setState(() => _error = '$exception');
      }
    } finally {
      if (mounted && request == _listsRequest) {
        setState(() => _loadingLists = false);
      }
    }
  }

  Future<void> _loadSongs(String listId) async {
    final source = _source;
    if (source == null) return;
    final request = ++_songsRequest;
    setState(() {
      _loadingSongs = true;
      _songsError = null;
    });
    final online = context.read<OnlineController>();
    try {
      final songs = await online.api.sourceTopListSongs(
        source,
        listId,
        cookie: online.cookieFor(source),
      );
      if (!mounted || request != _songsRequest) return;
      setState(() => _songs = songs);
    } on ApiException catch (exception) {
      if (mounted && request == _songsRequest) {
        setState(() => _songsError = exception.friendlyMessage);
      }
    } catch (exception) {
      if (mounted && request == _songsRequest) {
        setState(() => _songsError = '$exception');
      }
    } finally {
      if (mounted && request == _songsRequest) {
        setState(() => _loadingSongs = false);
      }
    }
  }

  void _selectList(RemoteTopList list) {
    if (_selected?.id == list.id) return;
    setState(() {
      _selected = list;
      _songs = const [];
    });
    _loadSongs(list.id);
  }

  Future<void> _refresh(OnlineController online) async {
    if (_source != null) {
      _initialized = true;
      await _selectSource(_source!);
      return;
    }
    final source = _firstRankingSource(online.sources);
    if (source != null) await _selectSource(source);
  }

  @override
  Widget build(BuildContext context) {
    final online = context.watch<OnlineController>();
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 620;
    final horizontal = width > 900 ? 36.0 : (compact ? 16.0 : 24.0);
    final rankingSources = online.sources
        .where((source) => source.capabilities?.ranking == true)
        .toList();
    final enabled = online.online.enabled;
    if (compact) {
      return MobileRankingsView(
        sources: rankingSources,
        selectedSource: _source,
        topLists: _topLists,
        selectedList: _selected,
        songs: _songs,
        loadingLists: _loadingLists,
        loadingSongs: _loadingSongs,
        error: _error,
        songsError: _songsError,
        enabled: enabled,
        onEnable: () => showOnlineConsentDialog(context, online),
        onSelectSource: _selectSource,
        onRefresh: () => _refresh(online),
        onSelectList: _selectList,
        onRetrySongs: () {
          final list = _selected;
          if (list != null) _loadSongs(list.id);
        },
      );
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(
        horizontal,
        compact ? 16 : 26,
        horizontal,
        24,
      ),
      children: [
        QilvPageHeader(
          eyebrow: '不必先想好要搜什么',
          title: '榜单与热歌',
          subtitle: '榜单按音源分别呈现。一个来源暂时不可用，不会影响其他来源或你的本地曲库。',
          trailing: OutlinedButton.icon(
            onPressed: _loadingLists || !enabled
                ? null
                : () => _refresh(online),
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: const Text('刷新'),
          ),
        ),
        const SizedBox(height: 14),
        if (!enabled) ...[
          QilvNoteCard(
            icon: Icons.lock_outline_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '榜单来自在线音源。开启在线功能并同意使用说明后，才会请求音源接口。',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontSize: 12),
                ),
                const SizedBox(height: 8),
                FilledButton.tonal(
                  onPressed: () => showOnlineConsentDialog(context, online),
                  child: const Text('查看说明并开启'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (rankingSources.isNotEmpty) ...[
          Wrap(
            spacing: 7,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '榜单来源',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(fontSize: 11),
              ),
              for (final source in rankingSources)
                QilvSourcePill(
                  label: source.name,
                  sourceId: source.id,
                  selected: _source == source.id,
                  onTap: enabled ? () => _selectSource(source.id) : () {},
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (_loadingLists && _topLists.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: QilvLoadingView(label: '正在读取榜单目录…'),
          )
        else if (_error != null)
          QilvErrorBanner(
            message: _error!,
            onRetry: _source == null
                ? () => _refresh(online)
                : () => _selectSource(_source!),
          )
        else if (enabled && _source == null && _topLists.isEmpty)
          const QilvEmptyState(
            icon: Icons.leaderboard_outlined,
            title: '当前没有支持榜单的音源',
            message: '接入更多支持榜单的音源后，榜单会按来源出现在这里。',
          )
        else if (_topLists.isNotEmpty)
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 850;
              final listPanel = QilvPanel(
                padding: const EdgeInsets.all(7),
                radius: 16,
                child: wide
                    ? Column(
                        children: [
                          for (final item in _topLists)
                            _rankChoice(context, item),
                        ],
                      )
                    : SizedBox(
                        height: 68,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _topLists.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 6),
                          itemBuilder: (_, index) => SizedBox(
                            width: 220,
                            child: _rankChoice(context, _topLists[index]),
                          ),
                        ),
                      ),
              );
              final detail = _detailPanel(context, compact);
              if (!wide) {
                return Column(
                  children: [listPanel, const SizedBox(height: 12), detail],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 240, child: listPanel),
                  const SizedBox(width: 15),
                  Expanded(child: detail),
                ],
              );
            },
          )
        else if (_source != null && !_loadingLists)
          const QilvEmptyState(
            icon: Icons.leaderboard_outlined,
            title: '这个音源暂未返回榜单',
            message: '可以切换其他来源，或稍后刷新。',
          ),
        const SizedBox(height: 13),
        const SourceNotice(
          label: '来源与排序',
          text: '曲目顺序和榜单说明来自所选音源。点击“播放榜单”后按当前来源能力逐首处理；不可播放的曲目会显示原因，不静默切换或降级。',
        ),
      ],
    );
  }

  Widget _rankChoice(BuildContext context, RemoteTopList item) {
    final theme = Theme.of(context);
    final active = _selected?.id == item.id;
    final sourceName =
        context.read<OnlineController>().sourceById(item.source)?.name ??
        item.source;
    final subtitle = [
      sourceName,
      if (item.updateFrequency.isNotEmpty) item.updateFrequency,
      if (item.trackCount > 0) '${item.trackCount} 首',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: active ? theme.colorScheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: () => _selectList(item),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Row(
              children: [
                _RankCover(
                  label: item.name,
                  source: item.cover,
                  sourceId: item.source,
                  size: 38,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: active
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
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

  Widget _detailPanel(BuildContext context, bool compact) {
    final theme = Theme.of(context);
    final list = _selected;
    if (list == null) {
      return const SizedBox.shrink();
    }
    final sourceName =
        context.read<OnlineController>().sourceById(list.source)?.name ??
        list.source;
    final meta = [
      sourceName,
      if (list.updateFrequency.isNotEmpty) list.updateFrequency,
      if (_songs.isNotEmpty) '${_songs.length} 首',
      if (list.description.isNotEmpty) list.description,
    ].join(' · ');
    return QilvPanel(
      padding: EdgeInsets.zero,
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                _RankCover(
                  label: list.name,
                  source: list.cover,
                  sourceId: list.source,
                  size: 46,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        list.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 17,
                          letterSpacing: -.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        meta,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _songs.isEmpty || _loadingSongs
                      ? null
                      : () => playRemoteTracks(context, _songs),
                  style: FilledButton.styleFrom(
                    minimumSize: Size(0, compact ? 38 : 38),
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 17),
                  label: const Text('播放榜单'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_loadingSongs)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: QilvLoadingView(label: '正在读取榜单曲目…'),
            )
          else if (_songsError != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: QilvErrorBanner(
                message: _songsError!,
                onRetry: () => _loadSongs(list.id),
              ),
            )
          else if (_songs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: QilvEmptyState(
                icon: Icons.music_off_rounded,
                title: '这个榜单暂时没有曲目',
              ),
            )
          else
            for (var index = 0; index < _songs.length; index++)
              _rankSongRow(context, _songs[index], index),
        ],
      ),
    );
  }

  Widget _rankSongRow(BuildContext context, RemoteTrack track, int index) {
    final theme = Theme.of(context);
    final subtitle = [
      track.artist,
      track.album,
    ].where((value) => value.isNotEmpty).join(' · ');
    return InkWell(
      onTap: () => showRemoteTrackSheet(context, track),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: Text(
                (index + 1).toString().padLeft(2, '0'),
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 12,
                  color: index < 2
                      ? const Color(0xFFBD796E)
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
                    ),
                  ],
                ],
              ),
            ),
            if (track.isVip)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  'VIP',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 9,
                    color: theme.colorScheme.tertiary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            Icon(
              Icons.more_horiz_rounded,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _RankCover extends StatelessWidget {
  const _RankCover({
    required this.label,
    required this.source,
    this.sourceId = '',
    this.size = 38,
  });

  final String label;
  final String source;
  final String sourceId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initial = label.trim().isEmpty ? '榜' : label.trim().substring(0, 1);
    if (source.isNotEmpty) {
      return QilvCoverArt(
        seed: label,
        size: size,
        radius: size * .24,
        coverUrl: source,
        source: sourceId,
        icon: Icons.leaderboard_rounded,
      );
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD9AF77), Color(0xFF566D68), Color(0xFF283A43)],
        ),
      ),
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * .32,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Shared source/attribution notice card used by online detail screens.
class SourceNotice extends StatelessWidget {
  const SourceNotice({super.key, required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label：',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.primary,
              ),
            ),
            TextSpan(text: text),
          ],
        ),
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 11,
          height: 1.6,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
