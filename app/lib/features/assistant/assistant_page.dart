import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/assistant_controller.dart';
import '../../core/models.dart';
import '../../theme/app_theme.dart';

class AssistantPage extends StatefulWidget {
  const AssistantPage({super.key});

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  final _baseUrl = TextEditingController(text: 'https://api.openai.com/v1');
  final _model = TextEditingController();
  final _apiKey = TextEditingController();
  final _message = TextEditingController();
  final _scroll = ScrollController();
  bool _settingsVisible = true;
  bool _secretVisible = false;
  bool _synced = false;

  @override
  void dispose() {
    _baseUrl.dispose();
    _model.dispose();
    _apiKey.dispose();
    _message.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AssistantController>(
      builder: (context, assistant, _) {
        if (!_synced &&
            (assistant.model.isNotEmpty || assistant.apiKey.isNotEmpty)) {
          _synced = true;
          _baseUrl.text = assistant.baseUrl;
          _model.text = assistant.model;
          _apiKey.text = assistant.apiKey;
        }
        return Padding(
          padding: EdgeInsets.fromLTRB(
            MediaQuery.sizeOf(context).width > 900 ? 36 : 20,
            26,
            MediaQuery.sizeOf(context).width > 900 ? 36 : 20,
            12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header(context, assistant),
              if (_settingsVisible) _settings(context, assistant),
              if (assistant.error != null) _error(context, assistant.error!),
              const SizedBox(height: 12),
              Expanded(child: _conversation(context, assistant)),
              _composer(context, assistant),
            ],
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, AssistantController assistant) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: QilvColors.jade.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(Icons.forum_outlined, color: QilvColors.jade),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('栖律助手', style: theme.textTheme.titleLarge),
                Text(
                  '围绕你的本地曲库聊音乐',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (assistant.messages.isNotEmpty)
            IconButton(
              tooltip: '清空对话',
              onPressed: assistant.clearHistory,
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
          IconButton(
            tooltip: _settingsVisible ? '收起设置' : '助手设置',
            onPressed: () =>
                setState(() => _settingsVisible = !_settingsVisible),
            icon: Icon(
              _settingsVisible ? Icons.tune_rounded : Icons.settings_outlined,
            ),
          ),
        ],
      ),
    );
  }

  Widget _settings(BuildContext context, AssistantController assistant) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _baseUrl,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: '兼容 OpenAI 的 API 地址',
                      hintText: 'https://api.openai.com/v1',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _model,
                    decoration: const InputDecoration(
                      labelText: '模型',
                      hintText: '模型名称',
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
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
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: assistant.testing
                      ? null
                      : () => _testConnection(context, assistant),
                  child: assistant.testing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('测试连接'),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: () => _saveSettings(context, assistant),
                  child: const Text('保存'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '密钥由系统安全存储保管；发送消息时只转发给你配置的模型服务。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (assistant.testStatus != null) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  assistant.testStatus!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.green.shade700,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('发送曲库元数据作为上下文'),
              subtitle: const Text('只发送曲名、歌手、专辑，不发送文件路径；默认关闭。'),
              value: assistant.includeLibrary,
              onChanged: assistant.setIncludeLibrary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _conversation(BuildContext context, AssistantController assistant) {
    if (assistant.messages.isEmpty) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.headphones_rounded,
                size: 38,
                color: QilvColors.jade,
              ),
              const SizedBox(height: 13),
              Text('从一首歌开始', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 7),
              Text(
                '可以聊聊曲库里的音乐，也可以让助手给你一些聆听建议。',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      itemCount: assistant.messages.length,
      itemBuilder: (context, index) {
        if (index >= assistant.messages.length) {
          return const _MessageBubble(
            message: AssistantMessage(role: 'assistant', content: '正在整理思路…'),
          );
        }
        final message = assistant.messages[index];
        if (assistant.sending &&
            index == assistant.messages.length - 1 &&
            message.role == 'assistant' &&
            message.content.isEmpty) {
          return const _MessageBubble(
            message: AssistantMessage(role: 'assistant', content: '正在整理思路…'),
          );
        }
        return _MessageBubble(message: assistant.messages[index]);
      },
    );
  }

  Widget _composer(BuildContext context, AssistantController assistant) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _message,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(context, assistant),
              decoration: const InputDecoration(
                hintText: '问问栖律……',
                prefixIcon: Icon(Icons.chat_bubble_outline_rounded),
              ),
            ),
          ),
          const SizedBox(width: 9),
          IconButton.filled(
            tooltip: assistant.sending ? '停止生成' : '发送',
            onPressed: assistant.sending
                ? assistant.stop
                : () => _send(context, assistant),
            icon: Icon(
              assistant.sending
                  ? Icons.stop_rounded
                  : Icons.arrow_upward_rounded,
            ),
          ),
        ],
      ),
    );
  }

  Widget _error(BuildContext context, String error) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(error),
    );
  }

  Future<void> _testConnection(
    BuildContext context,
    AssistantController assistant,
  ) async {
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
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ok ? '连接测试成功' : (assistant.error ?? '连接测试失败'))),
      );
    }
  }

  Future<void> _saveSettings(
    BuildContext context,
    AssistantController assistant,
  ) async {
    await assistant.saveConfig(
      baseUrl: _baseUrl.text,
      model: _model.text,
      apiKey: _apiKey.text,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('助手设置已保存在此设备')));
    }
  }

  Future<void> _send(
    BuildContext context,
    AssistantController assistant,
  ) async {
    final text = _message.text;
    if (text.trim().isEmpty) return;
    await assistant.saveConfig(
      baseUrl: _baseUrl.text,
      model: _model.text,
      apiKey: _apiKey.text,
    );
    _message.clear();
    await assistant.send(text);
    if (_scroll.hasClients) {
      await _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final AssistantMessage message;

  @override
  Widget build(BuildContext context) {
    final user = message.role == 'user';
    final theme = Theme.of(context);
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 640),
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        decoration: BoxDecoration(
          color: user
              ? QilvColors.ink
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(17),
        ),
        child: SelectableText(
          message.content,
          style: TextStyle(
            height: 1.55,
            color: user ? Colors.white : theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}
