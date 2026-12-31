import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Returns true when keyboard input is currently routed to a text field so
/// single-key playback shortcuts do not steal typing.
bool isTextEditingFocused() {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return false;
  if (context.widget is EditableText) return true;
  return context.findAncestorWidgetOfExactType<EditableText>() != null;
}

/// Global desktop keyboard shortcuts for QILV:
/// - Space / media keys: play/pause, next, previous
/// - Ctrl/Cmd + 1..5: switch main sections
/// - Ctrl/Cmd + Left/Right: seek backward/forward by five seconds
class QilvKeyboardShortcuts extends StatelessWidget {
  const QilvKeyboardShortcuts({
    super.key,
    required this.child,
    this.onSelectTab,
    this.onPlayPause,
    this.onNext,
    this.onPrevious,
    this.onSeekBy,
  });

  final Widget child;
  final ValueChanged<int>? onSelectTab;
  final VoidCallback? onPlayPause;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;
  final ValueChanged<Duration>? onSeekBy;

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      canRequestFocus: true,
      onKeyEvent: _onKeyEvent,
      child: child,
    );
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    final control = keyboard.isControlPressed || keyboard.isMetaPressed;

    if (control && onSelectTab != null) {
      const tabs = <LogicalKeyboardKey>[
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.digit5,
      ];
      final index = tabs.indexOf(key);
      if (index >= 0) {
        onSelectTab!(index);
        return KeyEventResult.handled;
      }
    }

    final mediaKey =
        key == LogicalKeyboardKey.mediaPlayPause ||
        key == LogicalKeyboardKey.mediaPlay ||
        key == LogicalKeyboardKey.mediaTrackNext ||
        key == LogicalKeyboardKey.mediaTrackPrevious;
    if (mediaKey) {
      if (key == LogicalKeyboardKey.mediaTrackNext) {
        if (onNext == null) return KeyEventResult.ignored;
        onNext!();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.mediaTrackPrevious) {
        if (onPrevious == null) return KeyEventResult.ignored;
        onPrevious!();
        return KeyEventResult.handled;
      }
      if (onPlayPause == null) return KeyEventResult.ignored;
      onPlayPause!();
      return KeyEventResult.handled;
    }

    if (isTextEditingFocused()) return KeyEventResult.ignored;

    if (key == LogicalKeyboardKey.space && onPlayPause != null) {
      onPlayPause!();
      return KeyEventResult.handled;
    }
    if (control && onSeekBy != null) {
      if (key == LogicalKeyboardKey.arrowLeft) {
        onSeekBy!(const Duration(seconds: -5));
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowRight) {
        onSeekBy!(const Duration(seconds: 5));
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }
}
