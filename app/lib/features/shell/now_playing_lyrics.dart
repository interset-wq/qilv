import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/lyrics.dart';
import '../../core/lyrics_source.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../core/player_controller.dart';
import '../shared/karaoke_lyrics.dart';
import '../shared/lyrics_settings_sheet.dart';

/// Lyrics panel shown in place of the artwork inside the now-playing view.
class NowPlayingLyrics extends StatefulWidget {
  const NowPlayingLyrics({super.key, required this.track});

  final LocalTrack track;

  @override
  State<NowPlayingLyrics> createState() => _NowPlayingLyricsState();
}

class _NowPlayingLyricsState extends State<NowPlayingLyrics> {
  late Future<String> _lyrics;

  @override
  void initState() {
    super.initState();
    _lyrics = _load();
  }

  @override
  void didUpdateWidget(covariant NowPlayingLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameTrack(oldWidget.track, widget.track)) {
      _lyrics = _load();
    }
  }

  bool _sameTrack(LocalTrack a, LocalTrack b) =>
      a.isRemote == b.isRemote &&
      (a.isRemote
          ? a.remoteSource == b.remoteSource && a.remoteId == b.remoteId
          : a.path == b.path);

  void _reload() {
    setState(() => _lyrics = _load());
  }

  Future<String> _load() async {
    final track = widget.track;
    final api = context.read<ApiClient>();
    final online = context.read<OnlineController>();
    if (track.isRemote) {
      final payload = track.remotePayload;
      if (payload == null) return '';
      final remote = RemoteTrack.fromJson(
        Map<String, dynamic>.from(payload),
        fallbackSource: track.remoteSource,
      );
      return online.fetchLyrics(remote);
    }
    var local = '';
    try {
      local = await loadLocalTrackLyrics(api, track.path);
    } catch (_) {
      local = '';
    }
    if (local.trim().isNotEmpty) return local;
    try {
      return await loadOnlineLyrics(online, track);
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _lyrics,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: Colors.white70,
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          return _errorState('无法读取歌词：${friendlyError(snapshot.error!)}');
        }
        final raw = (snapshot.data ?? '').trim();
        if (raw.isEmpty) {
          return _errorState(
            widget.track.isRemote ? '暂无歌词' : '未找到本地或在线歌词\n可将同名 .lrc 文件放在音频旁',
            showRetry: false,
          );
        }
        final parsed = parseLyrics(raw);
        if (!parsed.isTimed) {
          if (parsed.plain.trim().isEmpty) return _errorState('暂无歌词');
          return SingleChildScrollView(
            child: SelectableText(
              parsed.plain,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .86),
                fontSize: 14,
                height: 1.75,
              ),
            ),
          );
        }
        return Stack(
          children: [
            Positioned.fill(
              child: Selector<PlayerController, Duration>(
                selector: (_, player) => player.position,
                builder: (context, position, _) => KaraokeLyricsView(
                  parsed: parsed,
                  position: position,
                  onSeek: context.read<PlayerController>().seek,
                  fontSize: 14.5,
                  activeFontSize: 17,
                  padding: EdgeInsets.zero,
                ),
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: _LyricsSettingsButton(parsed: parsed),
            ),
          ],
        );
      },
    );
  }

  Widget _errorState(String message, {bool showRetry = true}) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: .62),
            fontSize: 13,
            height: 1.6,
          ),
        ),
        if (showRetry) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _reload,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withValues(alpha: .24)),
            ),
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: const Text('重新加载'),
          ),
        ],
      ],
    ),
  );
}

class _LyricsSettingsButton extends StatelessWidget {
  const _LyricsSettingsButton({required this.parsed});

  final ParsedLyrics parsed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: '歌词设置',
      onPressed: () => showLyricsSettingsSheet(
        context,
        hasTranslation: parsed.hasTranslation,
        hasRomanization: parsed.hasRomanization,
      ),
      style: IconButton.styleFrom(
        backgroundColor: Colors.black.withValues(alpha: .30),
        foregroundColor: Colors.white.withValues(alpha: .86),
        fixedSize: const Size.square(34),
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
      ),
      icon: const Icon(Icons.tune_rounded, size: 18),
    );
  }
}
