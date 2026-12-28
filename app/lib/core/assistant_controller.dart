import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api_client.dart';
import 'models.dart';

class AssistantController extends ChangeNotifier {
  AssistantController(this._api);

  final ApiClient _api;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  final List<AssistantMessage> messages = [];
  String baseUrl = 'https://api.openai.com/v1';
  String model = '';
  String apiKey = '';
  bool includeLibrary = false;
  String? error;
  bool sending = false;
  bool testing = false;
  String? testStatus;
  StreamSubscription<String>? _streamSubscription;
  Completer<void>? _streamDone;
  bool _cancelled = false;

  Future<void> load() async {
    baseUrl =
        await _secureStorage.read(key: 'ai.baseUrl') ??
        'https://api.openai.com/v1';
    model = await _secureStorage.read(key: 'ai.model') ?? '';
    apiKey = await _secureStorage.read(key: 'ai.apiKey') ?? '';
    includeLibrary =
        await _secureStorage.read(key: 'ai.includeLibrary') == 'true';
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
      error = exception is ApiException ? exception.message : '$exception';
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

  Future<void> clearHistory() async {
    await stop();
    messages.clear();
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
    if (apiKey.isEmpty || model.isEmpty || baseUrl.isEmpty) {
      error = '请先在设置里填写兼容 OpenAI 的服务地址、模型和 API Key。';
      notifyListeners();
      return;
    }
    messages.add(AssistantMessage(role: 'user', content: content));
    messages.add(const AssistantMessage(role: 'assistant', content: ''));
    sending = true;
    _cancelled = false;
    error = null;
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
      );
      _streamSubscription = stream.listen(
        (delta) {
          answer += delta;
          messages[messages.length - 1] = AssistantMessage(
            role: 'assistant',
            content: answer,
          );
          notifyListeners();
        },
        onError: (Object exception, StackTrace _) {
          if (!_cancelled) {
            error = exception is ApiException
                ? exception.message
                : '$exception';
          }
          _finishStream();
        },
        onDone: _finishStream,
        cancelOnError: true,
      );
      await done.future;
    } catch (exception) {
      if (!_cancelled) {
        error = exception is ApiException ? exception.message : '$exception';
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
    if (!_cancelled && answer.trim().isEmpty) {
      error ??= 'AI 提供方返回了空响应';
    }
    sending = false;
    await _saveHistory();
    notifyListeners();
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
