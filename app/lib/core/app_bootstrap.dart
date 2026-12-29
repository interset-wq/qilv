import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'apple_library_bridge.dart';
import 'desktop_core.dart';

/// Connection details for the local Go core, resolved before the UI starts.
class BootstrapConfig {
  const BootstrapConfig({required this.baseUrl, required this.token});

  final String baseUrl;
  final String token;
}

const _androidChannel = MethodChannel('qilv/android');
const _tokenStorageKey = 'core.apiToken';

/// Generates a per-install secret used to authenticate local loopback requests.
String generateApiToken([Random? random]) {
  final rng = random ?? Random.secure();
  final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
  return base64UrlEncode(bytes).replaceAll('=', '');
}

Future<String> loadOrCreateCoreToken([FlutterSecureStorage? storage]) async {
  final secureStorage = storage ?? const FlutterSecureStorage();
  final existing = await secureStorage.read(key: _tokenStorageKey);
  if (existing != null && existing.trim().isNotEmpty) {
    return existing;
  }
  final token = generateApiToken();
  await secureStorage.write(key: _tokenStorageKey, value: token);
  return token;
}

/// Boots the embedded core on mobile and resolves the loopback address and
/// token used by [ApiClient]. Desktop development keeps talking to the
/// separately started core on the fixed development port.
Future<BootstrapConfig> bootstrapApp() async {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    final token = await loadOrCreateCoreToken();
    final support = await getApplicationSupportDirectory();
    final dataDir = Directory('${support.path}${Platform.pathSeparator}qilv');
    await dataDir.create(recursive: true);
    final port = await _androidChannel.invokeMethod<int>('startCore', {
      'dataDir': dataDir.path,
      'token': token,
    });
    if (port == null || port <= 0) {
      throw StateError('Android did not return a local core port');
    }
    return BootstrapConfig(baseUrl: 'http://127.0.0.1:$port', token: token);
  }
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    final token = await loadOrCreateCoreToken();
    final port = await const AppleLibraryBridge().startCore(token);
    return BootstrapConfig(baseUrl: 'http://127.0.0.1:$port', token: token);
  }
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS)) {
    return bootstrapDesktopCore();
  }
  return const BootstrapConfig(
    baseUrl: String.fromEnvironment(
      'QILV_API_URL',
      defaultValue: 'http://127.0.0.1:43821',
    ),
    token: String.fromEnvironment(
      'QILV_API_TOKEN',
      defaultValue: 'qilv-local-dev',
    ),
  );
}
