import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/assistant_controller.dart';
import '../../core/library_controller.dart';
import '../../core/models.dart';
import '../../core/player_controller.dart';
import '../../core/settings_controller.dart';
import '../assistant/assistant_page.dart';
import '../discover/discover_page.dart';
import '../library/library_page.dart';
import '../shared/qilv_logo.dart';
import '../library/local_playlist_page.dart';
import '../online/collections_page.dart';
import '../online/lyrics_page.dart';
import '../online/rankings_page.dart';
import '../online/sources_page.dart';
import '../settings/settings_page.dart';
import '../toolbox/toolbox_page.dart';
import 'keyboard_shortcuts.dart';
import 'now_playing_sheet.dart';
import 'player_bar.dart';
import 'shell_navigation.dart';
import 'topbar.dart';

class _NavItem {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.screen,
  });

  final IconData icon;
  final String label;
  final ShellScreen screen;
}

const _settingsItem = _NavItem(
  icon: Icons.settings_outlined,
  label: '设置',
  screen: ShellScreen.settings,
);

const _primaryItems = <_NavItem>[
  _NavItem(
    icon: Icons.library_music_outlined,
    label: '曲库',
    screen: ShellScreen.library,
  ),
  _NavItem(
    icon: Icons.explore_outlined,
    label: '发现',
    screen: ShellScreen.discover,
  ),
  _NavItem(icon: Icons.tune_rounded, label: '工具箱', screen: ShellScreen.toolbox),
  _NavItem(
    icon: Icons.forum_outlined,
    label: '栖律助手',
    screen: ShellScreen.assistant,
  ),
  _settingsItem,
];

const _onlineItems = <_NavItem>[
  _NavItem(
    icon: Icons.leaderboard_outlined,
    label: '榜单',
    screen: ShellScreen.rankings,
  ),
  _NavItem(
    icon: Icons.album_outlined,
    label: '歌单与专辑',
    screen: ShellScreen.collections,
  ),
  _NavItem(
    icon: Icons.lyrics_outlined,
    label: '同步歌词',
    screen: ShellScreen.lyrics,
  ),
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

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  ShellScreen _screen = ShellScreen.library;
  ShellScreen _secondaryReturn = ShellScreen.discover;
  LibrarySection _librarySection = LibrarySection.songs;
  bool _nowPlaying = false;
  final GlobalKey _bottomControlsKey = GlobalKey();
  double _bottomControlsHeight = 0;
  DateTime? _backgroundedAt;
  DateTime? _lastAutoRefreshAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgroundedAt ??= DateTime.now();
      return;
    }
    if (state != AppLifecycleState.resumed || _backgroundedAt == null) return;
    _backgroundedAt = null;
    if (!mounted) return;
    final now = DateTime.now();
    if (_lastAutoRefreshAt != null &&
        now.difference(_lastAutoRefreshAt!) < const Duration(minutes: 5)) {
      return;
    }
    final settings = context.read<SettingsController>();
    if (!settings.autoRefreshLibrary) return;
    final library = context.read<LibraryController>();
    if (library.scanning) return;
    _lastAutoRefreshAt = now;
    unawaited(library.rescan(scanAllRoots: true).catchError((_) => 0));
  }

  void _measureBottomControls() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final height = _bottomControlsKey.currentContext?.size?.height ?? 0;
      if ((height - _bottomControlsHeight).abs() < 0.5) return;
      setState(() => _bottomControlsHeight = height);
    });
  }

  void _openNowPlaying() {
    if (_nowPlaying) return;
    setState(() => _nowPlaying = true);
  }

  void _closeNowPlaying() {
    if (!_nowPlaying) return;
    setState(() => _nowPlaying = false);
  }

  void _openQueueFromNowPlaying() {
    setState(() => _nowPlaying = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showQueueSheet(context);
    });
  }

  void _navigate(ShellScreen screen, {bool root = false}) {
    if (screen == _screen) return;
    setState(() {
      if (screen.isSecondary) {
        _secondaryReturn = _screen;
      }
      _screen = screen;
      if (screen != ShellScreen.library) {
        // Playlist highlight only applies while the library is visible.
      }
    });
  }

  void _back() {
    if (!_screen.isSecondary) return;
    final target = _secondaryReturn;
    setState(() {
      _screen = target.isSecondary ? ShellScreen.discover : target;
    });
  }

  void _selectPrimary(int index) {
    final items = _visiblePrimaryItems(_settingsOrNull(), _assistantOrNull());
    if (index < 0 || index >= items.length) return;
    _navigate(items[index].screen, root: true);
  }

  SettingsController? _settingsOrNull() {
    try {
      return context.read<SettingsController>();
    } catch (_) {
      return null;
    }
  }

  AssistantController? _assistantOrNull() {
    try {
      return context.read<AssistantController>();
    } catch (_) {
      return null;
    }
  }

  List<_NavItem> _visiblePrimaryItems(
    SettingsController? settings,
    AssistantController? assistant,
  ) {
    final showToolbox = settings?.showToolbox ?? true;
    final showAssistant =
        (settings?.showAssistant ?? false) && (assistant?.hasApiKey ?? false);
    return [
      for (final item in _primaryItems)
        if ((item.screen != ShellScreen.toolbox || showToolbox) &&
            (item.screen != ShellScreen.assistant || showAssistant))
          item,
    ];
  }

  void _selectLibrarySection(LibrarySection section) {
    if (_librarySection == section) return;
    setState(() => _librarySection = section);
  }

  PlayerController? _player() {
    try {
      return context.read<PlayerController>();
    } catch (_) {
      return null;
    }
  }

  Widget _pageFor(ShellScreen screen) => switch (screen) {
    ShellScreen.library => const LibraryPage(),
    ShellScreen.discover => const DiscoverPage(),
    ShellScreen.toolbox => const ToolboxPage(),
    ShellScreen.assistant => const AssistantPage(),
    ShellScreen.rankings => const RankingsPage(),
    ShellScreen.collections => const CollectionsPage(),
    ShellScreen.lyrics => const LyricsPage(),
    ShellScreen.sources => const SourcesPage(),
    ShellScreen.settings => SettingsPage(
      embedded: true,
      onOpenSources: () => _navigate(ShellScreen.sources),
      onOpenToolbox: () => _navigate(ShellScreen.toolbox),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;
    final narrow = width < 620;
    final nowPlaying = _nowPlaying;
    final theme = Theme.of(context);
    _measureBottomControls();
    final media = MediaQuery.of(context);
    final snackBarBottom = nowPlaying
        ? 12.0
        : math.max(0.0, _bottomControlsHeight - media.padding.bottom + 12);
    final shellTheme = theme.copyWith(
      snackBarTheme: theme.snackBarTheme.copyWith(
        insetPadding: EdgeInsets.fromLTRB(15, 5, 15, snackBarBottom),
      ),
    );
    final library = context.watch<LibraryController>();
    final settings = context.watch<SettingsController>();
    final assistant = context.watch<AssistantController>();
    final visiblePrimary = _visiblePrimaryItems(settings, assistant);
    final assistantVisible = visiblePrimary.any(
      (item) => item.screen == ShellScreen.assistant,
    );
    final screen = _screen == ShellScreen.assistant && !assistantVisible
        ? ShellScreen.library
        : _screen;
    final lyricsDark = narrow && screen == ShellScreen.lyrics;
    final darkChrome = lyricsDark || nowPlaying;
    if (screen != _screen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _screen == ShellScreen.assistant && !assistantVisible) {
          setState(() => _screen = ShellScreen.library);
        }
      });
    }
    final shortcuts = QilvKeyboardShortcuts(
      onSelectTab: _selectPrimary,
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
      child: ShellScope(
        current: _screen,
        navigate: _navigate,
        back: _back,
        canGoBack: _screen.isSecondary,
        librarySection: _librarySection,
        selectLibrarySection: _selectLibrarySection,
        child: NowPlayingScope(
          open: _openNowPlaying,
          isOpen: nowPlaying,
          child: PopScope(
            canPop: !nowPlaying,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && nowPlaying) _closeNowPlaying();
            },
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: lyricsDark
                    ? const Color(0xFF172833)
                    : Colors.transparent,
                statusBarIconBrightness:
                    darkChrome || theme.brightness == Brightness.dark
                    ? Brightness.light
                    : Brightness.dark,
                statusBarBrightness: darkChrome
                    ? Brightness.dark
                    : theme.brightness,
                systemNavigationBarColor: nowPlaying
                    ? const Color(0xFF0E1A22)
                    : (lyricsDark
                          ? const Color(0xFF0D171E)
                          : theme.colorScheme.surface),
                systemNavigationBarIconBrightness:
                    darkChrome || theme.brightness == Brightness.dark
                    ? Brightness.light
                    : Brightness.dark,
              ),
              child: Theme(
                data: shellTheme,
                child: Scaffold(
                  resizeToAvoidBottomInset: false,
                  body: Stack(
                    fit: StackFit.expand,
                    children: [
                      IgnorePointer(
                        ignoring: nowPlaying,
                        child: ExcludeSemantics(
                          excluding: nowPlaying,
                          child: SafeArea(
                            bottom: false,
                            child: Row(
                              children: [
                                if (wide)
                                  _sidebar(
                                    context,
                                    library,
                                    visiblePrimary,
                                    screen,
                                  ),
                                Expanded(
                                  child: LayoutBuilder(
                                    builder: (context, constraints) {
                                      final keyboard = MediaQuery.viewInsetsOf(
                                        context,
                                      ).bottom;
                                      return CustomMultiChildLayout(
                                        delegate: _ShellBodyLayoutDelegate(
                                          keyboardInset: keyboard,
                                        ),
                                        children: [
                                          LayoutId(
                                            id: _ShellBodySlot.page,
                                            child: Column(
                                              children: [
                                                if (!(narrow &&
                                                        screen ==
                                                            ShellScreen
                                                                .assistant) &&
                                                    screen !=
                                                        ShellScreen.settings)
                                                  const QilvTopBar(),
                                                Expanded(
                                                  child: AnimatedSwitcher(
                                                    duration: const Duration(
                                                      milliseconds: 190,
                                                    ),
                                                    switchInCurve:
                                                        Curves.easeOutCubic,
                                                    switchOutCurve:
                                                        Curves.easeInCubic,
                                                    transitionBuilder:
                                                        (child, animation) {
                                                          final offset =
                                                              Tween<Offset>(
                                                                begin:
                                                                    const Offset(
                                                                      0.02,
                                                                      0,
                                                                    ),
                                                                end:
                                                                    Offset.zero,
                                                              ).animate(
                                                                animation,
                                                              );
                                                          return FadeTransition(
                                                            opacity: animation,
                                                            child:
                                                                SlideTransition(
                                                                  position:
                                                                      offset,
                                                                  child: child,
                                                                ),
                                                          );
                                                        },
                                                    child: KeyedSubtree(
                                                      key: ValueKey(screen),
                                                      child: _pageFor(screen),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          LayoutId(
                                            id: _ShellBodySlot.controls,
                                            child: KeyedSubtree(
                                              key: _bottomControlsKey,
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  if (!(narrow &&
                                                      screen ==
                                                          ShellScreen.lyrics))
                                                    const PlayerBar(),
                                                  if (!wide &&
                                                      screen !=
                                                          ShellScreen.lyrics)
                                                    SafeArea(
                                                      top: false,
                                                      child: _bottomNav(
                                                        context,
                                                        visiblePrimary,
                                                        screen,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          ignoring: !nowPlaying,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 240),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder: (child, animation) {
                              final slide = Tween<Offset>(
                                begin: const Offset(0, .06),
                                end: Offset.zero,
                              ).animate(animation);
                              return SlideTransition(
                                position: slide,
                                child: FadeTransition(
                                  opacity: animation,
                                  child: child,
                                ),
                              );
                            },
                            child: nowPlaying
                                ? NowPlayingView(
                                    key: const ValueKey('now-playing'),
                                    onClose: _closeNowPlaying,
                                    onOpenQueue: _openQueueFromNowPlaying,
                                  )
                                : const SizedBox.shrink(
                                    key: ValueKey('now-playing-closed'),
                                  ),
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
    return shortcuts;
  }

  Widget _bottomNav(
    BuildContext context,
    List<_NavItem> items,
    ShellScreen current,
  ) {
    final theme = Theme.of(context);
    final target = current == ShellScreen.sources
        ? ShellScreen.settings
        : current;
    final selected = items.indexWhere((item) => item.screen == target);
    final selectedIndex = selected < 0 ? 0 : selected;
    final labels = {
      ShellScreen.library: '曲库',
      ShellScreen.discover: '发现',
      ShellScreen.toolbox: '工具箱',
      ShellScreen.assistant: '助手',
      ShellScreen.settings: '设置',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(color: theme.dividerColor.withValues(alpha: .65)),
        ),
      ),
      child: Semantics(
        label: '主导航',
        container: true,
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              for (var index = 0; index < items.length; index++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: selectedIndex == index,
                    label: labels[items[index].screen],
                    child: ExcludeSemantics(
                      child: InkWell(
                        onTap: () => _selectPrimary(index),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 48,
                              height: 28,
                              decoration: BoxDecoration(
                                color: selectedIndex == index
                                    ? theme.colorScheme.primaryContainer
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                items[index].icon,
                                size: 23,
                                color: selectedIndex == index
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              labels[items[index].screen] ?? '',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10.5,
                                fontWeight: selectedIndex == index
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selectedIndex == index
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sidebar(
    BuildContext context,
    LibraryController library,
    List<_NavItem> items,
    ShellScreen current,
  ) {
    final theme = Theme.of(context);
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
              padding: const EdgeInsets.fromLTRB(13, 0, 13, 26),
              child: Row(
                children: [
                  const QilvAnimatedLogo(size: 34),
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
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _navLabel(context, '你的音乐空间'),
                    for (final item in items)
                      if (item.screen != ShellScreen.settings)
                        _sideItem(
                          context,
                          item,
                          selected: current == item.screen,
                          count:
                              item.screen == ShellScreen.library &&
                                  library.tracks.isNotEmpty
                              ? library.tracks.length
                              : null,
                          onTap: () => _navigate(item.screen, root: true),
                        ),
                    const SizedBox(height: 16),
                    _navLabel(context, '在线音乐'),
                    for (final item in _onlineItems)
                      _sideItem(
                        context,
                        item,
                        selected: current == item.screen,
                        onTap: () => _navigate(item.screen),
                      ),
                    if (library.playlists.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 20, 10, 0),
                        child: Divider(height: 1, color: theme.dividerColor),
                      ),
                      const SizedBox(height: 14),
                      _navLabel(context, '我的歌单'),
                      _playlistList(context, library.playlists),
                    ],
                    const SizedBox(height: 14),
                    _sideItem(
                      context,
                      _settingsItem,
                      selected: current == ShellScreen.settings,
                      onTap: () => _navigate(ShellScreen.settings, root: true),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            _localNote(context),
          ],
        ),
      ),
    );
  }

  Widget _navLabel(BuildContext context, String label) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(13, 0, 13, 8),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 11,
          letterSpacing: .3,
          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: .72),
        ),
      ),
    );
  }

  Widget _playlistList(BuildContext context, List<PlaylistInfo> playlists) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < playlists.length; i++)
          _playlistItem(context, playlists[i], i),
      ],
    );
  }

  Widget _playlistItem(BuildContext context, PlaylistInfo playlist, int index) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
        button: true,
        label: '歌单 ${playlist.name}',
        onTap: () => openLocalPlaylistPage(context, playlist),
        child: ExcludeSemantics(
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: () => openLocalPlaylistPage(context, playlist),
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                height: 34,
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
                            fontSize: 12.5,
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w400,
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
      padding: const EdgeInsets.all(13),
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

  Widget _sideItem(
    BuildContext context,
    _NavItem item, {
    required bool selected,
    required VoidCallback onTap,
    int? count,
  }) {
    final theme = Theme.of(context);
    final inactive = theme.colorScheme.onSurfaceVariant;
    final color = selected ? theme.colorScheme.primary : inactive;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Semantics(
        selected: selected,
        button: true,
        label: item.label,
        onTap: onTap,
        child: ExcludeSemantics(
          child: Material(
            color: selected
                ? theme.colorScheme.primaryContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 40,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  child: Row(
                    children: [
                      Icon(item.icon, size: 18, color: color),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 12.5,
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
                            fontSize: 10.5,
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

enum _ShellBodySlot { page, controls }

/// Keeps the bottom controls at the screen bottom so they stay behind the IME,
/// while shrinking the page area to end above the keyboard.
class _ShellBodyLayoutDelegate extends MultiChildLayoutDelegate {
  _ShellBodyLayoutDelegate({required this.keyboardInset});

  final double keyboardInset;

  @override
  void performLayout(Size size) {
    var controlsHeight = 0.0;
    if (hasChild(_ShellBodySlot.controls)) {
      final controlsSize = layoutChild(
        _ShellBodySlot.controls,
        BoxConstraints(maxWidth: size.width, maxHeight: size.height),
      );
      controlsHeight = controlsSize.height;
      positionChild(
        _ShellBodySlot.controls,
        Offset(0, size.height - controlsHeight),
      );
    }
    if (hasChild(_ShellBodySlot.page)) {
      final reserved = math.max(controlsHeight, keyboardInset);
      final pageHeight = math.max(0.0, size.height - reserved);
      layoutChild(
        _ShellBodySlot.page,
        BoxConstraints.tightFor(width: size.width, height: pageHeight),
      );
      positionChild(_ShellBodySlot.page, Offset.zero);
    }
  }

  @override
  bool shouldRelayout(covariant _ShellBodyLayoutDelegate oldDelegate) =>
      oldDelegate.keyboardInset != keyboardInset;
}
