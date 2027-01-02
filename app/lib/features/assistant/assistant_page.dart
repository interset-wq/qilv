import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/assistant_controller.dart';
import '../../core/models.dart';
import 'safe_markdown.dart';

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
  bool _settingsInitialized = false;
  bool _secretVisible = false;
  bool _synced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_settingsInitialized) {
      _settingsInitialized = true;
      _settingsVisible = MediaQuery.sizeOf(context).width >= 1200;
    }
  }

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
        final width = MediaQuery.sizeOf(context).width;
        final compact = width < 620;
        final horizontal = width > 900 ? 36.0 : (compact ? 16.0 : 24.0);
        final wide = width >= 1200;
        final chat = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _header(context, assistant),
            if (assistant.error != null)
              _error(context, assistant, assistant.error!),
            const SizedBox(height: 8),
            Expanded(child: _conversation(context, assistant)),
            if (assistant.pendingConfirmation != null)
              _confirmationCard(context, assistant),
            if (assistant.activityLabel != null)
              _activity(context, assistant.activityLabel!),
            _composer(context, assistant),
          ],
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            horizontal,
            compact ? 6 : 26,
            horizontal,
            8,
          ),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: chat),
                    if (_settingsVisible) ...[
                      const SizedBox(width: 19),
                      SizedBox(
                        width: 300,
                        child: SingleChildScrollView(
                          child: _settings(context, assistant, sidePanel: true),
                        ),
                      ),
                    ],
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: compact
                      ? [Expanded(child: chat)]
                      : [
                          if (_settingsVisible) _settings(context, assistant),
                          Expanded(child: chat),
                        ],
                ),
        );
      },
    );
  }

  Widget _header(BuildContext context, AssistantController assistant) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 620;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              Icons.auto_awesome_rounded,
              size: 20,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '栖律助手',
                  style: theme.textTheme.titleLarge?.copyWith(
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '连接你配置的 OpenAI 兼容服务',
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
            tooltip: compact ? '助手设置' : (_settingsVisible ? '收起设置' : '助手设置'),
            onPressed: () {
              if (compact) {
                _openSettingsSheet(context, assistant);
              } else {
                setState(() => _settingsVisible = !_settingsVisible);
              }
            },
            icon: Icon(
              compact
                  ? Icons.settings_outlined
                  : (_settingsVisible
                        ? Icons.tune_rounded
                        : Icons.settings_outlined),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAuditLog(BuildContext context) async {
    final api = context.read<ApiClient>();
    try {
      final entries = await api.assistantAudit();
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('写入审计日志'),
          content: SizedBox(
            width: 560,
            child: entries.isEmpty
                ? const Text('暂无审计记录。')
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 420),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: entries.length,
                      separatorBuilder: (_, _) => const Divider(height: 12),
                      itemBuilder: (context, index) {
                        final e = entries[index];
                        final time = '${e['time'] ?? ''}';
                        final tool = '${e['tool'] ?? ''}';
                        final decision = '${e['decision'] ?? ''}';
                        final result = '${e['result'] ?? ''}';
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$time  $tool  [$decision]',
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              result,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        );
                      },
                    ),
                  ),
          ),
          actions: [
            if (entries.isNotEmpty)
              TextButton(
                onPressed: () async {
                  await api.clearAssistantAudit();
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop();
                  }
                  if (!mounted) return;
                  ScaffoldMessenger.of(this.context)
                      .showSnackBar(const SnackBar(content: Text('审计日志已清空')));
                },
                child: const Text('清空'),
              ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('读取审计日志失败：${friendlyError(e)}')));
    }
  }

  Future<void> _openSettingsSheet(
    BuildContext context,
    AssistantController assistant,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: StatefulBuilder(
          builder: (sheetContext, setSheetState) => ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * .82,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
              child: _settings(
                sheetContext,
                assistant,
                onStateChanged: () => setSheetState(() {}),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _settings(
    BuildContext context,
    AssistantController assistant, {
    bool sidePanel = false,
    VoidCallback? onStateChanged,
  }) {
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * .46;
    final card = Card(
      margin: sidePanel ? EdgeInsets.zero : const EdgeInsets.only(bottom: 8),
      child: SingleChildScrollView(
        padding: EdgeInsets.all(sidePanel ? 18 : 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 520;
                final baseUrlField = TextField(
                  controller: _baseUrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: '兼容 OpenAI 的 API 地址',
                    hintText: 'https://api.openai.com/v1',
                    isDense: true,
                  ),
                );
                final modelField = TextField(
                  controller: _model,
                  decoration: const InputDecoration(
                    labelText: '模型',
                    hintText: '模型名称',
                    isDense: true,
                  ),
                );
                if (narrow) {
                  return Column(
                    children: [
                      baseUrlField,
                      const SizedBox(height: 8),
                      modelField,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(flex: 2, child: baseUrlField),
                    const SizedBox(width: 10),
                    Expanded(child: modelField),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 520;
                final keyField = TextField(
                  controller: _apiKey,
                  obscureText: !_secretVisible,
                  decoration: InputDecoration(
                    labelText: 'API Key（加密保存在设备）',
                    isDense: true,
                    suffixIcon: IconButton(
                      tooltip: _secretVisible ? '隐藏密钥' : '显示密钥',
                      onPressed: () {
                        setState(() => _secretVisible = !_secretVisible);
                        onStateChanged?.call();
                      },
                      icon: Icon(
                        _secretVisible
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                    ),
                  ),
                );
                final actions = Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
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
                    FilledButton.tonal(
                      onPressed: () => _saveSettings(context, assistant),
                      child: const Text('保存'),
                    ),
                  ],
                );
                if (narrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [keyField, const SizedBox(height: 8), actions],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: keyField),
                    const SizedBox(width: 10),
                    actions,
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.shield_outlined,
                  size: 14,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    '密钥由系统安全存储保管；发送消息时只转发给你配置的模型服务。'
                    '工具结果不会包含文件路径，写入工具需要逐次确认。'
                    '桌面端快捷键：空格播放/暂停，Ctrl+1~4 切换页面，Ctrl+←/→ 快退/快进 5 秒。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _showAuditLog(context),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text('查看写入审计日志'),
              ),
            ),
            if (assistant.testStatus != null) ...[
              const SizedBox(height: 6),
              Semantics(
                liveRegion: true,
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
              dense: true,
              title: const Text('发送曲库元数据作为上下文'),
              subtitle: const Text('只发送曲名、歌手、专辑，不发送文件路径；默认关闭。'),
              value: assistant.includeLibrary,
              onChanged: assistant.setIncludeLibrary,
            ),
            const Divider(height: 20),
            Text('工具权限', style: theme.textTheme.titleSmall),
            const SizedBox(height: 2),
            Text(
              '默认只启用本地只读工具。在线工具需要先开启在线功能；'
              '写入工具默认关闭，开启后每次执行仍需按钮确认并写入审计日志。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            _toolGroup(context, assistant, 'local', '本地只读工具'),
            _toolGroup(context, assistant, 'online', '在线只读工具'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('允许写入工具（默认关闭）'),
              subtitle: const Text('即使开启，每次写入也必须在对话中手动确认。'),
              value: assistant.enableWrites,
              onChanged: assistant.setEnableWrites,
            ),
            _toolGroup(
              context,
              assistant,
              'write',
              '写入工具',
              enabled: assistant.enableWrites,
            ),
          ],
        ),
      ),
    );
    if (sidePanel) return card;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: card,
    );
  }

  Widget _toolGroup(
    BuildContext context,
    AssistantController assistant,
    String group,
    String title, {
    bool enabled = true,
  }) {
    final theme = Theme.of(context);
    final tools = assistantToolSettings.where((tool) => tool.group == group);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final tool in tools)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(tool.label),
              subtitle: Text(tool.description),
              value: enabled && (assistant.toolEnabled[tool.name] ?? false),
              onChanged: enabled
                  ? (value) => assistant.setToolEnabled(tool.name, value)
                  : null,
            ),
        ],
      ),
    );
  }

  Widget _conversation(BuildContext context, AssistantController assistant) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 620;
    final Widget content;
    if (assistant.messages.isEmpty) {
      content = Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 16 : 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.headphones_rounded,
                      size: 24,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text('从一首歌开始', style: theme.textTheme.titleMedium),
                const SizedBox(height: 7),
                Text(
                  '可以聊聊曲库里的音乐，也可以让助手检索曲库、检查歌单与重复曲目。',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final prompt in const [
                      '我的曲库里有什么？',
                      '帮我找找重复曲目',
                      '推荐一首适合夜晚听的歌',
                    ])
                      ActionChip(
                        label: Text(prompt),
                        onPressed: () {
                          _message.text = prompt;
                          _send(context, assistant);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      content = ListView.builder(
        controller: _scroll,
        padding: EdgeInsets.fromLTRB(compact ? 0 : 14, 14, compact ? 0 : 14, 8),
        itemCount: assistant.messages.length,
        itemBuilder: (context, index) {
          final message = assistant.messages[index];
          if (assistant.sending &&
              index == assistant.messages.length - 1 &&
              message.role == 'assistant' &&
              message.content.isEmpty) {
            return const _MessageBubble(
              message: AssistantMessage(role: 'assistant', content: '正在整理思路…'),
            );
          }
          return _MessageBubble(message: message);
        },
      );
    }
    if (compact) return content;
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: theme.dividerColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: content,
    );
  }

  Widget _confirmationCard(
    BuildContext context,
    AssistantController assistant,
  ) {
    final theme = Theme.of(context);
    final pending = assistant.pendingConfirmation!;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: theme.colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('需要确认写入操作', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              pending.summary.isEmpty ? pending.tool : pending.summary,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 2),
            Text(
              '工具：${pending.tool}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (pending.arguments.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                '参数：${pending.arguments}',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton(
                  onPressed: assistant.confirming
                      ? null
                      : () => assistant.resolveConfirmation(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: assistant.confirming
                      ? null
                      : () => assistant.resolveConfirmation(true),
                  child: assistant.confirming
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('确认执行'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _activity(BuildContext context, String label) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      label: label,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: ExcludeSemantics(
          child: Row(
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                size: 15,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _composer(BuildContext context, AssistantController assistant) {
    final theme = Theme.of(context);
    final blocked = assistant.pendingConfirmation != null;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: theme.dividerColor),
        ),
        padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _message,
                minLines: 1,
                maxLines: 4,
                enabled: !blocked,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(context, assistant),
                style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13),
                decoration: InputDecoration(
                  hintText: blocked ? '请先确认或取消待处理的写入操作' : '说说你现在想听什么…',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  filled: false,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              tooltip: assistant.sending ? '停止生成' : '发送',
              onPressed: blocked
                  ? null
                  : assistant.sending
                  ? assistant.stop
                  : () => _send(context, assistant),
              style: IconButton.styleFrom(
                backgroundColor: theme.colorScheme.secondary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: theme.dividerColor,
                disabledForegroundColor: theme.colorScheme.onSurfaceVariant,
                fixedSize: const Size.square(38),
                minimumSize: const Size.square(38),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: Icon(
                assistant.sending
                    ? Icons.stop_rounded
                    : Icons.arrow_upward_rounded,
                size: 18,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _error(
    BuildContext context,
    AssistantController assistant,
    String error,
  ) {
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(child: Text(error)),
            if (assistant.canRetry)
              TextButton.icon(
                onPressed: assistant.retryLast,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('重试'),
              ),
          ],
        ),
      ),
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
    _scrollToEnd();
  }

  void _scrollToEnd() {
    if (!_scroll.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final AssistantMessage message;

  @override
  Widget build(BuildContext context) {
    final user = message.role == 'user';
    final theme = Theme.of(context);
    final textStyle = TextStyle(
      fontSize: 12.5,
      height: 1.7,
      color: user
          ? theme.colorScheme.onPrimaryContainer
          : theme.colorScheme.onSurface,
    );
    final face = Container(
      width: 27,
      height: 27,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: user
            ? theme.colorScheme.surfaceContainerHighest
            : theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        user ? '我' : '栖',
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: user
              ? theme.colorScheme.onSurfaceVariant
              : theme.colorScheme.primary,
        ),
      ),
    );
    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 520),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: user
            ? theme.colorScheme.primaryContainer
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(user ? 13 : 4),
          topRight: Radius.circular(user ? 4 : 13),
          bottomLeft: const Radius.circular(13),
          bottomRight: const Radius.circular(13),
        ),
      ),
      child: user
          ? SelectableText(message.content, style: textStyle)
          : SafeMarkdown(text: message.content, style: textStyle),
    );
    return Semantics(
      label: user ? '你发送的消息' : '栖律助手的回复',
      container: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisAlignment: user
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!user) face,
            if (!user) const SizedBox(width: 9),
            Flexible(child: bubble),
            if (user) const SizedBox(width: 9),
            if (user) face,
          ],
        ),
      ),
    );
  }
}
