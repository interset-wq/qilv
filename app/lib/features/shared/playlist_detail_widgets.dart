import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'cover_art.dart';

/// Blurred cover backdrop shared by local and remote playlist detail pages.
class PlaylistDetailBackdrop extends StatelessWidget {
  const PlaylistDetailBackdrop({
    super.key,
    required this.seed,
    required this.coverUrl,
    this.source = '',
  });

  final String seed;
  final String coverUrl;
  final String source;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: surface),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 440,
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Opacity(
                    opacity: .78,
                    child: ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                      child: Transform.scale(
                        scale: 1.22,
                        child: QilvCoverArt(
                          seed: seed,
                          size: 440,
                          width: double.infinity,
                          radius: 0,
                          coverUrl: coverUrl,
                          source: source,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0, .5, 1],
                        colors: [
                          Colors.black.withValues(alpha: .30),
                          Colors.black.withValues(alpha: .48),
                          surface,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Floating glass top bar shared by playlist detail pages. Local playlists can
/// supply menu entries for rename/delete actions.
class PlaylistDetailTopBar extends StatelessWidget {
  const PlaylistDetailTopBar({
    super.key,
    required this.label,
    required this.onBack,
    this.action,
    this.menuItems = const [],
    this.onMenuSelected,
    this.menuTooltip = '歌单操作',
  });

  final String label;
  final VoidCallback onBack;
  final Widget? action;
  final List<PopupMenuEntry<String>> menuItems;
  final ValueChanged<String>? onMenuSelected;
  final String menuTooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasMenu = menuItems.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
      child: Row(
        children: [
          PlaylistGlassIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: '返回',
            onTap: onBack,
          ),
          Expanded(
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .94),
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .2,
                ),
              ),
            ),
          ),
          if (hasMenu) ...[
            if (action != null) ...[action!, const SizedBox(width: 6)],
            PopupMenuButton<String>(
              tooltip: menuTooltip,
              color: theme.colorScheme.surface,
              position: PopupMenuPosition.under,
              onSelected: onMenuSelected,
              itemBuilder: (_) => menuItems,
              child: const _GlassCircleIcon(icon: Icons.more_horiz_rounded),
            ),
          ] else
            action ?? const SizedBox(width: 42),
        ],
      ),
    );
  }
}

/// Glass circular button used in playlist detail top bars.
class PlaylistGlassIconButton extends StatelessWidget {
  const PlaylistGlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: .28),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: 42,
            child: Icon(
              icon,
              size: 22,
              color: Colors.white.withValues(alpha: .94),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassCircleIcon extends StatelessWidget {
  const _GlassCircleIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: .28),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: SizedBox.square(
        dimension: 42,
        child: Icon(icon, size: 22, color: Colors.white.withValues(alpha: .94)),
      ),
    );
  }
}

/// Small translucent metadata tag shown in playlist hero headers.
class PlaylistHeaderTag extends StatelessWidget {
  const PlaylistHeaderTag({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: Colors.white.withValues(alpha: .88),
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Local text filter shared by local and remote playlist track surfaces.
class PlaylistTrackSearchField extends StatefulWidget {
  const PlaylistTrackSearchField({
    super.key,
    required this.hintText,
    required this.onChanged,
  });

  final String hintText;
  final ValueChanged<String> onChanged;

  @override
  State<PlaylistTrackSearchField> createState() =>
      _PlaylistTrackSearchFieldState();
}

class _PlaylistTrackSearchFieldState extends State<PlaylistTrackSearchField> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _focusNode.hasFocus) _focusNode.unfocus();
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    widget.onChanged('');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      focusNode: _focusNode,
      autofocus: false,
      onChanged: (value) {
        widget.onChanged(value);
        setState(() {});
      },
      decoration: InputDecoration(
        isDense: true,
        hintText: widget.hintText,
        prefixIcon: const Icon(Icons.search_rounded, size: 19),
        suffixIcon: _controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: '清空搜索',
                onPressed: _clear,
                icon: const Icon(Icons.close_rounded, size: 17),
              ),
      ),
    );
  }
}

/// Case-insensitive title/artist/album/extra matching for playlist filters.
bool playlistTrackMatches({
  required String title,
  required String artist,
  required String album,
  required String query,
  String extra = '',
}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return title.toLowerCase().contains(q) ||
      artist.toLowerCase().contains(q) ||
      album.toLowerCase().contains(q) ||
      extra.toLowerCase().contains(q);
}
