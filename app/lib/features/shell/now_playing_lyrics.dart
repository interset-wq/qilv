import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/lyrics.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../core/player_controller.dart';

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

  Future<String> _load() async {
    final track = widget.track;
    if (track.isRemote) {
      final payload = track.remotePayload;
      if (payload == null) return '';
      final remote = RemoteTrack.fromJson(
        Map<String, dynamic>.from(payload),
        fallbackSource: track.remoteSource,
      );
      return context.read<OnlineController>().fetchLyrics(remote);
    }
    return context.read<ApiClient>().trackLyrics(track.path);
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
          return _message('无法读取歌词\n${snapshot.error}');
        }
        final raw = (snapshot.data ?? '').trim();
        if (raw.isEmpty) {
          return _message(
            widget.track.isRemote ? '暂无歌词' : '未找到本地歌词\n把同名 .lrc 文件放在音频文件旁即可显示',
          );
        }
        final parsed = parseLyrics(raw);
        if (!parsed.isTimed) {
          if (parsed.plain.trim().isEmpty) return _message('暂无歌词');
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
        return Consumer<PlayerController>(
          builder: (context, player, _) =>
              _TimedLyrics(parsed: parsed, position: player.position),
        );
      },
    );
  }

  Widget _message(String message) => Center(
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: Colors.white.withValues(alpha: .62),
        fontSize: 13,
        height: 1.6,
      ),
    ),
  );
}

class _TimedLyrics extends StatefulWidget {
  const _TimedLyrics({required this.parsed, required this.position});

  final ParsedLyrics parsed;
  final Duration position;

  @override
  State<_TimedLyrics> createState() => _TimedLyricsState();
}

class _TimedLyricsState extends State<_TimedLyrics> {
  late List<GlobalKey> _keys;
  int _active = -1;

  @override
  void initState() {
    super.initState();
    _keys = List.generate(widget.parsed.lines.length, (_) => GlobalKey());
    _active = widget.parsed.activeIndexAt(widget.position);
    _scheduleScroll(_active);
  }

  @override
  void didUpdateWidget(covariant _TimedLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    final active = widget.parsed.activeIndexAt(widget.position);
    if (active != _active) {
      _active = active;
      _scheduleScroll(active);
    }
  }

  void _scheduleScroll(int index) {
    if (index < 0 || index >= _keys.length) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _keys[index].currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: .42,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.parsed.lines;
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 92),
      itemCount: lines.length,
      itemBuilder: (context, index) {
        final line = lines[index];
        final active = index == _active;
        return Padding(
          key: _keys[index],
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(
            children: [
              Text(
                line.text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: active
                      ? Colors.white
                      : Colors.white.withValues(alpha: .46),
                  fontSize: active ? 16.5 : 14.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  height: 1.4,
                ),
              ),
              if (line.translation.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    line.translation,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: active ? .82 : .34),
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
              if (line.romanization.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(
                    line.romanization,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: active ? .58 : .26),
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      height: 1.35,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
