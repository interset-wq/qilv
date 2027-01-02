import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../../core/project_info.dart';
import '../shared/state_views.dart';
import '../../core/user_error.dart';

/// Full-screen selectable legal document backed by a bundled asset.
class LegalDocumentPage extends StatelessWidget {
  const LegalDocumentPage({
    super.key,
    required this.title,
    required this.assetPath,
    this.version,
    this.showFlutterLicenses = false,
  });

  final String title;
  final String assetPath;
  final ProjectVersion? version;
  final bool showFlutterLicenses;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: Text(title),
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: '返回',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: FutureBuilder<String>(
            future: rootBundle.loadString(assetPath),
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const QilvLoadingView(label: '正在读取文档…');
              }
              if (snapshot.hasError) {
                return QilvEmptyState(
                  icon: Icons.description_outlined,
                  title: '无法读取文档',
                  message: friendlyError(snapshot.error!),
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                children: [
                  if (showFlutterLicenses) ...[
                    OutlinedButton.icon(
                      onPressed: () => showLicensePage(
                        context: context,
                        applicationName: '栖律 QILV',
                        applicationVersion: version?.label ?? '',
                        applicationLegalese: 'GNU $qilvLicenseName',
                        applicationIcon: Icon(
                          Icons.graphic_eq_rounded,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      icon: const Icon(Icons.library_books_outlined, size: 18),
                      label: const Text('查看 Flutter / Dart 依赖完整许可证'),
                    ),
                    const SizedBox(height: 14),
                  ],
                  SelectableText(
                    snapshot.data ?? '',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      height: 1.6,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
