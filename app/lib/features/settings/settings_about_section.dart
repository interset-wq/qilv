import 'package:material_ui/material_ui.dart';

import '../../core/project_info.dart';
import '../shared/mobile_ui.dart';

/// About card containing app metadata, project links, updates, and licenses.
class SettingsAboutSection extends StatelessWidget {
  const SettingsAboutSection({
    super.key,
    required this.version,
    required this.updateStatus,
    required this.checkingUpdate,
    required this.onCheckUpdates,
    required this.onOpenLink,
    required this.onOpenLicense,
    required this.onOpenDependencies,
  });

  final ProjectVersion version;
  final String updateStatus;
  final bool checkingUpdate;
  final VoidCallback onCheckUpdates;
  final ValueChanged<String> onOpenLink;
  final VoidCallback onOpenLicense;
  final VoidCallback onOpenDependencies;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return QilvMobileCard(
      padding: EdgeInsets.zero,
      radius: 22,
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.graphic_eq_rounded,
                      size: 26,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '栖律 QILV',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          version.label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11.5,
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '本地优先的跨平台音乐库 · GNU $qilvLicenseName',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            height: 1.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            _InfoTile(
              icon: Icons.code_rounded,
              title: 'GitHub 仓库',
              subtitle: 'github.com/interset-wq/qilv',
              trailing: const Icon(Icons.open_in_new_rounded, size: 18),
              onTap: () => onOpenLink(qilvRepositoryUrl),
            ),
            const Divider(height: 1, indent: 62),
            _InfoTile(
              icon: Icons.bug_report_outlined,
              title: '问题反馈',
              subtitle: 'github.com/interset-wq/qilv/issues',
              trailing: const Icon(Icons.open_in_new_rounded, size: 18),
              onTap: () => onOpenLink(qilvIssuesUrl),
            ),
            const Divider(height: 1, indent: 62),
            _InfoTile(
              icon: Icons.system_update_rounded,
              title: '检查更新',
              subtitle: updateStatus.isNotEmpty
                  ? updateStatus
                  : (version.version.isEmpty
                        ? '检查 GitHub Releases 最新版本'
                        : '当前版本 ${version.label}'),
              trailing: checkingUpdate
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded, size: 19),
              onTap: checkingUpdate ? null : onCheckUpdates,
            ),
            const Divider(height: 1, indent: 62),
            _InfoTile(
              icon: Icons.gavel_rounded,
              title: '开源许可证',
              subtitle: 'GNU $qilvLicenseName',
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: onOpenLicense,
            ),
            const Divider(height: 1, indent: 62),
            _InfoTile(
              icon: Icons.library_books_outlined,
              title: '依赖许可证',
              subtitle: '第三方组件与 Flutter 依赖许可',
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: onOpenDependencies,
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 1),
      leading: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 19, color: theme.colorScheme.primary),
      ),
      title: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 11.5,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: trailing,
      onTap: onTap,
    );
  }
}
