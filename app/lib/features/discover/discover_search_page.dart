import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/discovery_controller.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../shared/mobile_ui.dart';
import '../shared/qilv_layout.dart';
import '../shared/state_views.dart';
import '../shell/player_bar.dart';
import 'discover_results.dart';

/// Dedicated mobile search page opened from the Discover search box.
class DiscoverSearchPage extends StatefulWidget {
  const DiscoverSearchPage({super.key});

  @override
  State<DiscoverSearchPage> createState() => _DiscoverSearchPageState();
}

class _DiscoverSearchPageState extends State<DiscoverSearchPage> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    final discovery = context.read<DiscoveryController>();
    final query = _query.text.trim();
    if (query.isEmpty) {
      discovery.resetSearch();
      return;
    }
    discovery.search(query);
  }

  void _pickRecent(String value) {
    _query.text = value;
    _query.selection = TextSelection.collapsed(offset: value.length);
    _submit();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<DiscoveryController, OnlineController>(
      builder: (context, discovery, online, _) {
        final sources = online.sources.isNotEmpty
            ? online.activeSources.where((source) => source.search).toList()
            : discovery.sources;
        final eligibleSources = sources
            .where((source) => source.supportsSearchKind(discovery.searchKind))
            .toList();
        final showRecent =
            _query.text.trim().isEmpty && discovery.recentQueries.isNotEmpty;
        return Scaffold(
          bottomNavigationBar: SafeArea(top: false, child: const PlayerBar()),
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 16, 0),
                  child: Row(
                    children: [
                      QilvMobileIconButton(
                        icon: Icons.chevron_left_rounded,
                        tooltip: '返回',
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: QilvTaobaoSearchBox(
                          controller: _query,
                          autofocus: true,
                          hintText: '搜索歌曲，或粘贴分享链接',
                          searching:
                              discovery.searching || discovery.linkParsing,
                          onChanged: (value) {
                            if (value.trim().isEmpty) {
                              discovery.resetSearch();
                            }
                          },
                          onSubmitted: (_) => _submit(),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: QilvElasticTabs(
                    labels: [for (final kind in SearchKind.values) kind.label],
                    selectedIndex: discovery.searchKind.index,
                    onSelected: (index) =>
                        discovery.setSearchKind(SearchKind.values[index]),
                    height: 38,
                    fontSize: 13.5,
                  ),
                ),
                if (showRecent) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      scrollDirection: Axis.horizontal,
                      itemCount: discovery.recentQueries.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 7),
                      itemBuilder: (_, index) => QilvMobilePill(
                        label: discovery.recentQueries[index],
                        icon: index == 0 ? Icons.history_rounded : null,
                        selected: false,
                        onTap: () =>
                            _pickRecent(discovery.recentQueries[index]),
                      ),
                    ),
                  ),
                ],
                if (eligibleSources.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 40,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      scrollDirection: Axis.horizontal,
                      itemCount: eligibleSources.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 7),
                      itemBuilder: (_, index) {
                        final source = eligibleSources[index];
                        return QilvSourcePill(
                          label: source.name,
                          sourceId: source.id,
                          compact: true,
                          selected: discovery.selectedSourceIds.contains(
                            source.id,
                          ),
                          onTap: () => discovery.toggleSource(
                            source.id,
                            !discovery.selectedSourceIds.contains(source.id),
                          ),
                        );
                      },
                    ),
                  ),
                ],
                if (discovery.error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: QilvErrorBanner(
                      message: discovery.error!,
                      onRetry: _submit,
                    ),
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: DiscoverResultsView(
                      discovery: discovery,
                      online: online,
                      onRetryLink: _submit,
                      emptyBuilder: (context) => ListView(
                        padding: const EdgeInsets.only(top: 12),
                        children: const [
                          QilvEmptyState(
                            icon: Icons.search_rounded,
                            title: '搜索歌曲，或粘贴分享链接',
                            message: '支持单曲、歌单、专辑与音乐分享链接；结果会保留来源信息并按音源分组。',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
