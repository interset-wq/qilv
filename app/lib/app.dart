import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/api_client.dart';
import 'core/app_bootstrap.dart';
import 'core/assistant_controller.dart';
import 'core/audio_handler.dart';
import 'core/discovery_controller.dart';
import 'core/library_controller.dart';
import 'core/models.dart';
import 'core/online_controller.dart';
import 'core/player_controller.dart';
import 'core/settings_controller.dart';
import 'core/stats_recorder.dart';
import 'features/shell/app_shell.dart';
import 'theme/app_theme.dart';

class QilvApp extends StatelessWidget {
  const QilvApp({super.key, required this.config, this.audioHandler});

  final BootstrapConfig config;
  final QilvAudioHandler? audioHandler;

  @override
  Widget build(BuildContext context) {
    final api = ApiClient(baseUrl: config.baseUrl, token: config.token);
    return MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: api),
        ChangeNotifierProvider(create: (_) => SettingsController()..load()),
        ChangeNotifierProvider(create: (_) => LibraryController(api)..load()),
        ChangeNotifierProvider(
          create: (context) => OnlineController(api)
            ..onLibraryChanged = context.read<LibraryController>().refresh
            ..load(),
        ),
        ChangeNotifierProvider(
          create: (context) {
            final online = context.read<OnlineController>();
            return DiscoveryController(
              api,
              credentials: () => online.nonEmptyCredentials,
              sourcePriority: () => online.activeSourceIds,
            )..load();
          },
        ),
        ChangeNotifierProvider(create: (_) => AssistantController(api)..load()),
        ChangeNotifierProvider(
          create: (context) {
            final online = context.read<OnlineController>();
            final library = context.read<LibraryController>();
            return PlayerController(
              audioHandler: audioHandler,
              onPlayed: library.recordPlay,
              crossfadeEnabled: () =>
                  context.read<SettingsController>().crossfadeEnabled,
              previewAutoSwitchEnabled: () =>
                  context.read<SettingsController>().autoSwitchPreviewSource,
              remoteResolver: (track) async {
                final payload = track.remotePayload;
                if (payload == null) return const RemoteStream(url: '');
                final remote = RemoteTrack.fromJson(
                  Map<String, dynamic>.from(payload),
                  fallbackSource: track.remoteSource,
                );
                final stream = await online.resolveStream(
                  remote,
                  track.remoteQuality.isEmpty ? 'auto' : track.remoteQuality,
                );
                return RemoteStream(
                  url: stream.url,
                  quality: stream.quality,
                  format: stream.format,
                  headers: stream.headers,
                );
              },
              sourceSwitchResolver: (track, {required excludedSources}) =>
                  online.findAlternateSource(
                    track,
                    excludedSources: excludedSources,
                  ),
            )..initialize();
          },
        ),
        Provider<ListeningRecorder>(
          lazy: false,
          create: (context) =>
              ListeningRecorder(api, context.read<PlayerController>()),
          dispose: (_, recorder) => recorder.dispose(),
        ),
      ],
      child: Consumer<SettingsController>(
        builder: (context, settings, _) => MaterialApp(
          title: '栖律 QILV',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: settings.themeMode,
          home: const AppShell(),
        ),
      ),
    );
  }
}
