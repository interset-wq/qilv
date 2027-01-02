part of 'player_controller.dart';

extension _PlayerControllerSnapshot on PlayerController {
  Future<void> _saveSnapshot() async {
    if (_disposed) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (queue.isEmpty) {
        await prefs.remove(PlayerController._snapshotKey);
        return;
      }
      await prefs.setString(
        PlayerController._snapshotKey,
        jsonEncode({
          'queue': queue.map((track) => track.toJson()).toList(),
          'index': index,
          'positionMs': position.inMilliseconds,
          'shuffle': shuffle,
          'repeat': repeat.name,
          if (_queueMeta != null)
            'playlist': {
              'id': _queueMeta!.id,
              'title': _queueMeta!.title,
              'kind': _queueMeta!.kind.name,
              'description': _queueMeta!.description,
              'sourceId': _queueMeta!.sourceId,
              'coverUrl': _queueMeta!.coverUrl,
            },
        }),
      );
    } catch (_) {
      // Persistence is best-effort; playback must keep working if storage fails.
    }
  }

  Future<void> _restoreSnapshot() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!(prefs.getBool(settingsRestoreQueueKey) ?? true)) return;
      final raw = prefs.getString(PlayerController._snapshotKey);
      if (raw == null || raw.isEmpty) return;
      final data = jsonDecode(raw);
      if (data is! Map) return;
      final rawQueue = data['queue'];
      if (rawQueue is! List) return;
      final restored = rawQueue
          .whereType<Map>()
          .map((item) => LocalTrack.fromJson(Map<String, dynamic>.from(item)))
          .where((track) => track.path.isNotEmpty)
          .toList();
      if (restored.isEmpty) return;
      queue = List.unmodifiable(restored);
      final rawPlaylist = data['playlist'];
      if (rawPlaylist is Map) {
        final playlist = Map<String, dynamic>.from(rawPlaylist);
        final kind = PlaylistKind.values
            .where((value) => value.name == playlist['kind'])
            .firstOrNull;
        _queueMeta = MusicPlaylist(
          id: '${playlist['id'] ?? 'queue'}',
          title: '${playlist['title'] ?? '播放队列'}',
          kind: kind ?? PlaylistKind.queue,
          description: '${playlist['description'] ?? ''}',
          sourceId: '${playlist['sourceId'] ?? ''}',
          coverUrl: '${playlist['coverUrl'] ?? ''}',
          tracks: queue,
          trackCount: queue.length,
          loaded: true,
        );
      } else {
        _queueMeta = MusicPlaylist.queue(queue);
      }
      index = ((data['index'] as num?)?.toInt() ?? 0).clamp(
        0,
        queue.length - 1,
      );
      resolvedQuality = '';
      resolvedFormat = '';
      shuffle = data['shuffle'] == true;
      repeat =
          PlaybackRepeat.values
              .where((mode) => mode.name == data['repeat'])
              .firstOrNull ??
          PlaybackRepeat.all;
      final savedPosition = Duration(
        milliseconds: (data['positionMs'] as num?)?.toInt() ?? 0,
      );
      _notify();
      final track = current!;
      final path = track.path.startsWith('content://')
          ? await const AndroidLibraryBridge().materializeTrack(track.path)
          : track.path;
      await _player.open(Media(path), play: false);
      await _applyPlaybackRateTo(_player);
      _hasMedia = true;
      position = savedPosition;
      if (savedPosition > Duration.zero) {
        await _player.seek(savedPosition);
      }
      audioHandler?.setTrack(track);
      _notify();
    } catch (_) {
      // A revoked content URI or a corrupt snapshot should not block startup.
    }
  }
}
