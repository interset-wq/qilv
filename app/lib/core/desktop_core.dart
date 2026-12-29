import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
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
/// Release bundles ship `qilv-core` next to the Flutter executable. It is
/// launched on an ephemeral loopback port with a one-time token file and a
/// JSON handshake on stdout, then exits automatically if the UI process dies.
/// Development runs without a bundled core keep using the compile-time URL or
/// the fixed development port.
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

  await stopDesktopCore();
  final token = await _resolveToken(Platform.environment['QILV_API_TOKEN']);
  final tokenFile = File(
    '${Directory.systemTemp.path}${Platform.pathSeparator}'
    'qilv-core-token-$pid-${DateTime.now().microsecondsSinceEpoch}',
  );
  await tokenFile.writeAsString(token, flush: true);
  if (!Platform.isWindows) {
    try {
      await Process.run('chmod', ['600', tokenFile.path]);
    } catch (_) {
      // Best effort on platforms without chmod.
    }
  }

  Process process;
  try {
    process = await Process.start(coreFile.path, [
      '--addr',
      '127.0.0.1:0',
      '--token-file',
      tokenFile.path,
      '--json',
      '--parent-pid',
      '$pid',
    ], workingDirectory: executableDir);
  } catch (_) {
    await _deleteQuietly(tokenFile);
    rethrow;
  }
  _coreProcess = process;
  process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen(
    (line) {
      if (line.trim().isNotEmpty) debugPrint('qilv-core: ${line.trim()}');
    },
  );

  final completer = Completer<Map<String, dynamic>>();
  late StreamSubscription<String> stdoutSub;
  stdoutSub = process.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .listen((line) {
        if (completer.isCompleted || line.trim().isEmpty) return;
        try {
          final decoded = jsonDecode(line);
          if (decoded is Map && decoded['port'] is int) {
            completer.complete(Map<String, dynamic>.from(decoded));
          }
        } catch (_) {
          debugPrint('qilv-core stdout: $line');
        }
      });
  unawaited(
    process.exitCode.then((code) {
      if (identical(_coreProcess, process)) _coreProcess = null;
      if (!completer.isCompleted) {
        completer.completeError(StateError('本地核心已退出 (code $code)'));
      } else if (code != 0) {
        debugPrint('qilv-core exited with code $code');
      }
    }),
  );

  Map<String, dynamic> payload;
  try {
    payload = await completer.future.timeout(
      const Duration(seconds: 25),
      onTimeout: () => throw TimeoutException('本地核心启动超时'),
    );
  } catch (_) {
    if (identical(_coreProcess, process)) {
      process.kill();
      _coreProcess = null;
    }
    rethrow;
  } finally {
    await stdoutSub.cancel();
    await _deleteQuietly(tokenFile);
  }
  final port = payload['port'] as int;
  return BootstrapConfig(baseUrl: 'http://127.0.0.1:$port', token: token);
}

Future<void> _deleteQuietly(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } catch (_) {
    // The temporary token file is harmless if cleanup fails.
  }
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
