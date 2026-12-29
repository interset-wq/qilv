import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/lyrics.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../../theme/qilv_art.dart';

/// Immersive mobile lyrics screen with a dark gradient, compact player header,
/// mode pills, and auto-scrolling synced lines.
class MobileLyricsView extends StatefulWidget {
  const MobileLyricsView({
    super.key,
    required this.track,
    required this.parsed,
    required this.sourceLabel,
    required this.loading,
    required this.error,
    required this.modeIndex,
    required this.onModeChanged,
    required this.onChangeSource,
  });

  final LocalTrack? track;
  final ParsedLyrics parsed;
  final String sourceLabel;
  final bool loading;
  final String? error;
  final int modeIndex;
  final ValueChanged<int> onModeChanged;
  final VoidCallback? onChangeSource;

  @override
  State<MobileLyricsView> createState() => _MobileLyricsViewState();
}

class _MobileLyricsViewState extends State<MobileLyricsView> {
  final _scroll = ScrollController();
  int _lastActive = -1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _followActive(int active, int count) {
    if (active < 0 || active == _lastActive || !_scroll.hasClients) return;
    _lastActive = active;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final target = (active * 62.0 - 130).clamp(
        0.0,
        _scroll.position.maxScrollExtent,
      );
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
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
                  _playerHeader(context, player, track),
                  const SizedBox(height: 10),
                  _modeRow(),
                  const SizedBox(height: 6),
                  Expanded(child: _lyricsArea(player, track)),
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

  Widget _playerHeader(
    BuildContext context,
    PlayerController player,
    LocalTrack track,
  ) {
    final total = player.duration > Duration.zero
        ? player.duration
        : Duration(seconds: track.duration);
    final totalMs = total.inMilliseconds;
    final progress = totalMs <= 0
        ? 0.0
        : (player.position.inMilliseconds / totalMs).clamp(0.0, 1.0);
    final subtitle = [
      if (track.artist.isNotEmpty) track.artist,
      if (track.album.isNotEmpty) track.album,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 14, 0),
      child: Column(
        children: [
          Row(
            children: [
              QilvCoverTile(
                seed: track.path.isNotEmpty ? track.path : track.title,
                size: 48,
                radius: 13,
              ),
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
                tooltip: player.playing ? '暂停' : '播放',
                onPressed: player.toggle,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF172333),
                  fixedSize: const Size.square(42),
                ),
                icon: Icon(
                  player.playing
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
                _format(player.position),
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
  }

  Widget _modeRow() {
    final parsed = widget.parsed;
    final modes = <(int, String, bool)>[
      (0, '原文', true),
      (1, '译文', parsed.hasTranslation),
      (2, '罗马音', parsed.hasRomanization),
    ];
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
          for (final (index, label, enabled) in modes)
            if (enabled)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: _ModePill(
                  label: label,
                  active: widget.modeIndex == index,
                  onTap: () => widget.onModeChanged(index),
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

  Widget _lyricsArea(PlayerController player, LocalTrack track) {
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
    final active = parsed.activeIndexAt(player.position);
    _followActive(active, parsed.lines.length);
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 34),
      itemCount: parsed.lines.length,
      itemBuilder: (context, index) {
        final line = parsed.lines[index];
        final current = index == active;
        final primary = switch (widget.modeIndex) {
          1 => line.translation.isEmpty ? line.text : line.translation,
          2 => line.romanization.isEmpty ? line.text : line.romanization,
          _ => line.text,
        };
        final secondary = widget.modeIndex == 0
            ? [
                if (line.translation.isNotEmpty) line.translation,
                if (line.romanization.isNotEmpty) line.romanization,
              ].join('  ')
            : '';
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Column(
            children: [
              Text(
                primary,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: current
                      ? Colors.white
                      : Colors.white.withValues(alpha: .46),
                  fontSize: current ? 21 : 16,
                  fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                  height: 1.4,
                ),
              ),
              if (current && secondary.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  secondary,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF80CCBA),
                    fontSize: 12.5,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  static String _format(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active
          ? const Color(0xFF2E7C6C)
          : Colors.white.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              color: active
                  ? Colors.white
                  : Colors.white.withValues(alpha: .72),
              fontSize: 11.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
