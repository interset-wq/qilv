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
import 'features/shared/qilv_logo.dart';
import 'theme/app_theme.dart';
import './core/user_error.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    AppLifecycleListener(
      onExitRequested: () async {
        await stopDesktopCore();
        return AppExitResponse.exit;
      },
    );
  }
  runApp(const QilvBootstrapApp());
}

/// Initializes the Android/iOS media session while the Flutter splash is shown
/// so the first frame is not blocked behind platform channel startup.
Future<QilvAudioHandler?> _initializeMobileAudio() async {
  if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return null;
  final audioHandler = await AudioService.init(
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
  return audioHandler;
}

class QilvBootstrapApp extends StatefulWidget {
  const QilvBootstrapApp({super.key});

  @override
  State<QilvBootstrapApp> createState() => _QilvBootstrapAppState();
}

class _QilvBootstrapAppState extends State<QilvBootstrapApp> {
  static const _minimumSplashDuration = Duration(milliseconds: 2100);

  BootstrapConfig? _config;
  QilvAudioHandler? _audioHandler;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    final splashStopwatch = Stopwatch()..start();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object?>([
        bootstrapApp(),
        _initializeMobileAudio(),
      ]);
      final config = results[0] as BootstrapConfig;
      final audioHandler = results[1] as QilvAudioHandler?;
      await audioHandler?.configureArtwork(
        baseUrl: config.baseUrl,
        token: config.token,
      );
      final remaining = _minimumSplashDuration - splashStopwatch.elapsed;
      if (remaining > Duration.zero) {
        await Future<void>.delayed(remaining);
      }
      if (!mounted) return;
      setState(() {
        _config = config;
        _audioHandler = audioHandler;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(error, fallback: '本地音乐核心启动失败，请重试。');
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
    return QilvApp(config: config, audioHandler: _audioHandler);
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
              const QilvAnimatedLogo(size: 82),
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
