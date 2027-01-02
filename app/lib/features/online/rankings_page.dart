import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../discover/online_dialogs.dart';
import '../shared/cover_art.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'rankings_mobile.dart';
import 'remote_collection_page.dart';

class RankingsPage extends StatefulWidget {
  const RankingsPage({super.key});

  @override
  State<RankingsPage> createState() => _RankingsPageState();
}

class _RankingsPageState extends State<RankingsPage> {
  String? _source;
  List<RemoteTopList> _topLists = const [];
  bool _loadingLists = false;
  String? _error;
  String? _pendingAutoSource;
  int _listsRequest = 0;
  final Map<String, List<RemoteTrack>> _previews = {};
  final Set<String> _previewLoading = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final online = context.watch<OnlineController>();
    if (!online.online.enabled) return;
    final available = online.activeSources
        .where(
          (source) => source.capabilities?.ranking == true && source.search,
        )
        .toList();
    if (available.isEmpty) {
      _pendingAutoSource = null;
      final message = online.activeSources.isEmpty
          ? '当前没有启用的音源，请先在设置中启用音源。'
          : '当前没有支持榜单的音源。';
      if (_source != null || _error != message) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _source = null;
            _topLists = const [];
            _previews.clear();
            _previewLoading.clear();
            _error = message;
          });
        });
      }
      return;
    }
    if (_source != null && available.any((source) => source.id == _source)) {
      _pendingAutoSource = null;
      return;
    }
    final next = available.first.id;
    if (_pendingAutoSource == next) return;
    _pendingAutoSource = next;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingAutoSource = null;
      if (mounted) _selectSource(next);
    });
  }

  String? _firstRankingSource(List<MusicSource> sources) {
    for (final source in sources) {
      if (source.capabilities?.ranking == true && source.search) {
        return source.id;
      }
    }
    return null;
  }

  Future<void> _selectSource(String sourceId, {bool refresh = false}) async {
    final request = ++_listsRequest;
    setState(() {
      _source = sourceId;
      _loadingLists = true;
      _error = null;
      _topLists = const [];
      _previews.clear();
      _previewLoading.clear();
    });
    final online = context.read<OnlineController>();
    try {
      final lists = await online.api.sourceTopLists(
        sourceId,
        cookie: online.cookieFor(sourceId),
        refresh: refresh,
      );
      if (!mounted || request != _listsRequest) return;
      setState(() => _topLists = lists);
      _loadPreviews(sourceId, lists, request, refresh: refresh);
    } on ApiException catch (exception) {
      if (mounted && request == _listsRequest) {
        setState(() => _error = exception.friendlyMessage);
      }
    } catch (exception) {
      if (mounted && request == _listsRequest) {
        setState(() => _error = friendlyError(exception));
      }
    } finally {
      if (mounted && request == _listsRequest) {
        setState(() => _loadingLists = false);
      }
    }
  }

  void _loadPreviews(
    String sourceId,
    List<RemoteTopList> lists,
    int request, {
    bool refresh = false,
  }) {
    if (lists.isEmpty) return;
    final online = context.read<OnlineController>();
    for (final item in lists.take(6)) {
      unawaited(() async {
        if (!mounted || request != _listsRequest) return;
        setState(() => _previewLoading.add(item.id));
        try {
          final songs = await online.api.sourceTopListSongs(
            sourceId,
            item.id,
            cookie: online.cookieFor(sourceId),
            refresh: refresh,
          );
          if (!mounted || request != _listsRequest) return;
          setState(() => _previews[item.id] = songs.take(3).toList());
        } catch (_) {
          // Previews are optional; the card still opens the full chart page.
        } finally {
          if (mounted && request == _listsRequest) {
            setState(() => _previewLoading.remove(item.id));
          }
        }
      }());
    }
  }

  Future<void> _refresh(OnlineController online) async {
    if (_source != null) {
      await _selectSource(_source!, refresh: true);
      return;
    }
    final source = _firstRankingSource(online.activeSources);
    if (source != null) await _selectSource(source, refresh: true);
  }

  void _openList(RemoteTopList item) {
    openRemoteTopList(context, item, sourceId: _source);
  }

  @override
  Widget build(BuildContext context) {
    final online = context.watch<OnlineController>();
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 620;
    final horizontal = width > 900 ? 36.0 : (compact ? 16.0 : 24.0);
    final rankingSources = online.activeSources
        .where((source) => source.capabilities?.ranking == true)
        .toList();
    final enabled = online.online.enabled;
    if (compact) {
      return MobileRankingsView(
        sources: rankingSources,
        selectedSource: _source,
        topLists: _topLists,
        loadingLists: _loadingLists,
        error: _error,
        enabled: enabled,
        onEnable: () => showOnlineConsentDialog(context, online),
        onSelectSource: _selectSource,
        onRefresh: () => _refresh(online),
        onOpenList: _openList,
        previews: _previews,
        loadingPreviews: _previewLoading,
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
          subtitle: '榜单按音源分别呈现；点击任意榜单进入与歌单一致的全屏详情页，查看完整曲目并播放、入队、导入或下载。',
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
              final cols = constraints.maxWidth >= 860 ? 3 : 2;
              final cardWidth = (constraints.maxWidth - (cols - 1) * 10) / cols;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final item in _topLists)
                    SizedBox(
                      width: cardWidth,
                      child: _DesktopChartCard(
                        item: item,
                        onTap: () => _openList(item),
                      ),
                    ),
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
          text: '曲目顺序和榜单说明来自所选音源。进入榜单详情后可按当前来源能力播放、入队、导入或下载；不可播放的曲目会显示原因，不静默切换或降级。',
        ),
      ],
    );
  }
}

class _DesktopChartCard extends StatelessWidget {
  const _DesktopChartCard({required this.item, required this.onTap});

  final RemoteTopList item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sourceName =
        context.read<OnlineController>().sourceById(item.source)?.name ??
        item.source;
    final meta = [
      sourceName,
      if (item.updateFrequency.isNotEmpty) item.updateFrequency,
      if (item.trackCount > 0) '${item.trackCount} 首',
    ].where((value) => value.isNotEmpty).join(' · ');
    final description = item.description.trim();
    return QilvPanel(
      padding: EdgeInsets.zero,
      radius: 16,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _RankCover(
                  label: item.name,
                  source: item.cover,
                  sourceId: item.source,
                  size: 58,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 10.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: .7,
                    ),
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
