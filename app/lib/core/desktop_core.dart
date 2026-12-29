import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'app_bootstrap.dart';

const _defaultDesktopPort = 43821;
const _tokenStorageKey = 'core.apiToken';

Process? _coreProcess;

/// Stops the bundled desktop core started by [bootstrapDesktopCore].
Future<void> stopDesktopCore() async {
  final process = _coreProcess;
  _coreProcess = null;
  if (process == null) return;
  process.kill();
  try {
    await process.exitCode.timeout(const Duration(seconds: 2));
  } on TimeoutException {
    process.kill(ProcessSignal.sigkill);
  } catch (_) {
    // The process may have already exited.
  }
}

/// Resolves the loopback core connection for desktop builds.
///
/// Release bundles ship `qilv-core` next to the Flutter executable. If the
/// bundled core exists it is launched with a per-install token and persistent
/// user data directory. Development runs without a bundled core keep using the
/// compile-time URL/token so a separately started `go run ./cmd/qilv-core` works
/// as before.
Future<BootstrapConfig> bootstrapDesktopCore() async {
  const compiledUrl = String.fromEnvironment('QILV_API_URL');
  if (compiledUrl.isNotEmpty) {
    const compiledToken = String.fromEnvironment('QILV_API_TOKEN');
    return BootstrapConfig(
      baseUrl: compiledUrl,
      token: compiledToken.isEmpty ? 'qilv-local-dev' : compiledToken,
    );
  }

  final executableDir = File(Platform.resolvedExecutable).parent.path;
  final separator = Platform.pathSeparator;
  final candidateName = Platform.isWindows ? 'qilv-core.exe' : 'qilv-core';
  final coreFile = File('$executableDir$separator$candidateName');
  if (!coreFile.existsSync()) {
    const defaultToken = String.fromEnvironment('QILV_API_TOKEN');
    return BootstrapConfig(
      baseUrl: 'http://127.0.0.1:$_defaultDesktopPort',
      token: defaultToken.isEmpty ? 'qilv-local-dev' : defaultToken,
    );
  }

  final runtimeEnv = Platform.environment;
  final port = _parsePort(runtimeEnv['QILV_PORT']);
  final baseUrl = 'http://127.0.0.1:$port';
  final token = await _resolveToken(runtimeEnv['QILV_API_TOKEN']);
  if (await _coreHealthy(baseUrl, token)) {
    return BootstrapConfig(baseUrl: baseUrl, token: token);
  }

  final process = await Process.start(
    coreFile.path,
    const [],
    workingDirectory: executableDir,
    environment: {'QILV_API_TOKEN': token, 'QILV_PORT': '$port'},
  );
  _coreProcess = process;
  unawaited(process.stdout.drain<void>());
  unawaited(process.stderr.drain<void>());
  unawaited(
    process.exitCode.then((code) {
      if (identical(_coreProcess, process)) _coreProcess = null;
      if (code != 0) {
        stderr.writeln('qilv-core exited with code $code');
      }
    }),
  );

  final deadline = DateTime.now().add(const Duration(seconds: 8));
  while (DateTime.now().isBefore(deadline)) {
    if (await _coreHealthy(baseUrl, token)) {
      return BootstrapConfig(baseUrl: baseUrl, token: token);
    }
    if (_coreProcess == null) {
      throw StateError('本地核心进程已退出，请检查数据目录权限后重试。');
    }
    await Future<void>.delayed(const Duration(milliseconds: 150));
  }
  await stopDesktopCore();
  throw TimeoutException('本地核心在 8 秒内未就绪。');
}

int _parsePort(String? raw) {
  final value = int.tryParse(raw?.trim() ?? '');
  if (value == null || value < 1 || value > 65535) {
    return _defaultDesktopPort;
  }
  return value;
}

Future<String> _resolveToken(String? envToken) async {
  if (envToken != null && envToken.trim().isNotEmpty) {
    return envToken.trim();
  }
  const storage = FlutterSecureStorage();
  try {
    final existing = await storage.read(key: _tokenStorageKey);
    if (existing != null && existing.trim().isNotEmpty) {
      return existing.trim();
    }
    final token = generateApiToken();
    await storage.write(key: _tokenStorageKey, value: token);
    return token;
  } catch (_) {
    // Fall back to a per-process token when desktop secure storage is
    // unavailable (for example in a portable environment without a keyring).
    return generateApiToken();
  }
}

Future<bool> _coreHealthy(String baseUrl, String token) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(milliseconds: 400);
  try {
    final request = await client
        .getUrl(Uri.parse('$baseUrl/api/v1/health'))
        .timeout(const Duration(milliseconds: 700));
    request.headers.set('X-Qilv-Token', token);
    final response = await request.close().timeout(
      const Duration(milliseconds: 700),
    );
    await response.drain<void>();
    return response.statusCode == HttpStatus.ok;
  } catch (_) {
    return false;
  } finally {
    client.close(force: true);
  }
}
