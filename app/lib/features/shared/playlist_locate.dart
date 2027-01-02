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
      return Selector<PlayerController, LocalTrack?>(
        selector: (_, player) => player.current,
        builder: (context, _, _) {
          final player = context.read<PlayerController>();
          return builder(context, matches(player));
        },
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
      target = await _scanForRow(id);
    }
    if (target == null || !target.mounted) return;
    await Scrollable.ensureVisible(
      target,
      alignment: .28,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  /// Scrolls through lazily built slivers until the row's key is attached.
  /// Scanning from the top avoids the old dead end of jumping to the bottom,
  /// where a row near the start is still not built.
  Future<BuildContext?> _scanForRow(Object id) async {
    final position = scroll.position;
    if (!position.hasContentDimensions) return null;
    final original = position.pixels;
    final step = (position.viewportDimension * .72).clamp(
      240.0,
      double.infinity,
    );
    var offset = 0.0;
    while (true) {
      final maxExtent = position.maxScrollExtent;
      final candidate = offset.clamp(0.0, maxExtent).toDouble();
      if ((position.pixels - candidate).abs() > 1) {
        scroll.jumpTo(candidate);
      }
      await WidgetsBinding.instance.endOfFrame;
      final target = _rowKeys[id]?.currentContext;
      if (target != null && target.mounted) return target;
      if (candidate >= maxExtent) {
        if ((position.pixels - original).abs() > 1) {
          scroll.jumpTo(original.clamp(0.0, position.maxScrollExtent));
          await WidgetsBinding.instance.endOfFrame;
        }
        return null;
      }
      offset += step;
    }
  }

  /// Locates a row in a lazily built list by first estimating its offset from
  /// fixed row extents, then fine-tuning with [Scrollable.ensureVisible].
  Future<void> locateInList(
    Object id, {
    required int index,
    required int itemCount,
    required double itemExtent,
    double leadingExtent = 0,
    double trailingExtent = 0,
    double separatorExtent = 0,
    double alignment = .28,
  }) async {
    var target = _rowKeys[id]?.currentContext;
    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(
        target,
        alignment: alignment,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    if (!scroll.hasClients ||
        itemCount <= 0 ||
        index < 0 ||
        index >= itemCount) {
      await locate(id);
      return;
    }
    final position = scroll.position;
    if (position.hasContentDimensions && position.hasViewportDimension) {
      final contentExtent =
          itemCount * itemExtent +
          (itemCount - 1) * separatorExtent +
          leadingExtent +
          trailingExtent;
      final topExtent =
          (position.maxScrollExtent +
                  position.viewportDimension -
                  contentExtent)
              .clamp(0.0, double.infinity);
      final targetTop =
          topExtent + leadingExtent + index * (itemExtent + separatorExtent);
      final offset = (targetTop - position.viewportDimension * alignment)
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble();
      scroll.jumpTo(offset);
      await WidgetsBinding.instance.endOfFrame;
      target = _rowKeys[id]?.currentContext;
    }
    if (target == null || !target.mounted) {
      await locate(id);
      return;
    }
    await Scrollable.ensureVisible(
      target,
      alignment: alignment,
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
      return Selector<PlayerController, LocalTrack?>(
        selector: (_, player) => player.current,
        builder: (context, _, _) {
          final player = context.read<PlayerController>();
          return buildButton(keyForCurrent(player));
        },
      );
    } catch (_) {
      return buildButton(null);
    }
  }
}
