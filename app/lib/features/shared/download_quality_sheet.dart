import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/download_preferences.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import 'state_views.dart';

const _autoQuality = QualityOption(
  value: 'auto',
  label: '自动（音源默认）',
  format: '',
  bitrate: 0,
  vip: false,
);

const _fallbackQualities = <QualityOption>[
  _autoQuality,
  QualityOption(
    value: 'standard',
    label: '标准音质',
    format: 'mp3',
    bitrate: 128,
    vip: false,
  ),
  QualityOption(
    value: 'high',
    label: '高品质',
    format: 'mp3',
    bitrate: 320,
    vip: false,
  ),
  QualityOption(
    value: 'lossless',
    label: '无损',
    format: 'flac',
    bitrate: 0,
    vip: false,
  ),
];

/// Returns the configured global download quality, or asks the user to pick
/// one when no preference has been set. Returns null when the user cancels.
Future<String?> resolveDownloadQuality(
  BuildContext context, {
  required OnlineController online,
  required String sourceId,
  String sourceName = '',
  String title = '',
}) async {
  final preference = DownloadPreferences.instance.quality.trim();
  if (preference.isNotEmpty) return preference;
  return showDownloadQualityPicker(
    context,
    online: online,
    sourceId: sourceId,
    sourceName: sourceName,
    title: title,
  );
}

/// Lets the user choose a quality tier for a source before downloading.
Future<String?> showDownloadQualityPicker(
  BuildContext context, {
  required OnlineController online,
  required String sourceId,
  String sourceName = '',
  String title = '',
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _DownloadQualitySheet(
      online: online,
      sourceId: sourceId,
      sourceName: sourceName,
      title: title,
    ),
  );
}

/// Opens the settings sheet for the global default download quality.
Future<void> showDownloadQualityPreferenceSheet(BuildContext context) {
  final preferences = DownloadPreferences.instance;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (sheetContext) => ListenableBuilder(
      listenable: preferences,
      builder: (context, _) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '默认下载音质',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '选择「每次询问」时，每次下载前都会先选择音质。',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                children: [
                  for (final option in downloadQualityOptions)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        option.value.isEmpty
                            ? Icons.help_outline_rounded
                            : Icons.high_quality_rounded,
                        size: 21,
                      ),
                      title: Text(option.label),
                      trailing: preferences.quality == option.value
                          ? Icon(
                              Icons.check_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            )
                          : null,
                      onTap: () async {
                        await preferences.setQuality(option.value);
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _DownloadQualitySheet extends StatefulWidget {
  const _DownloadQualitySheet({
    required this.online,
    required this.sourceId,
    required this.sourceName,
    required this.title,
  });

  final OnlineController online;
  final String sourceId;
  final String sourceName;
  final String title;

  @override
  State<_DownloadQualitySheet> createState() => _DownloadQualitySheetState();
}

class _DownloadQualitySheetState extends State<_DownloadQualitySheet> {
  bool _loading = true;
  bool _started = false;
  String? _error;
  List<QualityOption> _options = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final options = await widget.online.fetchQualities(widget.sourceId);
      if (!mounted) return;
      setState(() {
        _options = [
          _autoQuality,
          ...options.where((option) => option.value != 'auto'),
        ];
        _loading = false;
      });
    } on ApiException catch (exception) {
      if (!mounted) return;
      setState(() {
        _error = exception.friendlyMessage;
        _options = _fallbackQualities;
        _loading = false;
      });
    } catch (exception) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(exception);
        _options = _fallbackQualities;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = [
      if (widget.title.trim().isNotEmpty) widget.title.trim(),
      if (widget.sourceName.trim().isNotEmpty) widget.sourceName.trim(),
    ].join(' · ');
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .78,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '选择下载音质',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                  ),
                ],
                const SizedBox(height: 3),
                Text(
                  '尚未设置默认音质，选择后开始下载。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: QilvLoadingView(label: '正在读取可用音质…'),
            )
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: QilvErrorBanner(
                        message: '无法读取音质列表，可先按常用档位选择',
                        onRetry: _load,
                      ),
                    ),
                  for (final option in _options) _qualityTile(context, option),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _qualityTile(BuildContext context, QualityOption option) {
    final theme = Theme.of(context);
    final label = option.label.trim().isEmpty
        ? downloadQualityLabel(option.value)
        : option.label.trim();
    final details = <String>[
      if (option.format.trim().isNotEmpty) option.format.trim().toUpperCase(),
      if (option.bitrate > 0) '${option.bitrate} kbps',
      if (option.vip) 'VIP',
    ];
    return ListTile(
      dense: true,
      leading: Icon(
        option.vip
            ? Icons.workspace_premium_rounded
            : Icons.high_quality_rounded,
        size: 21,
      ),
      title: Text(
        option.value == 'auto' ? '自动（音源默认）' : label,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: details.isEmpty
          ? null
          : Text(
              details.join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
            ),
      onTap: () => Navigator.of(context).pop(option.value),
    );
  }
}
