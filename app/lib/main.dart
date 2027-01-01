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
  QilvAudioHandler? audioHandler;
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    audioHandler = await AudioService.init(
      builder: QilvAudioHandler.new,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'io.github.intersetwq.qilv.audio',
        androidNotificationChannelName: '栖律播放',
        androidNotificationChannelDescription: '显示正在播放的曲目与播放控制',
        androidNotificationIcon: 'drawable/ic_stat_qilv',
        notificationColor: Color(0xFF42B8A7),
        androidStopForegroundOnPause: false,
        artDownscaleWidth: 512,
        artDownscaleHeight: 512,
      ),
    );
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
  }
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    AppLifecycleListener(
      onExitRequested: () async {
        await stopDesktopCore();
        return AppExitResponse.exit;
      },
    );
  }
  runApp(QilvBootstrapApp(audioHandler: audioHandler));
}

class QilvBootstrapApp extends StatefulWidget {
  const QilvBootstrapApp({super.key, this.audioHandler});

  final QilvAudioHandler? audioHandler;

  @override
  State<QilvBootstrapApp> createState() => _QilvBootstrapAppState();
}

class _QilvBootstrapAppState extends State<QilvBootstrapApp> {
  BootstrapConfig? _config;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final config = await bootstrapApp();
      await widget.audioHandler?.configureArtwork(
        baseUrl: config.baseUrl,
        token: config.token,
      );
      if (!mounted) return;
      setState(() {
        _config = config;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const CoreSplashApp();
    final config = _config;
    if (_error != null || config == null) {
      return BootstrapErrorApp(
        message: _error ?? '本地核心未返回可用连接。',
        onRetry: _boot,
      );
    }
    return QilvApp(config: config, audioHandler: widget.audioHandler);
  }
}

class CoreSplashApp extends StatelessWidget {
  const CoreSplashApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '栖律 QILV',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      home: Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 82,
                height: 82,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Icon(
                  Icons.graphic_eq_rounded,
                  size: 38,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                '栖律',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              const Text('正在启动音乐核心…'),
              const SizedBox(height: 24),
              const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BootstrapErrorApp extends StatelessWidget {
  const BootstrapErrorApp({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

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
                    const Text('请确认应用有足够存储空间后重试。', textAlign: TextAlign.center),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('重试'),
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
