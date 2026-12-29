import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../assistant/assistant_page.dart';
import '../discover/discover_page.dart';
import '../library/library_page.dart';
import '../toolbox/toolbox_page.dart';
import 'keyboard_shortcuts.dart';
import 'player_bar.dart';

class _NavItem {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.mobileLabel,
  });

  final IconData icon;
  final String label;
  final String mobileLabel;
}

const _navItems = <_NavItem>[
  _NavItem(icon: Icons.library_music_outlined, label: '曲库', mobileLabel: '曲库'),
  _NavItem(icon: Icons.explore_outlined, label: '发现', mobileLabel: '发现'),
  _NavItem(icon: Icons.tune_rounded, label: '工具箱', mobileLabel: '工具箱'),
  _NavItem(icon: Icons.forum_outlined, label: '栖律助手', mobileLabel: '助手'),
];

const _playlistDots = <Color>[
  Color(0xFFE9B477),
  Color(0xFF7DAAA3),
  Color(0xFFA9A0C1),
  Color(0xFF9CB4C9),
  Color(0xFFD9A19A),
];

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _destination = 0;
  final _selectedPlaylist = ValueNotifier<int?>(null);

  @override
  void dispose() {
    _selectedPlaylist.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (index < 0 || index >= _navItems.length || index == _destination) {
      return;
    }
    setState(() => _destination = index);
  }

  void _openPlaylist(int id) {
    _selectedPlaylist.value = id;
    _select(0);
  }

  PlayerController? _player() {
    try {
      return context.read<PlayerController>();
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final library = context.watch<LibraryController>();
    final pages = [
      LibraryPage(playlistSelection: _selectedPlaylist),
      const DiscoverPage(),
      const ToolboxPage(),
      const AssistantPage(),
    ];
    final shortcuts = QilvKeyboardShortcuts(
      onSelectTab: _select,
      onPlayPause: () {
        final player = _player();
        if (player?.current != null) player!.toggle();
      },
      onNext: () {
        final player = _player();
        if (player?.current != null) player!.next();
      },
      onPrevious: () {
        final player = _player();
        if (player?.current != null) player!.previous();
      },
      onSeekBy: (delta) {
        final player = _player();
        if (player?.current == null) return;
        final target = player!.position + delta;
        player.seek(
          target < Duration.zero
              ? Duration.zero
              : (player.duration > Duration.zero && target > player.duration
                    ? player.duration
                    : target),
        );
      },
      child: Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              if (wide) _sidebar(context, library),
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: IndexedStack(index: _destination, children: pages),
                    ),
                    const PlayerBar(),
                    if (!wide) _bottomNav(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return shortcuts;
  }

  Widget _bottomNav(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: Semantics(
        label: '主导航',
        container: true,
        child: NavigationBar(
          selectedIndex: _destination,
          destinations: [
            for (final item in _navItems)
              NavigationDestination(
                icon: Icon(item.icon),
                label: item.mobileLabel,
              ),
          ],
          onDestinationSelected: _select,
        ),
      ),
    );
  }

  Widget _sidebar(BuildContext context, LibraryController library) {
    final theme = Theme.of(context);
    final playlists = library.playlists;
    return Container(
      width: 228,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(right: BorderSide(color: theme.dividerColor)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 27, 15, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 0, 13, 34),
              child: Row(
                children: [
                  SvgPicture.asset(
                    'assets/brand/qilv-mark.svg',
                    width: 34,
                    height: 34,
                    semanticsLabel: '栖律标志',
                  ),
                  const SizedBox(width: 11),
                  Text(
                    '栖律',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.4,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      'QILV',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.4,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 0, 13, 9),
              child: Text(
                '你的音乐空间',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 11,
                  letterSpacing: .3,
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: .75,
                  ),
                ),
              ),
            ),
            Semantics(
              label: '主导航',
              container: true,
              child: Column(
                children: [
                  for (var index = 0; index < _navItems.length; index++)
                    _sideItem(
                      context,
                      index,
                      count: index == 0 ? library.tracks.length : null,
                    ),
                ],
              ),
            ),
            if (playlists.isEmpty)
              const Spacer()
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 25, 10, 0),
                child: Divider(height: 1, color: theme.dividerColor),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 20, 13, 9),
                child: Text(
                  '我的歌单',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    letterSpacing: .3,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: .75,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _playlistList(context, playlists),
                ),
              ),
            ],
            if (playlists.isNotEmpty) const SizedBox(height: 12),
            _localNote(context),
          ],
        ),
      ),
    );
  }

  Widget _playlistList(BuildContext context, List<PlaylistInfo> playlists) {
    return ValueListenableBuilder<int?>(
      valueListenable: _selectedPlaylist,
      builder: (context, selectedId, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < playlists.length; i++)
              _playlistItem(context, playlists[i], i, selectedId),
          ],
        );
      },
    );
  }

  Widget _playlistItem(
    BuildContext context,
    PlaylistInfo playlist,
    int index,
    int? selectedId,
  ) {
    final theme = Theme.of(context);
    final selected = selectedId == playlist.id && _destination == 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
        button: true,
        selected: selected,
        label: '歌单 ${playlist.name}',
        onTap: () => _openPlaylist(playlist.id),
        child: ExcludeSemantics(
          child: Material(
            color: selected
                ? theme.colorScheme.primaryContainer.withValues(alpha: .6)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: () => _openPlaylist(playlist.id),
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                height: 36,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _playlistDots[index % _playlistDots.length],
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          playlist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 13,
                            color: selected
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _localNote(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: .58),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.shield_outlined,
                size: 15,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '音乐留在你的设备',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '本地优先 · 由你掌握',
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sideItem(BuildContext context, int index, {int? count}) {
    final theme = Theme.of(context);
    final selected = _destination == index;
    final item = _navItems[index];
    final inactive = theme.colorScheme.onSurfaceVariant;
    final color = selected ? theme.colorScheme.primary : inactive;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        selected: selected,
        button: true,
        label: item.label,
        onTap: () => _select(index),
        child: ExcludeSemantics(
          child: Material(
            color: selected
                ? theme.colorScheme.primaryContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () => _select(index),
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 43,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  child: Row(
                    children: [
                      Icon(item.icon, size: 19, color: color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 13,
                            color: color,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                      if (count != null)
                        Text(
                          '$count',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11,
                            color: inactive.withValues(alpha: .8),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
