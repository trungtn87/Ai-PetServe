import 'features/remote_desktop/transfer_screen.dart';
import 'features/google_drive/money_backup_view.dart';

import 'dart:async';

import 'package:moneyflow/main.dart' as money;
import 'package:moneyflow/device.dart' show updateDeviceSurfaces;
import 'package:moneyflow/store.dart' show MoneyStore;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:audio_session/audio_session.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'features/music/music_commands.dart';
import 'features/remote_desktop/file_transfers.dart';
import 'features/remote_desktop/notices_screen.dart';

import 'package:material_ui/material_ui.dart';

import 'core/bridge/overlay_bridge.dart';
import 'core/bridge/overlay_message.dart';
import 'core/permissions/overlay_permission_service.dart';
import 'core/storage/drive_hub_storage.dart';
import 'core/storage/connection_storage.dart';
import 'core/storage/secure_key_storage.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_store.dart';
import 'features/ai_brain/ai_brain_provider.dart';
import 'features/alarm/data/alarm_platform.dart';
import 'features/alarm/data/alarm_storage.dart';
import 'features/alarm/data/briefing_repository.dart';
import 'features/alarm/data/vocab_repository.dart';
import 'features/alarm/domain/alarm_state.dart';
import 'features/alarm/domain/z_vocab_grader.dart';
import 'features/alarm/presentation/alarm_host.dart';
import 'features/ai_brain/ai_config.dart';
import 'features/ai_brain/claude_fallback_store.dart';
import 'features/ai_brain/gemini_ai_brain_provider.dart';
import 'features/ai_brain/model_catalog.dart';
import 'features/control_panel/control_panel_screen.dart';
import 'features/drive_hub/drive_hub_service.dart';
import 'features/app_routes.dart';
import 'features/personal_memory/private_note_host.dart';
import 'features/share_capture/memory_share_host.dart';
import 'features/health/health_screen.dart';
import 'features/google_drive/google_drive_backend.dart';
import 'features/memory/memory_repository.dart';
import 'features/memory/sqlite_memory_repository.dart';
import 'features/pet_overlay/overlay_entry.dart';
import 'features/pet_overlay/wake_voice.dart';
import 'features/remote_desktop/watch_monitor.dart';
import 'features/chat_log/app_secrets.dart';
import 'features/chat_log/chat_log_store.dart';
import 'features/chat_log/chat_log_sync.dart';
import 'features/tasks/tasks_screen.dart';

@pragma('vm:entry-point')
Future<void> moneyReminderMain({MoneyStore? ledger, DateTime? instant}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = ledger ?? MoneyStore.onDevice();
  var retry = false;
  try {
    await updateDeviceSurfaces(store, instant: instant);
  } catch (_) {
    retry = true;
  } finally {
    try {
      if (ledger == null) await store.close();
    } finally {
      await const MethodChannel('petserve/money-reminder-job')
          .invokeMethod<void>('done', retry);
    }
  }
}

@pragma('vm:entry-point')
Future<void> moneyBackupMain() => runBackupJob();

@pragma('vm:entry-point')
Future<void> moneyMain() => money.launch(zBuilder: (command, store) => ZBackupView(command, store), advice: (trend) async {
  final provider = GeminiAiBrainProvider(
    apiKeyLoader: const FlutterSecureKeyStorage().readApiKey,
    claudeKeyLoader: const FlutterClaudeKeyStorage().readClaudeKey,
    claudeStore: const ClaudeFallbackStore(),
    modelNameCheck: ModelCatalog.accepts,
    configLoader: () async {
      final models = await const AiConfigStore(
        connection: PetServeConnectionStorage(),
      ).load(reload: true);
      return AiConfig(
        primaryModel: models.primaryModel,
        fallbackModel: models.fallbackModel,
        systemPrompt: 'Trả lời bằng tiếng Việt với hai gợi ý tiết kiệm ngắn. Không yêu cầu dữ liệu cá nhân.',
      );
    },
  );
  try {
    final reply = await provider.generateReply(prompt: '${trend.label}. Gợi ý tiết kiệm.');
    if (reply.isError) throw StateError('Gemini');
    return reply.text;
  } finally {
    provider.dispose();
  }
});

@pragma('vm:entry-point')
void overlayMain() {
  runPetOverlay();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS)) {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.trungtn87.petserve.music',
      androidNotificationChannelName: 'Nhạc trên máy',
      androidNotificationOngoing: true,
    );
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    registerMusicCommands();
    if (defaultTargetPlatform == TargetPlatform.android) {
      unawaited(DeskTransfers.instance.start());
    }
  }
  final bridge = FlutterOverlayBridge();
  const permissionService = FlutterOverlayPermissionService();

  runApp(PetserveApp(bridge: bridge, permissionService: permissionService));
  unawaited(WatchMonitor.instance.startIfMain());
}

class PetserveApp extends StatefulWidget {
  const PetserveApp({
    super.key,
    required this.bridge,
    required this.permissionService,
    this.keyStorage,
    this.configStore,
    this.driveHubStorage,
    this.driveHubService,
    this.themeModeStore,
    this.memoryRepository,
    this.aiBrain,
  });

  final OverlayBridge bridge;
  final OverlayPermissionService permissionService;
  final SecureKeyStorage? keyStorage;
  final AiConfigStore? configStore;
  final DriveHubStorage? driveHubStorage;
  final DriveHubService? driveHubService;
  final ThemeModeStore? themeModeStore;
  final ChatMemoryRepository? memoryRepository;
  final AiBrainProvider? aiBrain;

  @override
  State<PetserveApp> createState() => _PetserveAppState();
}

class _PetserveAppState extends State<PetserveApp> {
  late final SecureKeyStorage _keyStorage =
      widget.keyStorage ?? const FlutterSecureKeyStorage();
  late final AiConfigStore _configStore =
      widget.configStore ?? AiConfigStore(connection: _driveHubStorage);
  late final DriveHubStorage _driveHubStorage =
      widget.driveHubStorage ?? const PetServeConnectionStorage();
  late final ThemeModeStore _themeModeStore =
      widget.themeModeStore ?? const ThemeModeStore();
  late final ChatMemoryRepository _memoryRepository =
      widget.memoryRepository ?? SqliteMemoryRepository.onDevice();

  final GlobalKey<ControlPanelScreenState> _panelKey =
      GlobalKey<ControlPanelScreenState>();
  final _routes = AppRoutes();
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final _privateShares = MemoryShareHost(_navigatorKey);
  late final _wake = WakeVoice(_memoryRepository);
  late final _privateNotes = PrivateNoteHost(_navigatorKey);
  final _alarmStorage = AlarmStorage();
  late final AlarmSessionController _alarmController;
  late final BriefingRepository _briefing;
  late final DriveHubService _driveHubService;
  late final AiBrainProvider _aiBrain;
  late final bool _ownsDriveHubService;
  late final bool _ownsAiBrain;
  late final bool _ownsMemoryRepo;
  ChatLogSync? _chatLogSync;

  ThemeMode _themeMode = ThemeMode.system;
  static const _tasksRoute = MethodChannel('petserve/tasks-route');

  Future<void> _openTasksFromNotification() async {
    try {
      final route = await AlarmPlatform.instance.invoke<String>(
        'takeTasksRoute',
      );
      final nav = _navigatorKey.currentState;
      if (!mounted || route == null || nav == null) return;
      if (route == AppRoutes.zDef) {
        unawaited(_routes.openZDef());
        return;
      }
      if (route == 'countdown') {
        _routes.openCountdown();
        return;
      }
      if (route == HealthScreen.routeName) {
        _routes.openHealth();
        return;
      }
      unawaited(
        nav.push<void>(
          MaterialPageRoute(
            settings: RouteSettings(name: route),
            builder: (_) => switch (route) {
              'transfers' => const TransferScreen(),
              'notices' => const NoticesScreen(),
              _ => TasksScreen(missed: route == 'missed'),
            },
          ),
        ),
      );
    } on MissingPluginException {
      // The notification intent is only supplied by Android.
    }
  }

  @override
  void initState() {
    super.initState();
    _privateShares.attach();
    _privateNotes.attach();
    _ownsDriveHubService = widget.driveHubService == null;
    _ownsAiBrain = widget.aiBrain == null;
    _ownsMemoryRepo = widget.memoryRepository == null;
    _driveHubService =
        widget.driveHubService ??
        DriveHubService.withStorage(
          storage: _driveHubStorage,
          google: GoogleDriveBackend.forDevice(),
          onTaskAdded: (title, ai, id, scope) =>
              _briefing.rememberTask(title, ai, id: id, scope: scope),
        );
    _alarmController = AlarmSessionController(
      platform: AlarmPlatform.instance,
      vocabulary: VocabRepository(_alarmStorage),
      grader: ZVocabGrader(keyStorage: _keyStorage),
    );
    _briefing = BriefingRepository(_alarmStorage, _driveHubService);
    _aiBrain =
        widget.aiBrain ??
        GeminiAiBrainProvider.withStores(
          keyStorage: _keyStorage,
          configStore: _configStore,
          reloadConfig: true,
          driveHubService: _driveHubService,
          onErrorLog: (code, detail) {
            _panelKey.currentState?.appendExternalLog('AI [$code]: $detail');
          },
        );
    final repo = _memoryRepository;
    if (repo is ChatLogStore && widget.driveHubService == null) {
      _chatLogSync = ChatLogSync(
        store: repo as ChatLogStore,
        hub: _driveHubService,
        secrets: loadAppSecrets,
      )..start();
    }
    unawaited(_loadThemeMode());
    if (AlarmPlatform.instance.supported) {
      _wake.attach();
      _tasksRoute.setMethodCallHandler(
        (_) async => _openTasksFromNotification(),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openTasksFromNotification());
      });
    }
  }

  Future<void> _loadThemeMode() async {
    try {
      final mode = await _themeModeStore.load();
      if (mounted) {
        setState(() => _themeMode = mode);
      }
    } catch (_) {}
  }

  Future<void> _onThemeModeChanged(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    await _themeModeStore.save(mode);
    await widget.bridge.send(
      OverlayMessage.now(
        type: OverlayMessageType.themeChanged,
        payload: <String, dynamic>{'themeMode': mode.name},
      ),
    );
  }

  @override
  void dispose() {
    _privateShares.dispose();
    _privateNotes.dispose();
    unregisterMusicCommands();
    if (AlarmPlatform.instance.supported) {
      _wake.dispose();
      _tasksRoute.setMethodCallHandler(null);
    }
    _alarmController.dispose();
    _chatLogSync?.dispose();
    unawaited(_alarmStorage.close());
    if (_ownsAiBrain && _aiBrain is GeminiAiBrainProvider) {
      _aiBrain.dispose();
    }
    if (_ownsDriveHubService) {
      _driveHubService.dispose();
    }
    if (_ownsMemoryRepo && _memoryRepository is SqliteMemoryRepository) {
      unawaited(_memoryRepository.close());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      navigatorObservers: [_routes],
      builder: (context, child) => AlarmHost(
        navigatorKey: _navigatorKey,
        controller: _alarmController,
        briefing: _briefing,
        child: child ?? const SizedBox.shrink(),
      ),
      title: 'PetServe',
      themeMode: _themeMode,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: ControlPanelScreen(
        key: _panelKey,
        routes: _routes,
        permissionService: widget.permissionService,
        bridge: widget.bridge,
        keyStorage: _keyStorage,
        configStore: _configStore,
        driveHubStorage: _driveHubStorage,
        driveHubService: _driveHubService,
        aiBrain: _aiBrain,
        memoryRepository: _memoryRepository,
        chatLogSync: _chatLogSync,
        themeMode: _themeMode,
        onThemeModeChanged: _onThemeModeChanged,
      ),
    );
  }
}

@pragma('vm:entry-point')
Future<void> transferMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DeskTransfers.instance.run();
}
