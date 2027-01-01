import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/playback_source.dart';
import '../../core/player_controller.dart';

/// Rebuilds [builder] only when [matches] changes for the active track.
class CurrentTrackMatcher extends StatelessWidget {
  const CurrentTrackMatcher({
    super.key,
    required this.matches,
    required this.builder,
  });

  final bool Function(PlayerController player) matches;
  final Widget Function(BuildContext context, bool matched) builder;

  @override
  Widget build(BuildContext context) {
    try {
      context.read<PlayerController>();
      return Selector<PlayerController, bool>(
        selector: (_, player) => matches(player),
        builder: (context, matched, _) => builder(context, matched),
      );
    } catch (_) {
      return builder(context, false);
    }
  }
}

/// Owns a list scroll controller and stable row keys for locate actions.
class PlaylistRowLocator {
  final ScrollController scroll = ScrollController();
  final Map<Object, GlobalKey> _rowKeys = {};

  GlobalKey keyFor(Object id) => _rowKeys.putIfAbsent(id, () => GlobalKey());

  Future<void> locate(Object id) async {
    var target = _rowKeys[id]?.currentContext;
    if (target == null && scroll.hasClients) {
      final position = scroll.position;
      if (position.hasContentDimensions && position.maxScrollExtent > 0) {
        scroll.jumpTo(position.maxScrollExtent);
        await WidgetsBinding.instance.endOfFrame;
        target = _rowKeys[id]?.currentContext;
      }
    }
    if (target == null || !target.mounted) return;
    await Scrollable.ensureVisible(
      target,
      alignment: .28,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void dispose() {
    scroll.dispose();
  }
}

/// Returns the stable row key of the currently playing local track in [tracks],
/// or null when the active track is not part of the visible list.
Object? localTrackLocateKey(PlayerController player, List<LocalTrack> tracks) {
  final current = player.current;
  if (current == null) return null;
  for (final track in tracks) {
    if (samePlaybackTrack(current, track)) return track.path;
  }
  return null;
}

/// Floating crosshair button that scrolls a track list to the playing track.
class PlaylistLocateButton extends StatelessWidget {
  const PlaylistLocateButton({
    super.key,
    required this.keyForCurrent,
    required this.onLocate,
  });

  final Object? Function(PlayerController player) keyForCurrent;
  final ValueChanged<Object> onLocate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget buildButton(Object? key) {
      final enabled = key != null;
      return FloatingActionButton.small(
        heroTag: null,
        tooltip: enabled ? '定位当前播放' : '当前播放不在本页',
        onPressed: enabled ? () => onLocate(key) : null,
        backgroundColor: enabled
            ? theme.colorScheme.primary
            : theme.colorScheme.surfaceContainerHighest,
        foregroundColor: enabled
            ? theme.colorScheme.onPrimary
            : theme.colorScheme.onSurfaceVariant.withValues(alpha: .45),
        elevation: enabled ? 2 : 0,
        shape: const CircleBorder(),
        child: const Icon(Icons.center_focus_strong_rounded, size: 22),
      );
    }

    try {
      context.read<PlayerController>();
      return Selector<PlayerController, Object?>(
        selector: (_, player) => keyForCurrent(player),
        builder: (context, key, _) => buildButton(key),
      );
    } catch (_) {
      return buildButton(null);
    }
  }
}
