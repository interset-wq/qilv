import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../discover/discover_results.dart';
import '../discover/discover_widgets.dart';
import '../discover/online_dialogs.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'collections_mobile.dart';
import 'rankings_page.dart';

class CollectionsPage extends StatefulWidget {
  const CollectionsPage({super.key});

  @override
  State<CollectionsPage> createState() => _CollectionsPageState();
}

class _CollectionsPageState extends State<CollectionsPage> {
  String? _source;
  bool _loading = false;
  String? _error;
  String? _pendingAutoSource;
  int _request = 0;
  List<PlaylistCategory> _categories = const [];
  PlaylistCategory? _selectedCategory;
  List<RemotePlaylist> _playlists = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final online = context.watch<OnlineController>();
    if (!online.online.enabled) return;
    final available = online.activeSources
        .where(
          (source) => source.search && source.capabilities?.category == true,
        )
        .toList();
    if (available.isEmpty) {
      _pendingAutoSource = null;
      final message = online.activeSources.isEmpty
          ? '当前没有启用的音源，请先在设置中启用音源。'
          : '当前没有支持分类歌单的音源。';
      if (_source != null || _error != message) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _source = null;
            _categories = const [];
            _selectedCategory = null;
            _playlists = const [];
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

  Future<void> _selectSource(String sourceId, {bool refresh = false}) async {
    final request = ++_request;
    setState(() {
      _source = sourceId;
      _categories = const [];
      _selectedCategory = null;
      _playlists = const [];
      _error = null;
      _loading = true;
    });
    await _loadCategories(request: request, refresh: refresh);
  }

  Future<void> _loadCategories({int? request, bool refresh = false}) async {
    final source = _source;
    if (source == null) return;
    final token = request ?? ++_request;
    setState(() {
      _loading = true;
      _error = null;
      _categories = const [];
      _selectedCategory = null;
      _playlists = const [];
    });
    final online = context.read<OnlineController>();
    try {
      final items = await online.api.sourcePlaylistCategories(
        source,
        cookie: online.cookieFor(source),
        refresh: refresh,
      );
      if (!mounted || token != _request) return;
      setState(() {
        _categories = items;
        _selectedCategory = items.isNotEmpty ? items.first : null;
      });
      if (items.isNotEmpty) {
        await _loadCategoryPlaylists(
          items.first,
          request: token,
          refresh: refresh,
        );
      } else if (mounted && token == _request) {
        setState(() => _loading = false);
      }
    } on ApiException catch (exception) {
      if (mounted && token == _request) {
        setState(() {
          _error = exception.friendlyMessage;
          _loading = false;
        });
      }
    } catch (exception) {
      if (mounted && token == _request) {
        setState(() {
          _error = '$exception';
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadCategoryPlaylists(
    PlaylistCategory category, {
    int? request,
    bool refresh = false,
  }) async {
    final source = _source;
    if (source == null) return;
    final token = request ?? ++_request;
    setState(() {
      _loading = true;
      _error = null;
      _selectedCategory = category;
    });
    final online = context.read<OnlineController>();
    try {
      final items = await online.api.sourceCategoryPlaylists(
        source,
        categoryId: category.id,
        cookie: online.cookieFor(source),
        refresh: refresh,
      );
      if (!mounted || token != _request) return;
      setState(() => _playlists = items);
    } on ApiException catch (exception) {
      if (mounted && token == _request) {
        setState(() => _error = exception.friendlyMessage);
      }
    } catch (exception) {
      if (mounted && token == _request) {
        setState(() => _error = '$exception');
      }
    } finally {
      if (mounted && token == _request) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _openPlaylist(RemotePlaylist playlist) async {
    final source = playlist.source.isNotEmpty
        ? playlist.source
        : (_source ?? '');
    await openRemotePlaylist(context, playlist, sourceId: source);
  }

  @override
  Widget build(BuildContext context) {
    final online = context.watch<OnlineController>();
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 620;
    final horizontal = width > 900 ? 36.0 : (compact ? 16.0 : 24.0);
    final collectionSources = online.activeSources
        .where(
          (source) => source.search && source.capabilities?.category == true,
        )
        .toList();
    final enabled = online.online.enabled;
    if (compact) {
      return MobileCollectionsView(
        sources: collectionSources,
        sourceId: _source,
        categories: _categories,
        selectedCategory: _selectedCategory,
        playlists: _playlists,
        loading: _loading,
        error: _error,
        enabled: enabled,
        onEnable: () => showOnlineConsentDialog(context, online),
        onSelectSource: (id) => _selectSource(id),
        onSelectCategory: (category) => _loadCategoryPlaylists(category),
        onRefresh: () => _loadCategories(refresh: true),
        onOpenPlaylist: (playlist) => _openPlaylist(playlist),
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
          eyebrow: '按分类浏览，再决定收藏到本地',
          title: '歌单与专辑',
          subtitle: '推荐歌单在「推荐」流中；这里按音源分类浏览歌单与专辑，再选择播放、加入队列或导入本地。',
          trailing: OutlinedButton.icon(
            onPressed: !enabled || _source == null || _loading
                ? null
                : () => _loadCategories(refresh: true),
            icon: const Icon(Icons.auto_awesome_mosaic_outlined, size: 17),
            label: const Text('刷新分类'),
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
                  '在线歌单与专辑需要开启在线播放与下载并同意使用说明。',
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
        if (collectionSources.isNotEmpty) ...[
          Wrap(
            spacing: 7,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '当前来源',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(fontSize: 11),
              ),
              for (final source in collectionSources)
                QilvSourcePill(
                  label: source.name,
                  sourceId: source.id,
                  selected: _source == source.id,
                  onTap: enabled ? () => _selectSource(source.id) : () {},
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (_categories.isNotEmpty) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < _categories.length; i++) ...[
                  if (i > 0) const SizedBox(width: 7),
                  ChoiceChip(
                    label: Text(
                      _categories[i].count > 0
                          ? '${_categories[i].name} · ${_categories[i].count}'
                          : _categories[i].name,
                    ),
                    selected: _selectedCategory?.id == _categories[i].id,
                    onSelected: (_) => _loadCategoryPlaylists(_categories[i]),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_loading && _playlists.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: QilvLoadingView(label: '正在读取歌单…'),
          )
        else if (_error != null)
          QilvErrorBanner(message: _error!, onRetry: _loadCategories)
        else if (_playlists.isEmpty && enabled && _source != null && !_loading)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: QilvEmptyState(
              icon: Icons.queue_music_rounded,
              title: _categories.isEmpty ? '这个音源暂未返回分类歌单' : '这个分类下暂时没有歌单',
              message: '可以切换其他来源或分类，或到「推荐」看看为你推荐的歌单。',
            ),
          )
        else if (enabled && _playlists.isNotEmpty)
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth < 460
                  ? 2
                  : (constraints.maxWidth < 800 ? 3 : 4);
              final cardWidth = (constraints.maxWidth - (cols - 1) * 10) / cols;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final playlist in _playlists.take(40))
                    SizedBox(
                      width: cardWidth,
                      child: RemotePlaylistCard(
                        playlist: playlist,
                        onTap: () => _openPlaylist(playlist),
                      ),
                    ),
                ],
              );
            },
          ),
        const SizedBox(height: 13),
        const SourceNotice(
          label: '导入说明',
          text: '导入会创建本地歌单并按音源能力下载曲目；下载完成后自动加入歌单。遇到相似曲目时先确认，不自动合并或覆盖。',
        ),
      ],
    );
  }
}
