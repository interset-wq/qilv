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
/// supply menu entries for rename/delete actions. Pass [searchHint] to expose a
/// compact search button that expands into a header search field on tap.
class PlaylistDetailTopBar extends StatefulWidget {
  const PlaylistDetailTopBar({
    super.key,
    required this.label,
    required this.onBack,
    this.action,
    this.menuItems = const [],
    this.onMenuSelected,
    this.menuTooltip = '歌单操作',
    this.searchHint,
    this.onSearchChanged,
  });

  final String label;
  final VoidCallback onBack;
  final Widget? action;
  final List<PopupMenuEntry<String>> menuItems;
  final ValueChanged<String>? onMenuSelected;
  final String menuTooltip;
  final String? searchHint;
  final ValueChanged<String>? onSearchChanged;

  @override
  State<PlaylistDetailTopBar> createState() => _PlaylistDetailTopBarState();
}

class _PlaylistDetailTopBarState extends State<PlaylistDetailTopBar> {
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _searchFocus.removeListener(_handleFocusChange);
    _searchFocus.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!_searchFocus.hasFocus && _searching) {
      _closeSearch();
    }
  }

  void _openSearch() {
    if (_searching) return;
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _searching) _searchFocus.requestFocus();
    });
  }

  void _closeSearch() {
    if (!_searching) return;
    final hadQuery = _searchController.text.isNotEmpty;
    _searchController.clear();
    setState(() => _searching = false);
    _searchFocus.unfocus();
    if (hadQuery) widget.onSearchChanged?.call('');
  }

  void _handleSearchChanged(String value) {
    setState(() {});
    widget.onSearchChanged?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasMenu = widget.menuItems.isNotEmpty;
    final canSearch = widget.searchHint != null;
    if (_searching) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
        child: Row(
          children: [
            PlaylistGlassIconButton(
              icon: Icons.close_rounded,
              tooltip: '退出搜索',
              onTap: _closeSearch,
            ),
            const SizedBox(width: 8),
            Expanded(child: _searchField()),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
      child: Row(
        children: [
          PlaylistGlassIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: '返回',
            onTap: widget.onBack,
          ),
          Expanded(
            child: Center(
              child: Text(
                widget.label,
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
            if (canSearch) ...[
              PlaylistGlassIconButton(
                icon: Icons.search_rounded,
                tooltip: '搜索歌单曲目',
                onTap: _openSearch,
              ),
              const SizedBox(width: 6),
            ],
            if (widget.action != null) ...[
              widget.action!,
              const SizedBox(width: 6),
            ],
            PopupMenuButton<String>(
              tooltip: widget.menuTooltip,
              color: theme.colorScheme.surface,
              position: PopupMenuPosition.under,
              onSelected: widget.onMenuSelected,
              itemBuilder: (_) => widget.menuItems,
              child: const _GlassCircleIcon(icon: Icons.more_horiz_rounded),
            ),
          ] else if (widget.action != null)
            widget.action!
          else if (canSearch)
            PlaylistGlassIconButton(
              icon: Icons.search_rounded,
              tooltip: '搜索歌单曲目',
              onTap: _openSearch,
            )
          else
            const SizedBox(width: 42),
        ],
      ),
    );
  }

  Widget _searchField() {
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .26),
        borderRadius: BorderRadius.circular(21),
      ),
      alignment: Alignment.center,
      child: TextField(
        controller: _searchController,
        focusNode: _searchFocus,
        autofocus: true,
        onChanged: _handleSearchChanged,
        onTapOutside: (_) => _searchFocus.unfocus(),
        textInputAction: TextInputAction.search,
        cursorColor: Colors.white,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        decoration: InputDecoration(
          isDense: true,
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          hintText: widget.searchHint,
          hintStyle: TextStyle(
            color: Colors.white.withValues(alpha: .58),
            fontSize: 13.5,
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 19,
            color: Colors.white.withValues(alpha: .72),
          ),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 38,
            minHeight: 42,
          ),
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
                  tooltip: '清空搜索',
                  onPressed: () {
                    _searchController.clear();
                    _handleSearchChanged('');
                  },
                  icon: Icon(
                    Icons.close_rounded,
                    size: 17,
                    color: Colors.white.withValues(alpha: .82),
                  ),
                ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 4,
            vertical: 11,
          ),
        ),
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
