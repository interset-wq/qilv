import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/assistant_controller.dart';
import '../../core/settings_controller.dart';
import '../shared/mobile_ui.dart';
import 'settings_widgets.dart';

/// Optional assistant tab: the entry only appears after the feature is enabled
/// and an API key has been configured.
class SettingsAssistantPage extends StatefulWidget {
  const SettingsAssistantPage({super.key});

  @override
  State<SettingsAssistantPage> createState() => _SettingsAssistantPageState();
}

class _SettingsAssistantPageState extends State<SettingsAssistantPage> {
  final _baseUrl = TextEditingController(text: 'https://api.openai.com/v1');
  final _model = TextEditingController();
  final _apiKey = TextEditingController();
  bool _synced = false;
  bool _secretVisible = false;

  @override
  void initState() {
    super.initState();
    final assistant = context.read<AssistantController>();
    if (assistant.model.isNotEmpty || assistant.apiKey.isNotEmpty) {
      _syncFrom(assistant);
    }
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _model.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  void _syncFrom(AssistantController assistant) {
    _synced = true;
    _baseUrl.text = assistant.baseUrl;
    _model.text = assistant.model;
    _apiKey.text = assistant.apiKey;
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save(AssistantController assistant) async {
    await assistant.saveConfig(
      baseUrl: _baseUrl.text,
      model: _model.text,
      apiKey: _apiKey.text,
    );
    if (!mounted) return;
    _toast(
      assistant.hasApiKey ? '助手配置已保存在此设备' : '已保存；填写并保存 API Key 后才会显示助手标签页',
    );
  }

  Future<void> _testConnection(AssistantController assistant) async {
    await assistant.saveConfig(
      baseUrl: _baseUrl.text,
      model: _model.text,
      apiKey: _apiKey.text,
    );
    final ok = await assistant.testConnection(
      baseUrl: _baseUrl.text,
      model: _model.text,
      apiKey: _apiKey.text,
    );
    if (!mounted) return;
    _toast(ok ? '连接测试成功' : (assistant.error ?? '连接测试失败'));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsController>();
    return Consumer<AssistantController>(
      builder: (context, assistant, _) {
        if (!_synced &&
            (assistant.model.isNotEmpty || assistant.apiKey.isNotEmpty)) {
          _syncFrom(assistant);
        }
        final tabVisible = settings.showAssistant && assistant.hasApiKey;
        final status = tabVisible
            ? '助手标签页已开启，可在底部导航和侧边栏进入'
            : !settings.showAssistant
            ? '助手标签页未启用'
            : '已启用，但填写并保存 API Key 后才会显示标签页';
        return SettingsPageScaffold(
          title: '栖律助手',
          children: [
            const SettingsSectionLabel('助手入口'),
            SettingsCardColumn(
              children: [
                SettingsSwitchTile(
                  icon: Icons.auto_awesome_outlined,
                  title: '启用栖律助手',
                  subtitle: '开启并配置 API Key 后，才会在底部导航和侧边栏显示助手标签页',
                  value: settings.showAssistant,
                  onChanged: settings.setShowAssistant,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
              child: Text(
                status,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  color: tabVisible
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SettingsSectionLabel('模型服务'),
            QilvMobileCard(
              padding: const EdgeInsets.all(14),
              radius: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _baseUrl,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'API 地址',
                      hintText: 'https://api.openai.com/v1',
                      helperText: '支持兼容 OpenAI 接口的服务',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _model,
                    decoration: const InputDecoration(
                      labelText: '模型',
                      hintText: '例如 gpt-4o-mini',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _apiKey,
                    obscureText: !_secretVisible,
                    decoration: InputDecoration(
                      labelText: 'API Key（加密保存在设备）',
                      isDense: true,
                      suffixIcon: IconButton(
                        tooltip: _secretVisible ? '隐藏密钥' : '显示密钥',
                        onPressed: () =>
                            setState(() => _secretVisible = !_secretVisible),
                        icon: Icon(
                          _secretVisible
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '密钥由系统安全存储保管；发送消息时只转发给你配置的模型服务。工具权限和写入确认可在助手标签页内调整。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (assistant.testStatus != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      assistant.testStatus!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.green.shade700,
                      ),
                    ),
                  ],
                  if (assistant.error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      assistant.error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: assistant.testing
                            ? null
                            : () => _testConnection(assistant),
                        child: assistant.testing
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('测试连接'),
                      ),
                      FilledButton.tonal(
                        onPressed: () => _save(assistant),
                        child: const Text('保存'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
