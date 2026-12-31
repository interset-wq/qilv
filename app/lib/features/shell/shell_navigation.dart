import 'package:material_ui/material_ui.dart';

enum ShellScreen {
  library,
  discover,
  toolbox,
  assistant,
  rankings,
  collections,
  lyrics,
  sources,
  settings,
}

extension ShellScreenInfo on ShellScreen {
  String get label => switch (this) {
    ShellScreen.library => '曲库',
    ShellScreen.discover => '发现',
    ShellScreen.toolbox => '工具箱',
    ShellScreen.assistant => '栖律助手',
    ShellScreen.rankings => '榜单',
    ShellScreen.collections => '歌单与专辑',
    ShellScreen.lyrics => '同步歌词',
    ShellScreen.sources => '音源与账号',
    ShellScreen.settings => '设置',
  };

  bool get isPrimary =>
      this == ShellScreen.library ||
      this == ShellScreen.discover ||
      this == ShellScreen.toolbox ||
      this == ShellScreen.assistant ||
      this == ShellScreen.settings;

  bool get isOnlineContext =>
      this == ShellScreen.discover ||
      this == ShellScreen.rankings ||
      this == ShellScreen.collections ||
      this == ShellScreen.sources;

  bool get isSecondary => !isPrimary && !isOnlineContext;

  int? get primaryIndex => switch (this) {
    ShellScreen.library => 0,
    ShellScreen.discover => 1,
    ShellScreen.toolbox => 2,
    ShellScreen.assistant => 3,
    ShellScreen.settings => 4,
    _ => null,
  };
}

/// Top-level sections shown in the mobile Library tab bar.
enum LibrarySection { songs, playlists, recent, favorites }

extension LibrarySectionInfo on LibrarySection {
  String get label => switch (this) {
    LibrarySection.songs => '歌曲',
    LibrarySection.playlists => '歌单',
    LibrarySection.recent => '最近',
    LibrarySection.favorites => '收藏',
  };
}

class ShellScope extends InheritedWidget {
  const ShellScope({
    super.key,
    required this.current,
    required this.navigate,
    required this.back,
    required this.canGoBack,
    required this.librarySection,
    required this.selectLibrarySection,
    required super.child,
  });

  final ShellScreen current;
  final void Function(ShellScreen screen, {bool root}) navigate;
  final VoidCallback back;
  final bool canGoBack;
  final LibrarySection librarySection;
  final ValueChanged<LibrarySection> selectLibrarySection;

  static ShellScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ShellScope>();
    assert(scope != null, 'ShellScope is missing above this widget');
    return scope!;
  }

  @override
  bool updateShouldNotify(ShellScope oldWidget) =>
      current != oldWidget.current ||
      canGoBack != oldWidget.canGoBack ||
      librarySection != oldWidget.librarySection;
}
