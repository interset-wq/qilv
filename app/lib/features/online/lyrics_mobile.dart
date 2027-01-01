import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/lyrics.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../shared/cover_art.dart';
import '../shared/karaoke_lyrics.dart';
import '../shared/lyrics_settings_sheet.dart';

/// Immersive mobile lyrics screen with a dark gradient, compact player header,
/// karaoke lyrics, settings, and source switching.
class MobileLyricsView extends StatefulWidget {
  const MobileLyricsView({
    super.key,
    required this.track,
    required this.parsed,
    required this.sourceLabel,
    required this.loading,
    required this.error,
    required this.onChangeSource,
  });

  final LocalTrack? track;
  final ParsedLyrics parsed;
  final String sourceLabel;
  final bool loading;
  final String? error;
  final VoidCallback? onChangeSource;

  @override
  State<MobileLyricsView> createState() => _MobileLyricsViewState();
}

class _MobileLyricsViewState extends State<MobileLyricsView> {
  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF172833), Color(0xFF121F29), Color(0xFF0D171E)],
        ),
      ),
      child: SafeArea(
        top: false,
        child: track == null
            ? _emptyState()
            : Column(
                children: [
                  _playerHeader(context, track),
                  const SizedBox(height: 10),
                  _headerRow(),
                  const SizedBox(height: 6),
                  Expanded(child: _lyricsArea(track)),
                ],
              ),
      ),
    );
  }

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lyrics_outlined,
              size: 52,
              color: Colors.white.withValues(alpha: .35),
            ),
            const SizedBox(height: 16),
            const Text(
              '还没有正在播放的歌曲',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '从曲库或在线页面播放一首歌，歌词会跟随进度显示在这里。',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .55),
                fontSize: 13,
                height: 1.6,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _playerHeader(BuildContext context, LocalTrack track) {
    final subtitle = [
      if (track.artist.isNotEmpty) track.artist,
      if (track.album.isNotEmpty) track.album,
    ].join(' · ');
    return Selector<
      PlayerController,
      ({bool playing, Duration position, Duration duration})
    >(
      selector: (_, player) => (
        playing: player.playing,
        position: player.position,
        duration: player.duration,
      ),
      builder: (context, state, _) {
        final player = context.read<PlayerController>();
        final total = state.duration > Duration.zero
            ? state.duration
            : Duration(seconds: track.duration);
        final totalMs = total.inMilliseconds;
        final progress = totalMs <= 0
            ? 0.0
            : (state.position.inMilliseconds / totalMs).clamp(0.0, 1.0);
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 14, 0),
          child: Column(
            children: [
              Row(
                children: [
                  QilvTrackCover(track: track, size: 48, radius: 13),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: .58),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: state.playing ? '暂停' : '播放',
                    onPressed: player.toggle,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF172333),
                      fixedSize: const Size.square(42),
                    ),
                    icon: Icon(
                      state.playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 25,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress.toDouble(),
                  minHeight: 3,
                  backgroundColor: Colors.white.withValues(alpha: .12),
                  color: const Color(0xFF6FCDBB),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(
                    _format(state.position),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .48),
                      fontSize: 10.5,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _format(total),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .48),
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _headerRow() {
    final parsed = widget.parsed;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.sourceLabel.isEmpty ? '同步歌词' : widget.sourceLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .5),
                fontSize: 11.5,
              ),
            ),
          ),
          if (parsed.isTimed)
            IconButton(
              tooltip: '歌词设置',
              onPressed: () => showLyricsSettingsSheet(
                context,
                hasTranslation: parsed.hasTranslation,
                hasRomanization: parsed.hasRomanization,
              ),
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              icon: Icon(
                Icons.tune_rounded,
                size: 18,
                color: Colors.white.withValues(alpha: .72),
              ),
            ),
          if (widget.onChangeSource != null)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: IconButton(
                tooltip: '更换歌词来源',
                onPressed: widget.onChangeSource,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 34,
                  height: 34,
                ),
                icon: Icon(
                  Icons.swap_horiz_rounded,
                  size: 19,
                  color: Colors.white.withValues(alpha: .72),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _lyricsArea(LocalTrack track) {
    if (widget.loading) {
      return const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          color: Color(0xFF86D3C0),
        ),
      );
    }
    if (widget.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off_rounded,
                size: 36,
                color: Colors.white.withValues(alpha: .42),
              ),
              const SizedBox(height: 12),
              Text(
                widget.error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFE3C7A3),
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
              if (widget.onChangeSource != null) ...[
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: widget.onChangeSource,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: .14),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  child: const Text('更换歌词来源'),
                ),
              ],
            ],
          ),
        ),
      );
    }
    final parsed = widget.parsed;
    if (parsed.plain.isEmpty && parsed.lines.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '这个来源没有返回歌词',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .86),
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '可以更换歌词来源，或把同名 .lrc 文件放在本地音频旁。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .5),
                  fontSize: 12.5,
                  height: 1.6,
                ),
              ),
              if (widget.onChangeSource != null) ...[
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: widget.onChangeSource,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: .14),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  child: const Text('更换歌词来源'),
                ),
              ],
            ],
          ),
        ),
      );
    }
    if (!parsed.isTimed) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(26, 18, 26, 26),
        child: SelectableText(
          parsed.plain,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xFFE8F0EE),
            fontSize: 16,
            height: 1.9,
          ),
        ),
      );
    }
    return Selector<PlayerController, Duration>(
      selector: (_, player) => player.position,
      builder: (context, position, _) => KaraokeLyricsView(
        parsed: parsed,
        position: position,
        onSeek: context.read<PlayerController>().seek,
        fontSize: 15.5,
        activeFontSize: 19.5,
        padding: const EdgeInsets.symmetric(horizontal: 22),
      ),
    );
  }

  static String _format(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}
