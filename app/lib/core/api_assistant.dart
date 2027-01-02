part of 'api_client.dart';

/// Assistant chat and audit endpoints.
extension ApiClientAssistant on ApiClient {
  Future<String> testAssistant({
    required String baseUrl,
    required String model,
    required String apiKey,
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/assistant/test',
      body: {
        'config': {'baseUrl': baseUrl, 'model': model, 'apiKey': apiKey},
      },
      timeout: const Duration(seconds: 50),
    );
    return '${data['answer'] ?? ''}';
  }

  Future<String> chat({
    required String baseUrl,
    required String model,
    required String apiKey,
    required List<AssistantMessage> messages,
    bool includeLibrary = false,
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/assistant/chat',
      body: {
        'config': {
          'baseUrl': baseUrl,
          'model': model,
          'apiKey': apiKey,
          'includeLibrary': includeLibrary,
        },
        'messages': messages.map((message) => message.toJson()).toList(),
      },
      timeout: const Duration(seconds: 70),
    );
    return '${data['answer'] ?? ''}';
  }

  /// Executes or cancels a pending assistant write-tool confirmation.
  Future<AssistantConfirmOutcome> confirmAssistant({
    required String id,
    required bool approved,
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/assistant/confirm',
      body: {'id': id, 'approved': approved},
      timeout: const Duration(seconds: 50),
    );
    return AssistantConfirmOutcome.fromJson(data);
  }

  Future<List<Map<String, dynamic>>> assistantAudit() async {
    final data = await _request('GET', '/api/v1/assistant/audit');
    return _list(
      data,
      'entries',
    ).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> clearAssistantAudit() =>
      _request('POST', '/api/v1/assistant/audit/clear');

  /// Streams typed assistant events (deltas, tool statuses, confirmations).
  Stream<AssistantEvent> chatStream({
    required String baseUrl,
    required String model,
    required String apiKey,
    required List<AssistantMessage> messages,
    bool includeLibrary = false,
    Map<String, bool> tools = const {},
    bool enableWrites = false,
  }) async* {
    final client = http.Client();
    try {
      final request = http.Request(
        'POST',
        Uri.parse('$baseUrl/api/v1/assistant/chat/stream'),
      );
      request.headers.addAll({
        'Accept': 'text/event-stream',
        'Content-Type': 'application/json',
        'X-Qilv-Token': token,
      });
      request.body = jsonEncode({
        'config': {
          'baseUrl': baseUrl,
          'model': model,
          'apiKey': apiKey,
          'includeLibrary': includeLibrary,
          'tools': tools,
          'enableWrites': enableWrites,
        },
        'messages': messages.map((message) => message.toJson()).toList(),
      });
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final body = await response.stream.bytesToString();
        String message = '请求失败 (${response.statusCode})';
        String errorCode = '';
        try {
          final decoded = jsonDecode(body);
          final error = decoded is Map ? decoded['error'] : null;
          if (error is Map && error['message'] is String) {
            message = error['message'] as String;
          }
          if (error is Map && error['code'] is String) {
            errorCode = error['code'] as String;
          }
        } catch (_) {}
        throw ApiException(
          message,
          status: response.statusCode,
          code: errorCode,
        );
      }
      final lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await for (final line in lines) {
        if (!line.startsWith('data:')) continue;
        final payload = line.substring(5).trim();
        if (payload.isEmpty) continue;
        final dynamic decoded;
        try {
          decoded = jsonDecode(payload);
        } catch (_) {
          continue;
        }
        if (decoded is! Map) continue;
        final event = AssistantEvent.fromJson(
          Map<String, dynamic>.from(decoded),
        );
        if (event.error.isNotEmpty) {
          throw ApiException(event.error);
        }
        if (event.type == 'delta' && event.delta.isEmpty) continue;
        if (event.type.isEmpty) continue;
        yield event;
      }
    } on ApiException {
      rethrow;
    } catch (error) {
      throw const ApiException('无法连接栖律核心，请确认服务正在运行后重试。');
    } finally {
      client.close();
    }
  }
}
