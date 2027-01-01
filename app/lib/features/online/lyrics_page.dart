import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/lyrics.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../core/playback_source.dart';
import '../../core/player_controller.dart';
import '../../theme/qilv_art.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'lyrics_mobile.dart';

enum _LyricMode { original, translation, romanization }

class LyricsPage extends StatefulWidget {
  const LyricsPage({super.key});

  @override
  State<LyricsPage> createState() => _LyricsPageState();
}

class _LyricsPageState extends State<LyricsPage> {
  String? _trackKey;
  String _lyrics = '';
  String _sourceLabel = '';
  bool _loading = false;
  String? _error;
  _LyricMode _mode = _LyricMode.original;

  String _keyFor(LocalTrack track) =>
      '${track.path}|${track.remoteSource}|${track.remoteId}|${track.title}';

  void _ensureTrack(LocalTrack? track) {
    if (track == null) {
      if (_trackKey != null) {
        _trackKey = null;
        _lyrics = '';
        _sourceLabel = '';
        _error = null;
        _loading = false;
        _mode = _LyricMode.original;
      }
      return;
    }
    final key = _keyFor(track);
    if (key == _trackKey) return;
    _trackKey = key;
    _lyrics = '';
    _error = null;
    _mode = _LyricMode.original;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadLyrics(track, preferLocal: !track.isRemote);
    });
  }

  Future<void> _loadLyrics(
    LocalTrack track, {
    required bool preferLocal,
    String preferredSource = '',
  }) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<ApiClient>();
    final online = context.read<OnlineController>();
    var label = preferLocal ? '本地歌词文件' : '';
    try {
      var raw = '';
      if (preferLocal) {
        raw = await api.trackLyrics(track.path);
      } else {
        final remote = await _resolveRemoteTrack(
          track,
          online,
          preferredSource: preferredSource,
        );
        if (remote == null) {
          throw const ApiException('当前曲目没有可用的在线歌词来源。');
        }
        final sourceName =
            online.sourceById(remote.source)?.name ?? remote.source;
        label = '$sourceName · 在线歌词';
        if (!online.online.enabled) {
          throw const ApiException('在线歌词需要先开启在线播放与下载。');
        }
        raw = await online.fetchLyrics(remote);
      }
      if (!mounted || _trackKey != _keyFor(track)) return;
      setState(() {
        _lyrics = raw.trim();
        _sourceLabel = label;
        if (_lyrics.isEmpty) {
          _sourceLabel = preferLocal ? '本地歌词文件' : label;
        }
      });
    } on ApiException catch (exception) {
      if (mounted && _trackKey == _keyFor(track)) {
        setState(() {
          _lyrics = '';
          _sourceLabel = label;
          _error = exception.friendlyMessage;
        });
      }
    } catch (exception) {
      if (mounted && _trackKey == _keyFor(track)) {
        setState(() {
          _lyrics = '';
          _sourceLabel = label;
          _error = '读取歌词失败：$exception';
        });
      }
    } finally {
      if (mounted && _trackKey == _keyFor(track)) {
        setState(() => _loading = false);
      }
    }
  }

  Future<RemoteTrack?> _resolveRemoteTrack(
    LocalTrack track,
    OnlineController online, {
    String preferredSource = '',
  }) async {
    final payload = track.remotePayload;
    if (track.isRemote &&
        payload != null &&
        (preferredSource.isEmpty || preferredSource == track.remoteSource)) {
      return RemoteTrack.fromJson(
        Map<String, dynamic>.from(payload),
        fallbackSource: track.remoteSource,
      );
    }
    if (track.path.startsWith('http')) return null;
    final preferred = preferredSource.trim();
    final sources = [
      for (final source in online.activeSources)
        if (source.capabilities?.lyrics == true &&
            source.capabilities?.search == true &&
            (preferred.isNotEmpty
                ? source.id == preferred
                : (source.capabilities?.previewOnly != true ||
                      (track.isRemote && source.id == track.remoteSource))))
          source,
    ];
    if (sources.isEmpty) return null;
    final result = await online.api.searchOnline(
      [track.title, track.artist].where((v) => v.trim().isNotEmpty).join(' '),
      [for (final source in sources) source.id],
      credentials: online.nonEmptyCredentials,
    );
    final groups = result['groups'];
    if (groups is! List) return null;
    final candidates = <RemoteTrack>[];
    for (final group in groups.whereType<Map>()) {
      final sourceId = '${group['source'] ?? ''}';
      final songs = group['songs'];
      if (songs is! List) continue;
      for (final song in songs.whereType<Map>()) {
        final remote = RemoteTrack.fromJson(
          Map<String, dynamic>.from(song),
          fallbackSource: sourceId,
        );
        if (remote.id.isNotEmpty) candidates.add(remote);
      }
    }
    if (candidates.isEmpty) return null;
    return bestSourceMatch(
          candidates,
          title: track.title,
          artist: track.artist,
          duration: track.duration,
          sourceId: preferred,
        ) ??
        candidates.first;
  }

  Future<void> _changeSource(LocalTrack track) async {
    final online = context.read<OnlineController>();
    final options = <(String, String, Future<void> Function())>[];
    if (!track.isRemote) {
      options.add((
        '本地歌词文件',
        '读取音频文件旁的 .lrc 或内嵌歌词',
        () => _loadLyrics(track, preferLocal: true),
      ));
    }
    var hasOnlineOption = false;
    if (online.online.enabled) {
      if (track.isRemote && track.remoteSource.isNotEmpty) {
        final sourceName =
            online.sourceById(track.remoteSource)?.name ?? track.remoteSource;
        options.add((
          '$sourceName · 当前音源',
          '直接读取当前曲目所属音源的歌词',
          () => _loadLyrics(track, preferLocal: false),
        ));
        hasOnlineOption = true;
      }
      for (final source in online.activeSources) {
        final capability = source.capabilities;
        if (capability == null || !capability.lyrics || !capability.search) {
          continue;
        }
        if (track.isRemote && source.id == track.remoteSource) continue;
        options.add((
          '${source.name} · 跨音源匹配',
          '按曲名与歌手在 ${source.name} 搜索最匹配的曲目歌词',
          () => _loadLyrics(
            track,
            preferLocal: false,
            preferredSource: source.id,
          ),
        ));
        hasOnlineOption = true;
      }
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * .72,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '更换歌词来源',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '只展示来源实际提供的歌词与时间信息；跨音源会按曲名、歌手与时长选择最匹配的曲目。',
                  style: Theme.of(sheetContext).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final (title, subtitle, action) in options)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.lyrics_outlined),
                          title: Text(title),
                          subtitle: Text(subtitle),
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            action();
                          },
                        ),
                      if (!hasOnlineOption)
                        const ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.lock_outline_rounded),
                          title: Text('在线歌词未开启'),
                          subtitle: Text('请在「设置 → 音源与账号」中开启在线功能并同意使用说明。'),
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

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final track = player.current;
    _ensureTrack(track);
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 620;
    if (compact) {
      final parsed = parseLyrics(_lyrics);
      var mode = _mode.index;
      if (!parsed.hasTranslation && mode == 1) mode = 0;
      if (!parsed.hasRomanization && mode == 2) mode = 0;
      return MobileLyricsView(
        track: track,
        parsed: parsed,
        sourceLabel: _sourceLabel,
        loading: _loading,
        error: _error,
        modeIndex: mode,
        onModeChanged: (index) =>
            setState(() => _mode = _LyricMode.values[index]),
        onChangeSource: track == null ? null : () => _changeSource(track),
      );
    }
    final horizontal = width > 900 ? 36.0 : 24.0;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        horizontal,
        compact ? 16 : 26,
        horizontal,
        24,
      ),
      children: [
        QilvPageHeader(
          eyebrow: '歌词跟着音乐走，而不只是文本',
          title: '同步歌词',
          subtitle: '只展示音源或本地歌词实际提供的原文、翻译、罗马音与时间信息。',
          trailing: OutlinedButton.icon(
            onPressed: track == null ? null : () => _changeSource(track),
            icon: const Icon(Icons.swap_horiz_rounded, size: 17),
            label: const Text('更换歌词来源'),
          ),
        ),
        const SizedBox(height: 16),
        if (track == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 30),
            child: QilvEmptyState(
              icon: Icons.lyrics_outlined,
              title: '还没有正在播放的歌曲',
              message: '从曲库或在线页面播放一首歌，歌词会跟随播放进度显示在这里。',
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 820;
              final panel = _lyricsPanel(context, player, track);
              final rail = _nowPlayingRail(context, player, track);
              if (!wide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [rail, const SizedBox(height: 12), panel],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: panel),
                  const SizedBox(width: 15),
                  SizedBox(width: 250, child: rail),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _lyricsPanel(
    BuildContext context,
    PlayerController player,
    LocalTrack track,
  ) {
    final parsed = parseLyrics(_lyrics);
    final hasTranslation = parsed.hasTranslation;
    final hasRomanization = parsed.hasRomanization;
    if (!hasTranslation && _mode == _LyricMode.translation) {
      _mode = _LyricMode.original;
    }
    if (!hasRomanization && _mode == _LyricMode.romanization) {
      _mode = _LyricMode.original;
    }
    final active = parsed.activeIndexAt(player.position);
    final sourceLine = _sourceLabel.isEmpty ? '尚未读取歌词' : '歌词来源　$_sourceLabel';
    return Container(
      height: 455,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(17),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF213B45), Color(0xFF1D3039), Color(0xFF192A32)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  sourceLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFB6C8C5),
                    fontSize: 10,
                  ),
                ),
              ),
              Wrap(
                spacing: 4,
                children: [
                  _modeChip('原文', _LyricMode.original, true),
                  if (hasTranslation)
                    _modeChip('译文', _LyricMode.translation, true),
                  if (hasRomanization)
                    _modeChip('罗马音', _LyricMode.romanization, true),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xFF8AC4AE),
                ),
              ),
            )
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Column(
                children: [
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFE3C7A3),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => _changeSource(track),
                    child: const Text('更换歌词来源'),
                  ),
                ],
              ),
            )
          else if (parsed.plain.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 50),
              child: Text(
                '这个来源没有返回歌词。\n可以点击“更换歌词来源”，或把同名 .lrc 文件放在本地音频旁。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF9FB2B5),
                  height: 1.8,
                  fontSize: 12,
                ),
              ),
            )
          else if (!parsed.isTimed)
            Expanded(
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: SelectableText(
                    parsed.plain,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFE5EEEC),
                      height: 1.9,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 18),
                itemCount: parsed.lines.length,
                itemBuilder: (context, index) {
                  final line = parsed.lines[index];
                  final current = index == active;
                  final primary = switch (_mode) {
                    _LyricMode.original => line.text,
                    _LyricMode.translation =>
                      line.translation.isEmpty ? line.text : line.translation,
                    _LyricMode.romanization =>
                      line.romanization.isEmpty ? line.text : line.romanization,
                  };
                  final secondary = _mode == _LyricMode.original
                      ? [
                          if (line.translation.isNotEmpty) line.translation,
                          if (line.romanization.isNotEmpty) line.romanization,
                        ].join('  ')
                      : '';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(
                      children: [
                        Text(
                          primary,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: current
                                ? Colors.white
                                : const Color(0xFF82969B),
                            fontSize: current ? 19 : 14,
                            fontWeight: current
                                ? FontWeight.w600
                                : FontWeight.w400,
                            height: 1.45,
                          ),
                        ),
                        if (secondary.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            secondary,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: const Color(0xFF8AC4AE)
                                  .withValues(alpha: current ? 1 : .72),
                              fontSize: 11,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 4),
          const Text(
            '增强歌词 · 原文 / 翻译 / 罗马音仅在来源提供时显示',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF82969A), fontSize: 9),
          ),
        ],
      ),
    );
  }

  Widget _modeChip(String label, _LyricMode mode, bool enabled) {
    final active = _mode == mode;
    return InkWell(
      onTap: enabled ? () => setState(() => _mode = mode) : null,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: active
                ? const Color(0xFF80B8A7)
                : Colors.white.withValues(alpha: .16),
          ),
          color: active
              ? const Color(0xFF438D7B).withValues(alpha: .28)
              : Colors.white.withValues(alpha: .04),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? const Color(0xFFD3EEE4) : const Color(0xFFC7D4D1),
            fontSize: 10,
          ),
        ),
      ),
    );
  }

  Widget _nowPlayingRail(
    BuildContext context,
    PlayerController player,
    LocalTrack track,
  ) {
    final theme = Theme.of(context);
    final total = player.duration > Duration.zero
        ? player.duration
        : Duration(seconds: track.duration);
    final totalMs = total.inMilliseconds;
    final progress = totalMs <= 0
        ? 0.0
        : (player.position.inMilliseconds / totalMs).clamp(0.0, 1.0);
    final online = context.watch<OnlineController>();
    final sourceName = track.isRemote
        ? (online.sourceById(track.remoteSource)?.name ?? track.remoteSource)
        : '本地曲库';
    return QilvPanel(
      padding: const EdgeInsets.all(15),
      radius: 16,
      child: Column(
        children: [
          SizedBox(height: 150, child: Center(child: GrooveArt(size: 132))),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(fontSize: 13),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      track.subtitle.isEmpty ? track.filename : track.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton.filled(
                tooltip: player.playing ? '暂停' : '播放',
                onPressed: player.toggle,
                style: IconButton.styleFrom(
                  fixedSize: const Size(36, 36),
                  padding: EdgeInsets.zero,
                ),
                icon: Icon(
                  player.playing
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 18,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 3,
              backgroundColor: theme.dividerColor,
            ),
          ),
          const SizedBox(height: 5),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _formatDuration(player.position),
                style: theme.textTheme.labelSmall?.copyWith(fontSize: 9),
              ),
              Text(
                _formatDuration(total),
                style: theme.textTheme.labelSmall?.copyWith(fontSize: 9),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer.withValues(
                alpha: .58,
              ),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '来源：$sourceName',
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextSpan(
                    text: track.isRemote
                        ? '\n在线歌词由当前音源返回；加载失败时可更换来源或使用本地 .lrc 文件。'
                        : '\n本地歌词优先读取音频旁的 .lrc；也可以在歌词加载后搜索在线来源。',
                  ),
                ],
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _formatDuration(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}
