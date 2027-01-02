import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api_client.dart';
import 'models.dart';

class AssistantToolSetting {
  const AssistantToolSetting({
    required this.name,
    required this.label,
    required this.description,
    required this.group,
    required this.defaultEnabled,
  });

  final String name;
  final String label;
  final String description;
  final String group;
  final bool defaultEnabled;
}

const assistantToolSettings = <AssistantToolSetting>[
  AssistantToolSetting(
    name: 'library_search',
    label: '搜索曲库',
    description: '按曲名、歌手、专辑检索本地曲库（不返回文件路径）',
    group: 'local',
    defaultEnabled: true,
  ),
  AssistantToolSetting(
    name: 'library_stats',
    label: '曲库统计',
    description: '查看曲目、收藏、歌单与重复组数量',
    group: 'local',
    defaultEnabled: true,
  ),
  AssistantToolSetting(
    name: 'playlist_inspect',
    label: '歌单检查',
    description: '列出本地歌单或查看指定歌单曲目',
    group: 'local',
    defaultEnabled: true,
  ),
  AssistantToolSetting(
    name: 'duplicate_inspect',
    label: '重复歌曲检查',
    description: '只读查看疑似重复曲目分组，不删除文件',
    group: 'local',
    defaultEnabled: true,
  ),
  AssistantToolSetting(
    name: 'local_lyrics',
    label: '本地歌词',
    description: '读取曲目同目录的 .lrc 歌词文件',
    group: 'local',
    defaultEnabled: true,
  ),
  AssistantToolSetting(
    name: 'online_search',
    label: '在线曲库搜索',
    description: '需要先开启在线功能并接受使用说明；仅返回元数据',
    group: 'online',
    defaultEnabled: false,
  ),
  AssistantToolSetting(
    name: 'remote_lyrics',
    label: '在线歌词',
    description: '通过已启用的音乐源查询歌词；需要在线许可',
    group: 'online',
    defaultEnabled: false,
  ),
  AssistantToolSetting(
    name: 'favorite_set',
    label: '设置收藏',
    description: '修改曲目收藏状态，每次执行前必须手动确认',
    group: 'write',
    defaultEnabled: true,
  ),
  AssistantToolSetting(
    name: 'playlist_add',
    label: '添加到歌单',
    description: '将曲目加入已有歌单，每次执行前必须手动确认',
    group: 'write',
    defaultEnabled: true,
  ),
  AssistantToolSetting(
    name: 'playlist_remove',
    label: '从歌单移除',
    description: '从歌单移除曲目，每次执行前必须手动确认',
    group: 'write',
    defaultEnabled: true,
  ),
  AssistantToolSetting(
    name: 'metadata_edit',
    label: '修改显示元数据',
    description: '只修改曲库显示信息，不改动音频文件；需手动确认',
    group: 'write',
    defaultEnabled: true,
  ),
];

class AssistantController extends ChangeNotifier {
  AssistantController(this._api);

  final ApiClient _api;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  final List<AssistantMessage> messages = [];
  final Map<String, bool> toolEnabled = {
    for (final tool in assistantToolSettings) tool.name: tool.defaultEnabled,
  };
  final List<AssistantToolActivity> toolActivity = [];
  String baseUrl = 'https://api.openai.com/v1';
  String model = '';
  String apiKey = '';
  bool includeLibrary = false;
  bool enableWrites = false;
  String? error;
  bool sending = false;
  bool testing = false;
  bool confirming = false;
  String? testStatus;
  AssistantConfirmation? pendingConfirmation;
  StreamSubscription<AssistantEvent>? _streamSubscription;
  Completer<void>? _streamDone;
  bool _cancelled = false;

  bool get canRetry =>
      !sending &&
      error != null &&
      messages.isNotEmpty &&
      messages.last.role == 'user';

  bool get hasApiKey => apiKey.trim().isNotEmpty;

  String? get activityLabel {
    if (toolActivity.isEmpty) return null;
    final last = toolActivity.last;
    return switch (last.status) {
      'running' => '正在调用工具：${last.tool}…',
      'confirm_required' => '等待你确认写入操作：${last.tool}',
      'done' => '已完成工具调用：${last.tool}',
      'denied' => '工具调用被拒绝：${last.tool}',
      'error' => '工具调用失败：${last.tool}',
      _ => '工具状态：${last.tool} (${last.status})',
    };
  }

  Future<void> load() async {
    baseUrl =
        await _secureStorage.read(key: 'ai.baseUrl') ??
        'https://api.openai.com/v1';
    model = await _secureStorage.read(key: 'ai.model') ?? '';
    apiKey = await _secureStorage.read(key: 'ai.apiKey') ?? '';
    includeLibrary =
        await _secureStorage.read(key: 'ai.includeLibrary') == 'true';
    enableWrites = await _secureStorage.read(key: 'ai.enableWrites') == 'true';
    final storedTools = await _secureStorage.read(key: 'ai.tools');
    if (storedTools != null && storedTools.isNotEmpty) {
      try {
        final decoded = jsonDecode(storedTools);
        if (decoded is Map) {
          for (final entry in toolEnabled.entries) {
            final value = decoded[entry.key];
            if (value is bool) toolEnabled[entry.key] = value;
          }
        }
      } catch (_) {
        // Ignore corrupt tool permissions and keep safe defaults.
      }
    }
    final history = await _secureStorage.read(key: 'ai.history');
    if (history != null && history.isNotEmpty && messages.isEmpty) {
      try {
        final decoded = jsonDecode(history);
        if (decoded is List) {
          for (final item in decoded.whereType<Map>().take(40)) {
            final role = '${item['role'] ?? ''}';
            final content = '${item['content'] ?? ''}';
            if ((role == 'user' || role == 'assistant') && content.isNotEmpty) {
              messages.add(AssistantMessage(role: role, content: content));
            }
          }
        }
      } catch (_) {
        // Ignore a corrupt local history rather than blocking startup.
      }
    }
    notifyListeners();
  }

  Future<void> saveConfig({
    required String baseUrl,
    required String model,
    required String apiKey,
  }) async {
    this.baseUrl = baseUrl.trim();
    this.model = model.trim();
    this.apiKey = apiKey.trim();
    await _secureStorage.write(key: 'ai.baseUrl', value: this.baseUrl);
    await _secureStorage.write(key: 'ai.model', value: this.model);
    await _secureStorage.write(key: 'ai.apiKey', value: this.apiKey);
    notifyListeners();
  }

  Future<bool> testConnection({
    required String baseUrl,
    required String model,
    required String apiKey,
  }) async {
    if (testing) return false;
    testing = true;
    testStatus = null;
    error = null;
    notifyListeners();
    try {
      final answer = await _api.testAssistant(
        baseUrl: baseUrl.trim(),
        model: model.trim(),
        apiKey: apiKey.trim(),
      );
      testStatus = answer.trim().isEmpty
          ? '连接成功，但返回为空。'
          : '连接成功：${answer.trim()}';
      notifyListeners();
      return true;
    } catch (exception) {
      error = friendlyError(exception, fallback: '连接测试失败，请检查服务地址、模型和 API Key。');
      testStatus = null;
      notifyListeners();
      return false;
    } finally {
      testing = false;
      notifyListeners();
    }
  }

  Future<void> setIncludeLibrary(bool value) async {
    includeLibrary = value;
    await _secureStorage.write(
      key: 'ai.includeLibrary',
      value: value ? 'true' : 'false',
    );
    notifyListeners();
  }

  Future<void> setEnableWrites(bool value) async {
    enableWrites = value;
    await _secureStorage.write(
      key: 'ai.enableWrites',
      value: value ? 'true' : 'false',
    );
    notifyListeners();
  }

  Future<void> setToolEnabled(String name, bool value) async {
    if (!toolEnabled.containsKey(name)) return;
    toolEnabled[name] = value;
    await _secureStorage.write(key: 'ai.tools', value: jsonEncode(toolEnabled));
    notifyListeners();
  }

  Future<void> clearHistory() async {
    await stop();
    messages.clear();
    pendingConfirmation = null;
    toolActivity.clear();
    error = null;
    await _secureStorage.delete(key: 'ai.history');
    notifyListeners();
  }

  Future<void> _saveHistory() async {
    try {
      if (messages.isEmpty) {
        await _secureStorage.delete(key: 'ai.history');
        return;
      }
      final payload = [
        for (final message in messages.takeLast(40))
          {'role': message.role, 'content': message.content},
      ];
      await _secureStorage.write(key: 'ai.history', value: jsonEncode(payload));
    } catch (_) {
      // History persistence is best-effort.
    }
  }

  Future<void> send(String text) async {
    final content = text.trim();
    if (content.isEmpty || sending) return;
    if (pendingConfirmation != null) {
      error = '请先确认或取消待处理的写入操作。';
      notifyListeners();
      return;
    }
    if (apiKey.isEmpty || model.isEmpty || baseUrl.isEmpty) {
      error = '请先在设置里填写兼容 OpenAI 的服务地址、模型和 API Key。';
      notifyListeners();
      return;
    }
    messages.add(AssistantMessage(role: 'user', content: content));
    messages.add(const AssistantMessage(role: 'assistant', content: ''));
    await _startStream();
  }

  Future<void> retryLast() async {
    if (sending || messages.isEmpty || messages.last.role != 'user') return;
    messages.add(const AssistantMessage(role: 'assistant', content: ''));
    await _startStream();
  }

  Future<void> _startStream() async {
    sending = true;
    _cancelled = false;
    error = null;
    toolActivity.clear();
    notifyListeners();

    final history = messages.sublist(0, messages.length - 1);
    final requestMessages = history.takeLast(12).toList();
    final done = Completer<void>();
    _streamDone = done;
    var answer = '';
    try {
      final stream = _api.chatStream(
        baseUrl: baseUrl,
        model: model,
        apiKey: apiKey,
        messages: requestMessages,
        includeLibrary: includeLibrary,
        tools: Map<String, bool>.from(toolEnabled),
        enableWrites: enableWrites,
      );
      _streamSubscription = stream.listen(
        (event) {
          switch (event.type) {
            case 'delta':
              answer += event.delta;
              messages[messages.length - 1] = AssistantMessage(
                role: 'assistant',
                content: answer,
              );
              break;
            case 'tool':
              toolActivity.add(
                AssistantToolActivity(
                  tool: event.tool,
                  status: event.status,
                  summary: event.summary,
                ),
              );
              if (toolActivity.length > 6) {
                toolActivity.removeRange(0, toolActivity.length - 6);
              }
              break;
            case 'confirm':
              pendingConfirmation = AssistantConfirmation(
                id: event.id,
                tool: event.tool,
                arguments: event.arguments,
                summary: event.summary,
              );
              break;
            case 'error':
              if (event.error.isNotEmpty) {
                error = friendlyError(
                  event.error,
                  fallback: 'AI 服务请求失败，请稍后重试。',
                );
              }
              break;
            case 'done':
              break;
          }
          notifyListeners();
        },
        onError: (Object exception, StackTrace _) {
          if (!_cancelled) {
            error = friendlyError(exception, fallback: 'AI 请求失败，请稍后重试。');
          }
          _finishStream();
        },
        onDone: _finishStream,
        cancelOnError: true,
      );
      await done.future;
    } catch (exception) {
      if (!_cancelled) {
        error = friendlyError(exception, fallback: 'AI 请求失败，请稍后重试。');
      }
    }
    _streamSubscription = null;
    _streamDone = null;
    if (answer.trim().isEmpty &&
        messages.isNotEmpty &&
        messages.last.role == 'assistant' &&
        messages.last.content.isEmpty) {
      messages.removeLast();
    }
    if (!_cancelled &&
        answer.trim().isEmpty &&
        pendingConfirmation == null &&
        error == null) {
      error = 'AI 提供方返回了空响应';
    }
    sending = false;
    await _saveHistory();
    notifyListeners();
  }

  Future<void> resolveConfirmation(bool approved) async {
    final pending = pendingConfirmation;
    if (pending == null || confirming) return;
    confirming = true;
    error = null;
    notifyListeners();
    try {
      final outcome = await _api.confirmAssistant(
        id: pending.id,
        approved: approved,
      );
      pendingConfirmation = null;
      final message = switch (outcome.status) {
        'executed' =>
          '已执行 ${outcome.tool}：${outcome.result.isEmpty ? '完成' : outcome.result}',
        'denied' => '已取消 ${outcome.tool} 的执行。',
        _ =>
          '${outcome.tool} 执行失败：${outcome.result.isEmpty ? '未知错误' : outcome.result}',
      };
      messages.add(AssistantMessage(role: 'assistant', content: message));
      await _saveHistory();
    } catch (exception) {
      error = friendlyError(exception, fallback: 'AI 请求失败，请稍后重试。');
      if (exception is ApiException && exception.status == 404) {
        pendingConfirmation = null;
      }
    } finally {
      confirming = false;
      notifyListeners();
    }
  }

  void _finishStream() {
    final done = _streamDone;
    if (done != null && !done.isCompleted) done.complete();
  }

  Future<void> stop() async {
    if (!sending) return;
    _cancelled = true;
    final done = _streamDone;
    final subscription = _streamSubscription;
    _streamSubscription = null;
    _streamDone = null;
    await subscription?.cancel();
    if (messages.isNotEmpty &&
        messages.last.role == 'assistant' &&
        messages.last.content.isEmpty) {
      messages.removeLast();
    }
    sending = false;
    if (done != null && !done.isCompleted) done.complete();
    await _saveHistory();
    notifyListeners();
  }

  @override
  void dispose() {
    _streamSubscription?.cancel();
    super.dispose();
  }
}

extension<T> on List<T> {
  Iterable<T> takeLast(int count) => skip(length > count ? length - count : 0);
}
