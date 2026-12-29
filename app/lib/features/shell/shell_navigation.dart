import 'package:material_ui/material_ui.dart';

enum ShellScreen {
  library,
  discover,
  toolbox,
  assistant,
  rankings,
  collections,
  linkImport,
  lyrics,
  sources,
}

extension ShellScreenInfo on ShellScreen {
  String get label => switch (this) {
    ShellScreen.library => '曲库',
    ShellScreen.discover => '发现',
    ShellScreen.toolbox => '工具箱',
    ShellScreen.assistant => '栖律助手',
    ShellScreen.rankings => '榜单',
    ShellScreen.collections => '歌单与专辑',
    ShellScreen.linkImport => '链接导入',
    ShellScreen.lyrics => '同步歌词',
    ShellScreen.sources => '音源与账号',
  };

  bool get isPrimary =>
      this == ShellScreen.library ||
      this == ShellScreen.discover ||
      this == ShellScreen.toolbox ||
      this == ShellScreen.assistant;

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
    _ => null,
  };
}

class ShellScope extends InheritedWidget {
  const ShellScope({
    super.key,
    required this.current,
    required this.navigate,
    required this.back,
    required this.canGoBack,
    required super.child,
  });

  final ShellScreen current;
  final void Function(ShellScreen screen, {bool root}) navigate;
  final VoidCallback back;
  final bool canGoBack;

  static ShellScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ShellScope>();
    assert(scope != null, 'ShellScope is missing above this widget');
    return scope!;
  }

  @override
  bool updateShouldNotify(ShellScope oldWidget) =>
      current != oldWidget.current || canGoBack != oldWidget.canGoBack;
}
