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
  String? error;
  bool sending = false;

  Future<void> load() async {
    baseUrl = await _secureStorage.read(key: 'ai.baseUrl') ?? baseUrl;
    model = await _secureStorage.read(key: 'ai.model') ?? '';
    apiKey = await _secureStorage.read(key: 'ai.apiKey') ?? '';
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

  Future<void> send(String text) async {
    final content = text.trim();
    if (content.isEmpty || sending) return;
    if (apiKey.isEmpty || model.isEmpty || baseUrl.isEmpty) {
      error = '先在助手设置里填写兼容 OpenAI 的服务地址、模型和 API Key。';
      notifyListeners();
      return;
    }
    messages.add(AssistantMessage(role: 'user', content: content));
    sending = true;
    error = null;
    notifyListeners();
    try {
      final answer = await _api.chat(
        baseUrl: baseUrl,
        model: model,
        apiKey: apiKey,
        messages: messages.takeLast(12).toList(),
      );
      messages.add(AssistantMessage(role: 'assistant', content: answer));
    } on ApiException catch (exception) {
      error = exception.message;
      messages.removeLast();
    } finally {
      sending = false;
      notifyListeners();
    }
  }
}

extension<T> on List<T> {
  Iterable<T> takeLast(int count) => skip(length > count ? length - count : 0);
}
