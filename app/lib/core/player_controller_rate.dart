part of 'player_controller.dart';

extension _PlayerControllerRate on PlayerController {
  Future<void> _restorePlaybackRate() async {
    playbackRate = await loadPlaybackRate();
    _notify();
  }

  Future<void> _applyPlaybackRateTo(Player player) async {
    try {
      await player.setRate(playbackRate);
    } catch (_) {
      // Some platforms reject rate changes before media is attached.
    }
  }
}
