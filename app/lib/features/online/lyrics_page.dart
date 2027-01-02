import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/lyrics.dart';
import '../../core/lyrics_source.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../core/player_controller.dart';
import '../../theme/qilv_art.dart';
import '../shared/karaoke_lyrics.dart';
import '../shared/lyrics_settings_sheet.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import 'lyrics_mobile.dart';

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
      }
      return;
    }
    final key = _keyFor(track);
    if (key == _trackKey) return;
    _trackKey = key;
    _lyrics = '';
    _error = null;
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
        if (raw.trim().isEmpty && online.online.enabled) {
          try {
            final matched = await _resolveRemoteTrack(track, online);
            if (matched != null) {
              final matchedLyrics = await online.fetchLyrics(matched);
              if (matchedLyrics.trim().isNotEmpty) {
                raw = matchedLyrics;
                final matchedName =
                    online.sourceById(matched.source)?.name ?? matched.source;
                label = '$matchedName · 在线匹配歌词';
              }
            }
          } catch (_) {
            // Keep the local result when the online fallback fails.
          }
        }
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
          _error = '读取歌词失败：${friendlyError(exception)}';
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
  }) =>
      resolveRemoteLyricsTrack(online, track, preferredSource: preferredSource);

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
    return Selector<PlayerController, LocalTrack?>(
      selector: (_, player) => player.current,
      builder: (context, track, _) {
        _ensureTrack(track);
        final width = MediaQuery.sizeOf(context).width;
        final compact = width < 620;
        if (compact) {
          final parsed = parseLyrics(_lyrics);
          return MobileLyricsView(
            track: track,
            parsed: parsed,
            sourceLabel: _sourceLabel,
            loading: _loading,
            error: _error,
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
                  final panel = _lyricsPanel(context, track);
                  final rail = _nowPlayingRail(context, track);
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
      },
    );
  }

  Widget _lyricsPanel(BuildContext context, LocalTrack track) {
    final parsed = parseLyrics(_lyrics);
    final hasTranslation = parsed.hasTranslation;
    final hasRomanization = parsed.hasRomanization;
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
              if (parsed.isTimed)
                IconButton(
                  tooltip: '歌词设置',
                  onPressed: () => showLyricsSettingsSheet(
                    context,
                    hasTranslation: hasTranslation,
                    hasRomanization: hasRomanization,
                  ),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 32,
                    height: 32,
                  ),
                  icon: Icon(
                    Icons.tune_rounded,
                    size: 17,
                    color: Colors.white.withValues(alpha: .75),
                  ),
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
              child: Selector<PlayerController, Duration>(
                selector: (_, player) => player.position,
                builder: (context, position, _) => KaraokeLyricsView(
                  parsed: parsed,
                  position: position,
                  onSeek: context.read<PlayerController>().seek,
                  fontSize: 14.5,
                  activeFontSize: 18,
                  padding: EdgeInsets.zero,
                ),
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

  Widget _nowPlayingRail(BuildContext context, LocalTrack track) {
    final theme = Theme.of(context);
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
              Selector<PlayerController, bool>(
                selector: (_, player) => player.playing,
                builder: (context, playing, _) {
                  final player = context.read<PlayerController>();
                  return IconButton.filled(
                    tooltip: playing ? '暂停' : '播放',
                    onPressed: player.toggle,
                    style: IconButton.styleFrom(
                      fixedSize: const Size(36, 36),
                      padding: EdgeInsets.zero,
                    ),
                    icon: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 18,
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          _RailProgress(track: track),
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

class _RailProgress extends StatelessWidget {
  const _RailProgress({required this.track});

  final LocalTrack track;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Selector<PlayerController, ({Duration position, Duration duration})>(
      selector: (_, player) =>
          (position: player.position, duration: player.duration),
      builder: (context, state, _) {
        final total = state.duration > Duration.zero
            ? state.duration
            : Duration(seconds: track.duration);
        final totalMs = total.inMilliseconds;
        final progress = totalMs <= 0
            ? 0.0
            : (state.position.inMilliseconds / totalMs).clamp(0.0, 1.0);
        return Column(
          children: [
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
                  _LyricsPageState._formatDuration(state.position),
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 9),
                ),
                Text(
                  _LyricsPageState._formatDuration(total),
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 9),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
