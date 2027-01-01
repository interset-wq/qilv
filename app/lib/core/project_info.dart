import 'package:package_info_plus/package_info_plus.dart';

const qilvRepositoryUrl = 'https://github.com/interset-wq/qilv';
const qilvIssuesUrl = '$qilvRepositoryUrl/issues';
const qilvReleasesUrl = '$qilvRepositoryUrl/releases';
const qilvLicenseName = 'AGPL-3.0-only';
const qilvLicenseAsset = 'assets/legal/LICENSE';
const qilvThirdPartyNoticesAsset = 'assets/legal/THIRD_PARTY_NOTICES.md';

/// App version and build metadata shown in Settings.
class ProjectVersion {
  const ProjectVersion({required this.version, this.buildNumber = ''});

  final String version;
  final String buildNumber;

  String get label {
    final trimmed = version.trim();
    if (trimmed.isEmpty) return '未知版本';
    final base = trimmed.startsWith('v') ? trimmed : 'v$trimmed';
    final build = buildNumber.trim();
    return build.isEmpty ? base : '$base ($build)';
  }
}

Future<ProjectVersion> loadProjectVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    return ProjectVersion(version: info.version, buildNumber: info.buildNumber);
  } catch (_) {
    return const ProjectVersion(version: '');
  }
}
