import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../discover/discover_widgets.dart';
import '../discover/online_dialogs.dart';
import '../discover/remote_track_sheet.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'collections_mobile.dart';
import 'online_common.dart';
import 'rankings_page.dart';

class CollectionsPage extends StatefulWidget {
  const CollectionsPage({super.key});

  @override
  State<CollectionsPage> createState() => _CollectionsPageState();
}

class _CollectionsPageState extends State<CollectionsPage> {
  String? _source;
  bool _categoryMode = false;
  bool _initialized = false;
  bool _loading = false;
  String? _error;
  int _request = 0;
  List<PlaylistCategory> _categories = const [];
  PlaylistCategory? _selectedCategory;
  List<RemotePlaylist> _playlists = const [];

  RemotePlaylist? _detail;
  List<RemoteTrack> _detailSongs = const [];
  bool _loadingDetail = false;
  String? _detailError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final online = context.watch<OnlineController>();
    if (_initialized || !online.online.enabled || online.sources.isEmpty) {
      return;
    }
    _initialized = true;
    final source = _firstCollectionSource(online.sources);
    if (source != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _selectSource(source),
      );
    }
  }

  String? _firstCollectionSource(List<MusicSource> sources) {
    for (final source in sources) {
      final cap = source.capabilities;
      if (source.search &&
          (cap?.recommended == true || cap?.category == true)) {
        return source.id;
      }
    }
    return null;
  }

  MusicSource? _sourceById(OnlineController online, String? id) {
    if (id == null) return null;
    return online.sourceById(id);
  }

  Future<void> _selectSource(String sourceId) async {
    final request = ++_request;
    final online = context.read<OnlineController>();
    final source = online.sourceById(sourceId);
    final canRecommend = source?.capabilities?.recommended == true;
    final canCategory = source?.capabilities?.category == true;
    setState(() {
      _source = sourceId;
      _categoryMode = !canRecommend && canCategory;
      _detail = null;
      _songsForDetailClear();
      _categories = const [];
      _selectedCategory = null;
      _playlists = const [];
      _error = null;
      _loading = true;
    });
    if (_categoryMode) {
      await _loadCategories(request);
    } else {
      await _loadRecommended(request);
    }
  }

  void _songsForDetailClear() {
    _detailSongs = const [];
    _detailError = null;
    _loadingDetail = false;
  }

  Future<void> _setMode(bool categoryMode) async {
    if (_categoryMode == categoryMode) return;
    final request = ++_request;
    setState(() {
      _categoryMode = categoryMode;
      _categories = const [];
      _selectedCategory = null;
      _playlists = const [];
      _error = null;
      _loading = true;
    });
    if (categoryMode) {
      await _loadCategories(request);
    } else {
      await _loadRecommended(request);
    }
  }

  Future<void> _loadRecommended([int? request]) async {
    final source = _source;
    if (source == null) return;
    final token = request ?? ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    final online = context.read<OnlineController>();
    try {
      final items = await online.api.sourceRecommendedPlaylists(
        source,
        cookie: online.cookieFor(source),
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

  Future<void> _loadCategories([int? request]) async {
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
      );
      if (!mounted || token != _request) return;
      setState(() {
        _categories = items;
        _selectedCategory = items.isNotEmpty ? items.first : null;
      });
      if (items.isNotEmpty) {
        await _loadCategoryPlaylists(items.first, token);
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
    PlaylistCategory category, [
    int? request,
  ]) async {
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
    final online = context.read<OnlineController>();
    final source = playlist.source.isNotEmpty
        ? playlist.source
        : (_source ?? '');
    if (source.isEmpty) return;
    setState(() {
      _detail = playlist;
      _detailSongs = const [];
      _detailError = null;
      _loadingDetail = true;
    });
    try {
      final songs = await online.api.sourcePlaylistSongs(
        source,
        playlist.id,
        cookie: online.cookieFor(source),
      );
      if (!mounted) return;
      setState(() => _detailSongs = songs);
    } on ApiException catch (exception) {
      if (mounted) setState(() => _detailError = exception.friendlyMessage);
    } catch (exception) {
      if (mounted) setState(() => _detailError = '$exception');
    } finally {
      if (mounted) setState(() => _loadingDetail = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final online = context.watch<OnlineController>();
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 620;
    final horizontal = width > 900 ? 36.0 : (compact ? 16.0 : 24.0);
    final collectionSources = online.sources
        .where(
          (source) =>
              (source.capabilities?.recommended == true ||
                  source.capabilities?.category == true) &&
              source.search,
        )
        .toList();
    final enabled = online.online.enabled;
    if (compact) {
      final detail = _detail;
      if (detail != null) {
        final source = detail.source.isNotEmpty
            ? detail.source
            : (_source ?? '');
        return MobileCollectionDetail(
          playlist: detail,
          sourceId: source,
          songs: _detailSongs,
          loading: _loadingDetail,
          error: _detailError,
          onBack: () => setState(() {
            _detail = null;
            _songsForDetailClear();
          }),
          onRetry: () => _openPlaylist(detail),
        );
      }
      final current = online.sourceById(_source ?? '');
      final canSwitch =
          (current?.capabilities?.category == true) &&
          (current?.capabilities?.recommended == true);
      return MobileCollectionsView(
        sources: collectionSources,
        sourceId: _source,
        categoryMode: _categoryMode,
        canSwitchMode: canSwitch,
        categories: _categories,
        selectedCategory: _selectedCategory,
        playlists: _playlists,
        loading: _loading,
        error: _error,
        enabled: enabled,
        onEnable: () => showOnlineConsentDialog(context, online),
        onSelectSource: (id) => _selectSource(id),
        onSelectMode: (mode) => _setMode(mode),
        onSelectCategory: (category) => _loadCategoryPlaylists(category),
        onRefresh: () async {
          if (_categoryMode) {
            await _loadCategories();
          } else {
            await _loadRecommended();
          }
        },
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
        if (_detail == null)
          QilvPageHeader(
            eyebrow: '远程收藏，也可以回到自己的曲库',
            title: '歌单与专辑',
            subtitle: '先看清楚曲目和来源，再选择播放、加入队列，或导入到本地歌单。',
            trailing: OutlinedButton.icon(
              onPressed: !enabled || _source == null || _loading
                  ? null
                  : () =>
                        _categoryMode ? _loadCategories() : _loadRecommended(),
              icon: const Icon(Icons.auto_awesome_mosaic_outlined, size: 17),
              label: Text(_categoryMode ? '刷新分类' : '推荐歌单'),
            ),
          )
        else
          Row(
            children: [
              IconButton.outlined(
                tooltip: '返回歌单与专辑',
                onPressed: () => setState(() {
                  _detail = null;
                  _songsForDetailClear();
                }),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '歌单详情',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontSize: 22, letterSpacing: -.4),
                ),
              ),
            ],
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
        if (collectionSources.isNotEmpty && _detail == null) ...[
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
          const SizedBox(height: 10),
          if ((_sourceById(online, _source)?.capabilities?.category ?? false) &&
              (_sourceById(online, _source)?.capabilities?.recommended ??
                  false))
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('推荐歌单'),
                  selected: !_categoryMode,
                  onSelected: (_) => _setMode(false),
                ),
                ChoiceChip(
                  label: const Text('分类歌单'),
                  selected: _categoryMode,
                  onSelected: (_) => _setMode(true),
                ),
              ],
            ),
          const SizedBox(height: 12),
        ],
        if (_detail != null)
          _buildDetail(context, online)
        else ...[
          if (_categoryMode && _categories.isNotEmpty) ...[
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
            QilvErrorBanner(
              message: _error!,
              onRetry: _categoryMode ? _loadCategories : _loadRecommended,
            )
          else if (_playlists.isEmpty &&
              enabled &&
              _source != null &&
              !_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: QilvEmptyState(
                icon: Icons.queue_music_rounded,
                title: _categoryMode ? '这个分类下暂时没有歌单' : '这个音源暂未返回推荐歌单',
                message: '可以切换其他来源或分类，或尝试在发现页进行歌单与专辑搜索。',
              ),
            )
          else if (enabled && _playlists.isNotEmpty)
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth < 460
                    ? 2
                    : (constraints.maxWidth < 800 ? 3 : 4);
                final cardWidth =
                    (constraints.maxWidth - (cols - 1) * 10) / cols;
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
      ],
    );
  }

  Widget _buildDetail(BuildContext context, OnlineController online) {
    final playlist = _detail!;
    final source = playlist.source.isNotEmpty
        ? playlist.source
        : (_source ?? '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RemoteCollectionHero(
          title: playlist.name.isEmpty ? '未命名歌单' : playlist.name,
          sourceId: source,
          tracks: _detailSongs,
          playlist: playlist,
        ),
        const SizedBox(height: 12),
        QilvPanel(
          padding: EdgeInsets.zero,
          radius: 15,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(15, 12, 15, 10),
                child: QilvSectionHeading(
                  title: '歌单曲目',
                  meta: _loadingDetail ? '正在读取…' : '${_detailSongs.length} 首',
                ),
              ),
              const Divider(height: 1),
              if (_loadingDetail)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: QilvLoadingView(label: '正在读取歌单曲目…'),
                )
              else if (_detailError != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: QilvErrorBanner(
                    message: _detailError!,
                    onRetry: () => _openPlaylist(playlist),
                  ),
                )
              else if (_detailSongs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: QilvEmptyState(
                    icon: Icons.music_off_rounded,
                    title: '这个歌单没有可显示的曲目',
                  ),
                )
              else
                for (var i = 0; i < _detailSongs.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  RemoteTrackRow(
                    track: _detailSongs[i],
                    onTap: () => showRemoteTrackSheet(context, _detailSongs[i]),
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }
}
