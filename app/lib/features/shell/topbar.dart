import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/library_controller.dart';
import '../settings/settings_page.dart';
import '../shared/mobile_ui.dart';
import 'shell_navigation.dart';

class QilvTopBar extends StatelessWidget {
  const QilvTopBar({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = ShellScope.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 620;
    final theme = Theme.of(context);
    if (compact) {
      return _compactTopBar(context, scope, theme);
    }
    final desktop = width >= 900;
    return Container(
      height: desktop ? 76 : 64,
      padding: EdgeInsets.symmetric(horizontal: desktop ? 38 : 24),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: .72),
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          if (!scope.current.isPrimary)
            IconButton(
              tooltip: '返回',
              onPressed: scope.canGoBack ? scope.back : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
          Text(
            '栖律',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '/',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: .6),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              scope.current.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          if (desktop) ...[
            SizedBox(width: 260, child: const _GlobalSearch()),
            const SizedBox(width: 12),
          ],
          IconButton.outlined(
            tooltip: '音源与账号',
            onPressed: () => scope.navigate(ShellScreen.sources),
            style: IconButton.styleFrom(
              fixedSize: const Size(38, 38),
              padding: EdgeInsets.zero,
            ),
            icon: const Icon(Icons.tune_rounded, size: 18),
          ),
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: '设置',
            onPressed: () => _openSettings(context, scope),
            style: IconButton.styleFrom(
              fixedSize: const Size(38, 38),
              padding: EdgeInsets.zero,
            ),
            icon: const Icon(Icons.settings_outlined, size: 18),
          ),
          const SizedBox(width: 10),
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.colorScheme.primaryContainer,
            ),
            child: Text(
              '栖',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _compactTopBar(
    BuildContext context,
    ShellScope scope,
    ThemeData theme,
  ) {
    const onlineTabs = [
      (ShellScreen.discover, '推荐'),
      (ShellScreen.rankings, '榜单'),
      (ShellScreen.collections, '歌单'),
      (ShellScreen.sources, '音源'),
    ];
    if (scope.current.isOnlineContext) {
      final selected = onlineTabs.indexWhere(
        (item) => item.$1 == scope.current,
      );
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
        child: QilvElasticTabs(
          labels: [for (final item in onlineTabs) item.$2],
          selectedIndex: selected < 0 ? 0 : selected,
          onSelected: (index) =>
              scope.navigate(onlineTabs[index].$1, root: true),
        ),
      );
    }
    if (scope.current == ShellScreen.library) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 12, 0),
        child: Row(
          children: [
            Expanded(
              child: QilvElasticTabs(
                labels: [
                  for (final section in LibrarySection.values) section.label,
                ],
                selectedIndex: scope.librarySection.index,
                onSelected: (index) =>
                    scope.selectLibrarySection(LibrarySection.values[index]),
              ),
            ),
            const SizedBox(width: 6),
            _MobileCircleButton(
              icon: Icons.settings_outlined,
              tooltip: '设置',
              onPressed: () => _openSettings(context, scope),
            ),
          ],
        ),
      );
    }
    final secondary = !scope.current.isPrimary;
    final darkLyrics = scope.current == ShellScreen.lyrics;
    final title = switch (scope.current) {
      ShellScreen.library => '我的音乐',
      ShellScreen.assistant => '栖律',
      _ => scope.current.label,
    };
    final bar = Padding(
      padding: EdgeInsets.fromLTRB(secondary ? 8 : 20, 6, 10, 2),
      child: SizedBox(
        height: 46,
        child: Row(
          children: [
            if (secondary) ...[
              _MobileCircleButton(
                icon: Icons.chevron_left_rounded,
                tooltip: '返回',
                dark: darkLyrics,
                onPressed: scope.canGoBack ? scope.back : null,
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: secondary ? 20 : 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.5,
                  color: darkLyrics ? Colors.white : null,
                ),
              ),
            ),
            if (!secondary)
              _MobileCircleButton(
                icon: Icons.settings_outlined,
                tooltip: '设置',
                onPressed: () => _openSettings(context, scope),
              ),
          ],
        ),
      ),
    );
    return darkLyrics
        ? ColoredBox(color: const Color(0xFF172833), child: bar)
        : bar;
  }
}

void _openSettings(BuildContext context, ShellScope scope) {
  openSettingsPage(
    context,
    onOpenSources: () => scope.navigate(ShellScreen.sources),
    onOpenToolbox: () => scope.navigate(ShellScreen.toolbox),
  );
}

class _MobileCircleButton extends StatelessWidget {
  const _MobileCircleButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.dark = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: dark
            ? Colors.white.withValues(alpha: .12)
            : theme.colorScheme.surfaceContainerHigh,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox.square(
            dimension: 40,
            child: Icon(
              icon,
              size: 21,
              color: dark ? Colors.white : theme.colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _GlobalSearch extends StatefulWidget {
  const _GlobalSearch();

  @override
  State<_GlobalSearch> createState() => _GlobalSearchState();
}

class _GlobalSearchState extends State<_GlobalSearch> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String value) {
    final query = value.trim();
    final scope = ShellScope.of(context);
    if (query.isNotEmpty) {
      context.read<LibraryController>().setQuery(query);
    }
    scope.navigate(ShellScreen.library, root: true);
    _controller.clear();
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 38,
      child: TextField(
        controller: _controller,
        textInputAction: TextInputAction.search,
        onSubmitted: _submit,
        style: const TextStyle(fontSize: 12),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          hintText: '搜本地曲库',
          prefixIcon: const Icon(Icons.search_rounded, size: 17),
          suffixIcon: Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Center(
              widthFactor: 1,
              child: Text(
                'Ctrl K',
                style: theme.textTheme.labelSmall?.copyWith(fontSize: 9),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
