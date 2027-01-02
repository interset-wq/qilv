import 'dart:async';

/// Error carrying a local API status/code plus a fallback message.
class ApiException implements Exception {
  const ApiException(this.message, {this.status = 0, this.code = ''});

  final String message;
  final int status;
  final String code;

  @override
  String toString() => message;

  /// Returns a user-facing message that prefers known API error codes.
  String get friendlyMessage => onlineErrorText(code, message);
}

const genericErrorText = '操作失败，请稍后重试。';

final _chinesePattern = RegExp(r'[\u4e00-\u9fff]');

bool _hasChinese(String value) => _chinesePattern.hasMatch(value);

/// Maps stable backend error codes and raw messages to readable Chinese copy.
///
/// Technical provider details are never shown directly to users.
String onlineErrorText(String? code, [String? fallback]) {
  final key = (code ?? '').trim();
  final mapped = switch (key) {
    'online_not_enabled' => '请先开启在线播放与下载，并同意使用说明。',
    'terms_not_accepted' => '需要先同意在线使用说明。',
    'login_required' => '该音源需要有效的登录 Cookie，请在「设置 → 音源与账号」中填写。',
    'region_restricted' => '该曲目在当前地区不可用。',
    'copyright_restricted' => '该曲目受版权限制，无法播放或下载。',
    'vip_required' => '该曲目或音质需要会员权益，当前账号不可用。',
    'provider_restricted' => '音源未返回可用流，可能需要登录、会员或受版权限制。',
    'preview_only' => '该音源仅支持授权试听，不提供完整播放或下载。',
    'quality_unavailable' => '当前账号或该曲目不提供所选音质。',
    'invalid_quality' => '该音源不支持所选音质。',
    'capability_unsupported' => '该音源不支持此操作。',
    'provider_unavailable' => '音源暂时不可用或请求超时，请稍后重试。',
    'provider_cooldown' => '该音源刚连续失败，正在短暂冷却，请稍后重试。',
    'provider_error' => '音源返回异常，请稍后重试。',
    'source_not_found' => '未找到对应音源，请刷新音源列表后重试。',
    'download_not_active' => '下载当前不在进行中。',
    'download_not_paused' => '只有已暂停的下载可以继续。',
    'download_not_resumable' => '该下载无法继续，请重新创建下载。',
    'download_interrupted' => '应用重启导致下载中断，可点击重试重新解析音源。',
    'download_not_retryable' => '未找到可用的音源来重试此下载。',
    'download_not_found' => '下载记录不存在。',
    'download_not_completed' => '只有已完成的下载可以导出或转换。',
    'download_file_missing' => '下载文件已不存在，可能已被移除。',
    'download_failed' => '创建下载失败，请稍后重试。',
    'download_replace_failed' => '替换下载文件失败，请稍后重试。',
    'downloads_unavailable' => '下载服务暂不可用，请稍后重试。',
    'unsupported_format' => '仅支持 MP3、FLAC 与 M4A 格式。',
    'unsupported_path' => '该曲目不是可用于此操作的本地文件路径。',
    'permission_denied' => '没有该曲目或文件夹的写入权限；请重新选择音乐文件夹并允许写入，或检查系统授权后重试。',
    'content_write_failed' => '写回 Android 曲目失败，文件可能只读、已被移动或系统拒绝写入。',
    'invalid_size' => '文件大小无效。',
    'too_many_paths' => '一次最多处理 500 首曲目，请分批操作。',
    'tag_write_failed' => '写入歌曲标签失败，文件可能不受支持或无法修改。',
    'invalid_template' => '重命名路径模板无效，请包含 {artist}、{title}、{album} 或 {id}。',
    'target_exists' => '目标文件已存在，未覆盖。',
    'no_organize_history' => '没有可撤销的整理记录。',
    'invalid_batch' => '整理记录编号无效。',
    'rename_failed' => '重命名或移动文件失败，请检查文件权限或磁盘状态。',
    'unsupported_operation' => '当前文件夹或文件提供方不支持该操作。',
    'content_restore_required' => '该 Android 文件夹曲目需要在 Android 设备上恢复。',
    'metadata_invalid' => '歌曲信息不完整，请检查标题。',
    'file_not_found' => '找不到目标文件，可能已被移动或删除。',
    'query_required' => '请输入搜索内容。',
    'invalid_json' => '请求参数有误，请重试。',
    'unauthorized' => '本地访问凭证无效，请重新启动应用。',
    'storage_error' => '本地存储读写失败，请稍后重试。',
    'scan_failed' => '扫描曲库失败，请检查文件夹是否可访问。',
    'import_failed' => '导入曲库失败，请检查文件或目录。',
    'prune_failed' => '清理曲库记录失败，请稍后重试。',
    'delete_failed' => '删除曲目失败，请稍后重试。',
    'invalid_root' => '请选择可用的曲库文件夹。',
    'root_not_found' => '曲库中未找到该目录，请刷新后重试。',
    'root_remove_failed' => '移除曲库目录失败，请稍后重试。',
    'invalid_path' => '文件路径无效或文件不存在。',
    'invalid_paths' => '请选择至少一首本地曲目。',
    'track_not_found' => '曲库中未找到该曲目，请重新扫描。',
    'playlist_unavailable' => '歌单功能暂不可用，请稍后重试。',
    'playlist_invalid' => '歌单信息无效，请重试。',
    'invalid_playlist' => '歌单不存在或已被删除。',
    'playlist_not_found' => '歌单不存在，可能已被删除。',
    'invalid_tracks' => '请选择至少一首本地曲目。',
    'invalid_track' => '曲目信息无效。',
    'playlist_update_failed' => '更新歌单失败，请稍后重试。',
    'playlist_create_failed' => '创建歌单失败，请稍后重试。',
    'playlist_exists' => '已存在同名歌单，请选择合并、创建新歌单或覆盖。',
    'invalid_conflict_mode' => '歌单导入冲突处理方式无效，请重试。',
    'no_matching_tracks' => 'M3U 中没有匹配本地曲库的曲目，原歌单未修改。',
    'playlist_name_invalid' => '歌单名称不能超过 60 个字符。',
    'backup_failed' => '备份操作失败，请稍后重试。',
    'backup_invalid' => '备份文件无效或已损坏。',
    'invalid_format' => '仅支持导出 M3U / M3U8 歌单。',
    'covers_unavailable' => '封面缓存暂不可用。',
    'invalid_cover_url' => '封面地址无效，请使用公开的 HTTP(S) 链接。',
    'cover_not_image' => '音源返回的不是有效图片。',
    'cover_too_large' => '封面图片过大，无法保存。',
    'cover_unavailable' => '读取封面失败，请稍后重试。',
    'cover_not_found' => '该曲目没有可用封面。',
    'cover_save_failed' => '保存封面失败，请稍后重试。',
    'assistant_error' => 'AI 服务请求失败，请检查服务地址、模型和 API Key 后重试。',
    'confirmation_unavailable' => '该操作已失效，请重新发起。',
    'audit_read_failed' => '读取操作日志失败，请稍后重试。',
    'audit_clear_failed' => '清空操作日志失败，请稍后重试。',
    'stream_unsupported' => '当前环境不支持流式响应。',
    'invalid_limit' => '请求数量无效。',
    'invalid_session' => '听歌记录信息无效。',
    'invalid_duration' => '播放时长无效。',
    'invalid_time' => '时间格式无效。',
    'invalid_timezone' => '时区信息无效。',
    'invalid_track_key' => '曲目标识无效。',
    'not_found' => '未找到对应记录。',
    _ => null,
  };
  if (mapped != null) return mapped;
  final raw = (fallback ?? '').trim();
  if (raw.isNotEmpty && _hasChinese(raw) && !raw.contains('Exception')) {
    return raw.replaceFirst(RegExp(r'^(Bad state|Exception):\s*'), '');
  }
  final lower = raw.toLowerCase();
  if (lower.contains('socketexception') ||
      lower.contains('clientexception') ||
      lower.contains('connection refused') ||
      lower.contains('failed host lookup') ||
      lower.contains('xmlhttprequest') ||
      lower.contains('handshakeexception') ||
      lower.contains('connection reset')) {
    return '无法连接栖律核心，请确认服务正在运行后重试。';
  }
  if (lower.contains('timeout') || lower.contains('timed out')) {
    return '请求超时，请稍后重试。';
  }
  return genericErrorText;
}

/// Converts any thrown value into concise copy suitable for the UI.
String friendlyError(Object error, {String fallback = genericErrorText}) {
  if (error is ApiException) return error.friendlyMessage;
  if (error is TimeoutException) return '请求超时，请稍后重试。';
  if (error is FormatException) {
    final message = error.message.trim();
    if (_hasChinese(message)) return message;
    return fallback;
  }
  if (error is String) {
    final value = error.trim();
    if (value.isEmpty) return fallback;
    final lower = value.toLowerCase();
    if (lower.contains('socketexception') ||
        lower.contains('clientexception') ||
        lower.contains('connection refused') ||
        lower.contains('failed host lookup') ||
        lower.contains('timeout') ||
        lower.contains('timed out')) {
      return friendlyError(StateError(value), fallback: fallback);
    }
    if (_hasChinese(value) && !value.contains('Exception')) {
      return onlineErrorText('', value);
    }
    return fallback;
  }
  var raw = error.toString().trim();
  if (raw.startsWith('Bad state: ')) raw = raw.substring(11);
  if (raw.startsWith('Exception: ')) raw = raw.substring(11);
  final lower = raw.toLowerCase();
  if (lower.contains('socketexception') ||
      lower.contains('clientexception') ||
      lower.contains('connection refused') ||
      lower.contains('failed host lookup') ||
      lower.contains('xmlhttprequest') ||
      lower.contains('handshakeexception') ||
      lower.contains('connection reset')) {
    return '无法连接栖律核心，请确认服务正在运行后重试。';
  }
  if (lower.contains('timeout') || lower.contains('timed out')) {
    return '请求超时，请稍后重试。';
  }
  if (_hasChinese(raw)) return onlineErrorText('', raw);
  return fallback;
}
