import 'dart:async';

import '../alarm/data/alarm_storage.dart';
import '../alarm/data/briefing_repository.dart';

import 'package:material_ui/material_ui.dart';

import '../../core/bridge/overlay_bridge.dart';
import '../../core/bridge/overlay_message.dart';
import '../../core/storage/connection_storage.dart';
import '../../core/storage/secure_key_storage.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_mode_store.dart';
import '../ai_brain/ai_config.dart';
import '../ai_brain/ai_routes.dart';
import '../ai_brain/gemini_ai_brain_provider.dart';
import '../drive_hub/drive_hub_service.dart';
import '../google_drive/google_drive_backend.dart';
import '../memory/sqlite_memory_repository.dart';
import '../remote_desktop/desk_chat.dart';
import '../remote_desktop/remote_desktop_store.dart';
import 'pet_overlay_view.dart';
import '../chat_log/app_secrets.dart';
import '../chat_log/chat_log_sync.dart';

OverlayBridge? _bridge;

/// Boots the floating Pet UI inside the Android overlay isolate.
void runPetOverlay() {
  runZonedGuarded<void>(_boot, _reportError);
}

void _reportError(Object error, StackTrace? stack) {
  final bridge = _bridge;
  if (bridge == null) return;
  unawaited(
    bridge
        .send(
          OverlayMessage.now(
            type: OverlayMessageType.custom,
            payload: <String, dynamic>{
              'event': 'overlayError',
              'error': error.toString(),
              'stack': stack?.toString().split('\n').first ?? '',
            },
          ),
        )
        .catchError((Object _) {}),
  );
}

void _boot() {
  WidgetsFlutterBinding.ensureInitialized();
  final bridge = FlutterOverlayBridge();
  _bridge = bridge;

  FlutterError.onError = (details) {
    FlutterError.dumpErrorToConsole(details);
    _reportError(details.exception, details.stack);
  };

  // Show render errors directly inside the overlay window.
  ErrorWidget.builder = (details) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        color: const Color(0xFFB71C1C),
        padding: const EdgeInsets.all(6),
        child: Text(
          'LỖI: ${details.exceptionAsString()}',
          maxLines: 8,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  };

  runApp(_PetOverlayApp(bridge: bridge));
}

class _PetOverlayApp extends StatefulWidget {
  const _PetOverlayApp({required this.bridge});

  final OverlayBridge bridge;

  @override
  State<_PetOverlayApp> createState() => _PetOverlayAppState();
}

class _PetOverlayAppState extends State<_PetOverlayApp> {
  final _alarmStorage = AlarmStorage();
  late final _briefing = BriefingRepository(_alarmStorage, _driveHubService);
  final ThemeModeStore _themeModeStore = const ThemeModeStore();
  late final SqliteMemoryRepository _memoryRepository =
      SqliteMemoryRepository.onDevice();
  late final DriveHubService _driveHubService = DriveHubService.withStorage(
    storage: const PetServeConnectionStorage(),
    google: GoogleDriveBackend.forDevice(),
    onTaskAdded: (title, ai, id, scope) =>
        _briefing.rememberTask(title, ai, id: id, scope: scope),
  );
  late final AiRouter _aiBrain = AiRouter(
    phone: GeminiAiBrainProvider.withStores(
      keyStorage: const FlutterSecureKeyStorage(),
      configStore: const AiConfigStore(connection: PetServeConnectionStorage()),
      driveHubService: _driveHubService,
      reloadConfig: true,
      textOnly: true,
      onErrorLog: _sendAiErrorLog,
    ),
    desk: DeskChat(store: const SecureRemoteDesktopStore()),
  );
  late final ChatLogSync _chatLogSync = ChatLogSync(
    store: _memoryRepository,
    hub: _driveHubService,
    secrets: loadAppSecrets,
  );

  ThemeMode _themeMode = ThemeMode.system;
  StreamSubscription<OverlayMessage>? _subscription;

  @override
  void initState() {
    super.initState();
    _chatLogSync.start();
    unawaited(_loadInitialTheme());
    _subscription = widget.bridge.messages.listen(_onMessage);
  }

  Future<void> _loadInitialTheme() async {
    try {
      final mode = await _themeModeStore.load(reload: true);
      if (mounted) {
        setState(() => _themeMode = mode);
      }
    } catch (_) {}
  }

  void _onMessage(OverlayMessage message) {
    if (message.type == OverlayMessageType.themeChanged) {
      final raw = message.payload['themeMode'] as String?;
      if (mounted) {
        setState(() => _themeMode = ThemeModeStore.parse(raw));
      }
    }
  }

  void _sendAiErrorLog(String code, String detail) {
    unawaited(
      widget.bridge
          .send(
            OverlayMessage.now(
              type: OverlayMessageType.custom,
              payload: <String, dynamic>{
                'event': 'aiError',
                'code': code,
                'detail': detail,
              },
            ),
          )
          .catchError((Object _) {}),
    );
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    _chatLogSync.dispose();
    _aiBrain.dispose();
    _driveHubService.dispose();
    unawaited(_alarmStorage.close());
    unawaited(_memoryRepository.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      color: Colors.transparent,
      themeMode: _themeMode,
      theme: AppTheme.overlayLight(),
      darkTheme: AppTheme.overlayDark(),
      home: Material(
        type: MaterialType.transparency,
        child: PetOverlayView(
          bridge: widget.bridge,
          aiBrain: _aiBrain,
          memoryRepository: _memoryRepository,
        ),
      ),
    );
  }
}
