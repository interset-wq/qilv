import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/library_controller.dart';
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
    final onlineContext = scope.current.isOnlineContext;
    final showBack = scope.canGoBack && !onlineContext;
    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: .96),
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          if (showBack)
            IconButton(
              tooltip: '返回',
              onPressed: scope.back,
              color: theme.colorScheme.primary,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
          if (onlineContext)
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (screen, label) in onlineTabs)
                      _ContextTab(
                        label: label,
                        active: scope.current == screen,
                        onTap: () => scope.navigate(screen, root: true),
                      ),
                  ],
                ),
              ),
            )
          else
            Expanded(
              child: Text(
                scope.current.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                ),
              ),
            ),
          if (!onlineContext) ...[
            IconButton(
              tooltip: '搜索本地曲库',
              onPressed: () => scope.navigate(ShellScreen.library, root: true),
              icon: const Icon(Icons.search_rounded),
            ),
            IconButton(
              tooltip: '音源与账号',
              onPressed: () => scope.navigate(ShellScreen.sources),
              icon: const Icon(Icons.tune_rounded, size: 21),
            ),
          ],
        ],
      ),
    );
  }
}

class _ContextTab extends StatelessWidget {
  const _ContextTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(11, 6, 11, 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active
                    ? theme.colorScheme.secondary
                    : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 15,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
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
