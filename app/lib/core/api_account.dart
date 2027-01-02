part of 'api_client.dart';

/// Source account and QR-login helpers kept out of the main API client.
extension ApiClientAccount on ApiClient {
  Future<QRLoginSession> createQRLogin(
    String source, {
    String loginType = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/qr-login/create',
      body: {
        'source': source,
        if (loginType.trim().isNotEmpty) 'loginType': loginType,
      },
      timeout: const Duration(seconds: 35),
    );
    return QRLoginSession.fromJson(data);
  }

  Future<QRLoginResult> checkQRLogin(
    String source,
    String key, {
    String loginType = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/qr-login/check',
      body: {
        'source': source,
        'key': key,
        if (loginType.trim().isNotEmpty) 'loginType': loginType,
      },
      timeout: const Duration(seconds: 35),
    );
    return QRLoginResult.fromJson(data);
  }

  Future<AccountStatus> sourceAccountStatus(
    String source, {
    String cookie = '',
  }) async {
    final data = await _request(
      'POST',
      '/api/v1/sources/account-status',
      body: {'source': source, if (cookie.trim().isNotEmpty) 'cookie': cookie},
      timeout: const Duration(seconds: 25),
    );
    return AccountStatus.fromJson(data);
  }
}
