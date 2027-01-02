import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/library_controller.dart';
import '../shared/mobile_ui.dart';
import '../shared/state_views.dart';
import '../shell/player_bar.dart';
import 'track_row.dart';

/// Dedicated local-library search page opened from the Library search box.
class LibrarySearchPage extends StatefulWidget {
  const LibrarySearchPage({super.key});

  @override
  State<LibrarySearchPage> createState() => _LibrarySearchPageState();
}

class _LibrarySearchPageState extends State<LibrarySearchPage> {
  final _controller = TextEditingController();
  LibraryController? _library;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _library = context.read<LibraryController>();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _close() {
    FocusScope.of(context).unfocus();
    final library = context.read<LibraryController>();
    if (library.query.isNotEmpty) unawaited(library.setQuery(''));
    Navigator.of(context).maybePop();
  }

  void _clearField() {
    _controller.clear();
    unawaited(context.read<LibraryController>().setQuery(''));
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    final query = library.query.trim();
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) return;
        final library = _library;
        if (library != null && library.query.isNotEmpty) {
          unawaited(library.setQuery(''));
        }
      },
      child: Scaffold(
        bottomNavigationBar: SafeArea(top: false, child: const PlayerBar()),
        body: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 16, 0),
            child: Column(
              children: [
                Row(
                  children: [
                    QilvMobileIconButton(
                      icon: Icons.chevron_left_rounded,
                      tooltip: '返回',
                      onPressed: _close,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: QilvTaobaoSearchBox(
                        controller: _controller,
                        autofocus: true,
                        hintText: '搜索曲名、歌手或专辑',
                        onChanged: library.setQuery,
                        onSubmitted: (value) {
                          library.submitQuery(value);
                          FocusScope.of(context).unfocus();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (library.querying)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: const LinearProgressIndicator(minHeight: 2),
                  ),
                Expanded(
                  child: query.isEmpty
                      ? _landing(context, library)
                      : _results(context, library, query),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _landing(BuildContext context, LibraryController library) {
    final theme = Theme.of(context);
    final recent = library.recentQueries;
    return ListView(
      padding: const EdgeInsets.fromLTRB(6, 12, 6, 24),
      children: [
        if (recent.isNotEmpty) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  '最近搜索',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  library.recentQueries.clear();
                  setState(() {});
                },
                child: const Text('清空'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in recent)
                QilvMobilePill(
                  label: item,
                  icon: Icons.history_rounded,
                  selected: false,
                  onTap: () {
                    _controller.text = item;
                    _controller.selection = TextSelection.collapsed(
                      offset: item.length,
                    );
                    unawaited(library.submitQuery(item));
                  },
                ),
            ],
          ),
          const SizedBox(height: 22),
        ],
        const SizedBox(height: 10),
        const QilvEmptyState(
          icon: Icons.search_rounded,
          title: '搜索你的曲库',
          message: '输入曲名、歌手或专辑，快速找到想听的那首歌。',
        ),
      ],
    );
  }

  Widget _results(
    BuildContext context,
    LibraryController library,
    String query,
  ) {
    if (library.error != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: QilvErrorBanner(
          message: library.error!,
          onRetry: () => library.setQuery(query),
        ),
      );
    }
    final tracks = library.tracks;
    if (tracks.isEmpty) {
      if (library.querying) {
        return const SizedBox.shrink();
      }
      return QilvEmptyState(
        icon: Icons.search_off_rounded,
        title: '没有找到「$query」',
        message: '换个关键词试试，或清空搜索重新输入。',
        action: TextButton.icon(
          onPressed: _clearField,
          icon: const Icon(Icons.close_rounded, size: 18),
          label: const Text('清空搜索'),
        ),
      );
    }
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
          sliver: SliverToBoxAdapter(
            child: QilvMobileSectionTitle(
              title: '搜索结果',
              subtitle: '${tracks.length} 首歌曲',
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          sliver: SliverList.builder(
            itemCount: tracks.length,
            itemBuilder: (context, index) =>
                TrackRow(track: tracks[index], queue: tracks, index: index + 1),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}
