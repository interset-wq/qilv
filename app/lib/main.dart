import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'app.dart';
import 'core/app_bootstrap.dart';
import 'core/audio_handler.dart';
import 'core/desktop_core.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  try {
    QilvAudioHandler? audioHandler;
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      audioHandler = await AudioService.init(
        builder: QilvAudioHandler.new,
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'io.github.intersetwq.qilv.audio',
          androidNotificationChannelName: '栖律播放',
          androidNotificationChannelDescription: '显示正在播放的曲目并提供播放控制',
          androidNotificationIcon: 'drawable/ic_stat_qilv',
          androidStopForegroundOnPause: false,
        ),
      );
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    }
    final config = await bootstrapApp();
    runApp(QilvApp(config: config, audioHandler: audioHandler));
    if (!kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      AppLifecycleListener(
        onExitRequested: () async {
          await stopDesktopCore();
          return AppExitResponse.exit;
        },
      );
    }
  } catch (error) {
    runApp(BootstrapErrorApp(message: '$error'));
  }
}

class BootstrapErrorApp extends StatelessWidget {
  const BootstrapErrorApp({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '栖律 QILV',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 42),
                    const SizedBox(height: 14),
                    Text(
                      '无法启动本地曲库核心',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      message,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      '请确认应用有足够存储空间后重新打开。',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
