import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../theme/app_theme.dart';
import '../assistant/assistant_page.dart';
import '../discover/discover_page.dart';
import '../library/library_page.dart';
import '../toolbox/toolbox_page.dart';
import 'player_bar.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _destination = 0;

  static const _pages = [
    LibraryPage(),
    DiscoverPage(),
    ToolboxPage(),
    AssistantPage(),
  ];

  static const _destinations = [
    NavigationDestination(
      icon: Icon(Icons.library_music_outlined),
      label: '曲库',
    ),
    NavigationDestination(icon: Icon(Icons.explore_outlined), label: '发现'),
    NavigationDestination(icon: Icon(Icons.tune_rounded), label: '工具箱'),
    NavigationDestination(icon: Icon(Icons.forum_outlined), label: '助手'),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            if (wide) _sidebar(context),
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: IndexedStack(index: _destination, children: _pages),
                  ),
                  const PlayerBar(),
                  if (!wide)
                    NavigationBar(
                      selectedIndex: _destination,
                      destinations: _destinations,
                      onDestinationSelected: (index) {
                        setState(() => _destination = index);
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sidebar(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 232,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(right: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 16, 34),
            child: Row(
              children: [
                SvgPicture.asset(
                  'assets/brand/qilv-mark.svg',
                  width: 36,
                  height: 36,
                ),
                const SizedBox(width: 11),
                Text(
                  '栖律',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(
              '你的音乐空间',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (var index = 0; index < _destinations.length; index++)
            _sideItem(context, index),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(14),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: QilvColors.jade.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  '本地优先\n音乐留在你自己的曲库里。',
                  style: TextStyle(height: 1.6, fontSize: 12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sideItem(BuildContext context, int index) {
    final selected = _destination == index;
    final theme = Theme.of(context);
    final destination = _destinations[index];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: ListTile(
        selected: selected,
        selectedTileColor: QilvColors.jade.withValues(alpha: .15),
        selectedColor: theme.colorScheme.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        leading: Icon((destination.icon as Icon).icon, size: 20),
        title: Text(destination.label, style: const TextStyle(fontSize: 14)),
        onTap: () => setState(() => _destination = index),
      ),
    );
  }
}
