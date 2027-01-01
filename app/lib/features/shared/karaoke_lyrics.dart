import 'package:material_ui/material_ui.dart';

import '../../core/lyrics.dart';
import '../../core/lyrics_preferences.dart';

/// Karaoke-style timed lyrics with smooth per-word fill, tap-to-seek, manual
/// scroll pause, and persisted translation/romanization/size/offset settings.
class KaraokeLyricsView extends StatefulWidget {
  const KaraokeLyricsView({
    super.key,
    required this.parsed,
    required this.position,
    this.onSeek,
    this.fontSize = 15.0,
    this.activeFontSize,
    this.activeColor = Colors.white,
    this.inactiveColor,
    this.translationActiveColor = const Color(0xFF86D3C0),
    this.translationInactiveColor,
    this.romanizationActiveColor,
    this.romanizationInactiveColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 22),
    this.alignment = .42,
    this.scrollDuration = const Duration(milliseconds: 320),
    this.showReturnButton = true,
  });

  final ParsedLyrics parsed;
  final Duration position;
  final ValueChanged<Duration>? onSeek;
  final double fontSize;
  final double? activeFontSize;
  final Color activeColor;
  final Color? inactiveColor;
  final Color translationActiveColor;
  final Color? translationInactiveColor;
  final Color? romanizationActiveColor;
  final Color? romanizationInactiveColor;
  final EdgeInsets padding;
  final double alignment;
  final Duration scrollDuration;
  final bool showReturnButton;

  @override
  State<KaraokeLyricsView> createState() => _KaraokeLyricsViewState();
}

class _KaraokeLyricsViewState extends State<KaraokeLyricsView> {
  final _scroll = ScrollController();
  final LyricsPreferences _prefs = LyricsPreferences.instance;
  late List<GlobalKey> _keys;
  int _active = -2;
  bool _following = true;

  @override
  void initState() {
    super.initState();
    _keys = _makeKeys(widget.parsed.lines.length);
    _prefs.addListener(_onPreferencesChanged);
  }

  @override
  void didUpdateWidget(covariant KaraokeLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.parsed.lines.length != widget.parsed.lines.length) {
      _keys = _makeKeys(widget.parsed.lines.length);
      _active = -2;
      if (_following) _scheduleScrollAfterFrame();
    }
  }

  @override
  void dispose() {
    _prefs.removeListener(_onPreferencesChanged);
    _scroll.dispose();
    super.dispose();
  }

  List<GlobalKey> _makeKeys(int count) =>
      List.generate(count, (_) => GlobalKey());

  void _onPreferencesChanged() {
    if (!mounted) return;
    setState(() {});
    _scheduleScrollAfterFrame();
  }

  void _scheduleScrollAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollToActive();
    });
  }

  void _scrollToActive() {
    if (!_following) return;
    if (_active < 0 || _active >= _keys.length) return;
    final target = _keys[_active].currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      alignment: widget.alignment,
      duration: widget.scrollDuration,
      curve: Curves.easeOutCubic,
    );
  }

  void _onUserScroll(ScrollStartNotification notification) {
    if (notification.dragDetails == null) return;
    if (!_following) return;
    setState(() => _following = false);
  }

  void _resumeFollow() {
    setState(() => _following = true);
    _scrollToActive();
  }

  void _seekTo(LyricLine line) {
    final onSeek = widget.onSeek;
    if (onSeek == null) return;
    var target = line.time - Duration(milliseconds: _prefs.offsetMs);
    if (target.isNegative) target = Duration.zero;
    setState(() => _following = true);
    onSeek(target);
    _scheduleScrollAfterFrame();
  }

  double _lineProgress(LyricLine line, Duration position) {
    if (!line.hasWordTimings) return 1.0;
    final words = line.words;
    var totalWeight = 0.0;
    for (final word in words) {
      totalWeight += word.text.runes.length.clamp(1, 1000).toDouble();
    }
    if (totalWeight <= 0) return 1.0;
    final posMs = position.inMilliseconds;
    var completed = 0.0;
    for (final word in words) {
      final weight = word.text.runes.length.clamp(1, 1000).toDouble();
      final startMs = word.start.inMilliseconds;
      final endMs = (word.end ?? word.start).inMilliseconds;
      if (posMs >= endMs) {
        completed += weight;
        continue;
      }
      if (posMs <= startMs) break;
      if (endMs > startMs) {
        completed += weight * (posMs - startMs) / (endMs - startMs);
      }
      break;
    }
    return (completed / totalWeight).clamp(0.0, 1.0);
  }

  Widget _lineText(LyricLine line, {required bool active}) {
    final prefs = _prefs;
    final scale = prefs.fontScale;
    final baseSize = widget.fontSize * scale;
    final activeSize =
        (widget.activeFontSize ?? widget.fontSize * 1.18) * scale;
    final fontSize = active ? activeSize : baseSize;
    final style = TextStyle(
      color: active ? widget.activeColor : _inactiveColor,
      fontSize: fontSize,
      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
      height: 1.4,
    );
    if (!active || !line.hasWordTimings) {
      return Text(line.text, textAlign: TextAlign.center, style: style);
    }
    final progress = _lineProgress(line, _effectivePosition);
    final sung = widget.activeColor;
    final pending = widget.activeColor.withValues(alpha: .34);
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) {
        if (progress <= 0) {
          return LinearGradient(colors: [pending, pending])
              .createShader(bounds);
        }
        if (progress >= 1) {
          return LinearGradient(colors: [sung, sung]).createShader(bounds);
        }
        return LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [sung, sung, pending, pending],
          stops: [0, progress, progress, 1],
        ).createShader(bounds);
      },
      child: Text(
        line.text,
        textAlign: TextAlign.center,
        style: style.copyWith(color: Colors.white),
      ),
    );
  }

  Duration get _effectivePosition =>
      widget.position + Duration(milliseconds: _prefs.offsetMs);

  Color get _inactiveColor =>
      widget.inactiveColor ?? widget.activeColor.withValues(alpha: .46);

  @override
  Widget build(BuildContext context) {
    final parsed = widget.parsed;
    final effective = _effectivePosition;
    final active = parsed.activeIndexAt(effective);
    if (active != _active) {
      _active = active;
      if (_following) _scheduleScrollAfterFrame();
    }
    final prefs = _prefs;
    return Stack(
      children: [
        Positioned.fill(
          child: NotificationListener<ScrollStartNotification>(
            onNotification: (notification) {
              _onUserScroll(notification);
              return false;
            },
            child: LayoutBuilder(
              builder: (context, viewport) {
                final verticalInset = (viewport.maxHeight * .40).clamp(
                  52.0,
                  220.0,
                );
                return ListView.builder(
                  controller: _scroll,
                  padding: EdgeInsets.fromLTRB(
                    widget.padding.left,
                    verticalInset + widget.padding.top,
                    widget.padding.right,
                    verticalInset + widget.padding.bottom,
                  ),
                  itemCount: parsed.lines.length,
                  itemBuilder: (context, index) {
                    final line = parsed.lines[index];
                    final isActive = index == active;
                    final translation = prefs.showTranslation
                        ? line.translation
                        : '';
                    final romanization = prefs.showRomanization
                        ? line.romanization
                        : '';
                    return GestureDetector(
                      key: _keys[index],
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onSeek == null ? null : () => _seekTo(line),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          children: [
                            _lineText(line, active: isActive),
                            if (translation.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(
                                  translation,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: isActive
                                        ? widget.translationActiveColor
                                        : widget.translationInactiveColor ??
                                              Colors.white.withValues(
                                                alpha: .36,
                                              ),
                                    fontSize:
                                        (isActive ? 12.8 : 12.0) *
                                        prefs.fontScale,
                                    fontWeight: isActive
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            if (romanization.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  romanization,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: isActive
                                        ? widget.romanizationActiveColor ??
                                              Colors.white.withValues(
                                                alpha: .62,
                                              )
                                        : widget.romanizationInactiveColor ??
                                              Colors.white.withValues(
                                                alpha: .26,
                                              ),
                                    fontSize: 11.5 * prefs.fontScale,
                                    fontStyle: FontStyle.italic,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
        if (!_following && widget.showReturnButton && _active >= 0)
          Positioned(
            left: 0,
            right: 0,
            bottom: 10,
            child: Center(
              child: FilledButton.tonalIcon(
                onPressed: _resumeFollow,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: .48),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: .18),
                    ),
                  ),
                ),
                icon: const Icon(Icons.my_location_rounded, size: 15),
                label: const Text(
                  '回到当前',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
