import 'dart:convert';

import 'package:http/http.dart' as http;

import 'project_info.dart';

const qilvLatestReleaseApi =
    'https://api.github.com/repos/interset-wq/qilv/releases/latest';

class UpdateCheckException implements Exception {
  const UpdateCheckException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.currentVersion,
    required this.latestVersion,
    required this.hasUpdate,
    this.releaseUrl = '',
    this.releaseName = '',
    this.publishedAt = '',
  });

  final String currentVersion;
  final String latestVersion;
  final bool hasUpdate;
  final String releaseUrl;
  final String releaseName;
  final String publishedAt;
}

/// Compares dotted numeric versions, ignoring leading `v` and build metadata.
int compareVersions(String left, String right) {
  List<int> parts(String value) {
    final cleaned = value
        .trim()
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split(RegExp(r'[+\-]'))
        .first;
    return [for (final part in cleaned.split('.')) int.tryParse(part) ?? 0];
  }

  final a = parts(left);
  final b = parts(right);
  final length = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < length; i++) {
    final av = i < a.length ? a[i] : 0;
    final bv = i < b.length ? b[i] : 0;
    if (av != bv) return av.compareTo(bv);
  }
  return 0;
}

Future<UpdateCheckResult> checkForUpdates({
  required String currentVersion,
  http.Client? client,
}) async {
  http.Response response;
  try {
    final uri = Uri.parse(qilvLatestReleaseApi);
    const headers = {
      'Accept': 'application/vnd.github+json',
      'User-Agent': 'QILV',
    };
    final request = client == null
        ? http.get(uri, headers: headers)
        : client.get(uri, headers: headers);
    response = await request.timeout(const Duration(seconds: 10));
  } catch (_) {
    throw const UpdateCheckException('检查更新失败，请检查网络连接后重试。');
  }
  if (response.statusCode == 404) {
    throw const UpdateCheckException('尚未找到可用的 GitHub Release。');
  }
  if (response.statusCode != 200) {
    throw UpdateCheckException('检查更新失败（HTTP ${response.statusCode}）。');
  }
  Map<String, dynamic> payload;
  try {
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map) throw const FormatException();
    payload = Map<String, dynamic>.from(decoded);
  } catch (_) {
    throw const UpdateCheckException('更新信息格式无法解析。');
  }
  final latest = '${payload['tag_name'] ?? ''}'.trim().replaceFirst(
    RegExp(r'^[vV]'),
    '',
  );
  if (latest.isEmpty) {
    throw const UpdateCheckException('最新 Release 缺少版本号。');
  }
  final releaseUrl = '${payload['html_url'] ?? ''}'.trim();
  return UpdateCheckResult(
    currentVersion: currentVersion,
    latestVersion: latest,
    hasUpdate: compareVersions(latest, currentVersion) > 0,
    releaseUrl: releaseUrl.isEmpty ? qilvReleasesUrl : releaseUrl,
    releaseName: '${payload['name'] ?? ''}'.trim(),
    publishedAt: '${payload['published_at'] ?? ''}'.trim(),
  );
}
