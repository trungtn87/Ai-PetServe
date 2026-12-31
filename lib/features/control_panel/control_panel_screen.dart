import '../actions/action_settings.dart';
import '../pet_overlay/edge_settings.dart';
import '../pet_overlay/pet_menu_settings.dart';
import '../pet_overlay/wake_settings.dart';
import '../money.dart';
import '../shared_memory/controller.dart';
import '../shared_memory/screen.dart';
import '../z_memory/controller.dart';
import '../z_memory/screen.dart';
import '../z_def/drive_backup.dart';
import '../tasks/tasks_screen.dart';
import '../tasks/lunar.dart';
import '../app_routes.dart';
import 'app_log.dart';
import 'widgets/feature_grid.dart';
import 'widgets/log_section.dart';

import 'dart:async';

import '../alarm/data/alarm_platform.dart';
import '../alarm/presentation/alarm_list_screen.dart';
import '../remote_desktop/remote_desktop_screen.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

import '../../core/bridge/overlay_bridge.dart';
import '../../core/bridge/overlay_message.dart';
import '../../core/constants/overlay_constants.dart';
import '../../core/permissions/overlay_permission_service.dart';
import '../../core/storage/drive_hub_storage.dart';
import '../../core/storage/secure_key_storage.dart';
import '../../core/theme/app_theme.dart';
import '../ai_brain/ai_brain_provider.dart';
import '../ai_brain/ai_config.dart';
import '../drive_hub/drive_hub_service.dart';
import '../health/health_screen.dart';
import '../health/drive/health_drive.dart';
import '../memory/memory_repository.dart';
import '../music/local_music_screen.dart';
import '../memory/conversation_events.dart';
import '../pet_overlay/renderer/animated_pet_renderer.dart';
import '../pet_overlay/state/pet_state.dart';
import '../pet_overlay/widgets/mini_chat_panel.dart';
import 'widgets/ai_settings_card.dart';
import 'widgets/drive_hub_card.dart';
import 'widgets/google_drive_card.dart';
import 'widgets/drive_memory_card.dart';
import '../chat_log/chat_log_store.dart';
import '../chat_log/chat_log_sync.dart';
import '../remote_desktop/desk_jobs.dart';
import '../remote_desktop/remote_desktop_store.dart';

/// Main control panel for managing overlay, theme, AI brain, Drive Hub, and memory.
class ControlPanelScreen extends StatefulWidget {
  const ControlPanelScreen({
    super.key,
    required this.routes,
    required this.permissionService,
    required this.bridge,
    required this.keyStorage,
    required this.configStore,
    required this.driveHubStorage,
    required this.driveHubService,
    required this.aiBrain,
    required this.memoryRepository,
    this.chatLogSync,
    this.zMemory,
    this.sharedMemory,
    required this.themeMode,
    required this.onThemeModeChanged,
    this.appLog,
  });

  final AppRoutes routes;
  final OverlayPermissionService permissionService;
  final OverlayBridge bridge;
  final SecureKeyStorage keyStorage;
  final AiConfigStore configStore;
  final DriveHubStorage driveHubStorage;
  final DriveHubService driveHubService;
  final AiBrainProvider aiBrain;
  final ChatMemoryRepository memoryRepository;
  final ChatLogSync? chatLogSync;
  final ZMemory? zMemory;
  final SharedMemory? sharedMemory;
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode mode) onThemeModeChanged;

  /// Nhật ký lưu trên máy. Mặc định [AppLog.instance].
  final AppLog? appLog;

  @override
  State<ControlPanelScreen> createState() => ControlPanelScreenState();
}

class ControlPanelScreenState extends State<ControlPanelScreen>
    with WidgetsBindingObserver {
  static const List<({PetMood mood, String label, IconData icon})>
  _moodItems = <({PetMood mood, String label, IconData icon})>[
    (mood: PetMood.idle, label: 'idle', icon: Icons.pets_rounded),
    (
      mood: PetMood.happy,
      label: 'happy',
      icon: Icons.sentiment_very_satisfied_rounded,
    ),
    (mood: PetMood.sleeping, label: 'sleeping', icon: Icons.bedtime_rounded),
    (mood: PetMood.thinking, label: 'thinking', icon: Icons.psychology_rounded),
  ];

  int _selectedTab = 0;
  _SettingsSection? _section;
  bool _hasPermission = false;
  bool _isOverlayActive = false;
  bool _isTogglingOverlay = false;
  bool _isHidingOverlay = false;
  StreamSubscription<void>? _chatChanges;
  PetMood _currentMood = PetMood.idle;
  int _chatMessageCount = 0;
  AiConfig _aiConfig = const AiConfig();
  int _configRevision = 0;
  bool _isSyncingDrive = false;
  StreamSubscription<OverlayMessage>? _bridgeSubscription;

  Timer? _midnight;
  void _refreshDate() {
    _midnight?.cancel();
    final now = DateTime.now();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        if (mounted) setState(_refreshDate);
      },
    );
  }

  @override
  void initState() {
    super.initState();
    widget.routes.healthSignIn = () {
      if (mounted) _openSection(_SettingsSection.drive);
    };
    widget.zMemory?.foreground(true);
    widget.sharedMemory?.foreground(true);
    if (widget.zMemory != null) unawaited(ZDefDrive.shared.resume());
    unawaited(HealthDrive.shared.resume());
    _refreshDate();
    WidgetsBinding.instance.addObserver(this);
    _chatChanges = ConversationEvents.changes.listen(
      (_) => unawaited(_refreshChatCount()),
    );
    _bridgeSubscription = widget.bridge.messages.listen((message) {
      if (!mounted) return;
      setState(() {
        _applyIncoming(message);
      });
    });
    unawaited(_refreshStatus(reason: 'Khởi động'));
    unawaited(_refreshChatCount());
    unawaited(_initConfigAndAutoSync());
  }

  static String _formatSyncTime(int epochMs) {
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs).toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  Future<void> _initConfigAndAutoSync() async {
    try {
      final cached = await widget.configStore.load();
      if (mounted) {
        setState(() {
          _aiConfig = cached;
          _configRevision++;
        });
      }
      final configured = await widget.driveHubService.isConfigured();
      if (configured) {
        await _syncFromDrive(silent: true);
      }
    } catch (_) {}
  }

  Future<({bool ok, String message})> _syncFromDrive({
    required bool silent,
  }) async {
    if (mounted) {
      setState(() => _isSyncingDrive = true);
    }
    try {
      final scope = await widget.configStore.scope();
      final fetched = await widget.driveHubService.fetchConfig();
      if (!fetched.ok) {
        final err = fetched.error ?? fetched.message ?? 'lỗi kết nối';
        if (!silent) {
          _log('Đồng bộ Drive thất bại: $err');
        }
        return (ok: false, message: 'Đồng bộ thất bại: $err');
      }

      final merged = await widget.configStore.mergeAndSaveRemote(
        expectedScope: scope,
        primaryModel: fetched.primaryModel,
        fallbackModel: fetched.fallbackModel,
        systemPrompt: fetched.systemPrompt,
        quickChips: fetched.quickChips,
        memoryCore: fetched.memoryCore,
        rules: fetched.rules,
        rulesError: fetched.rulesError,
        rulesSupported: fetched.rulesSupported,
      );

      if (mounted) {
        setState(() {
          _aiConfig = merged;
          _configRevision++;
        });
      }

      await widget.bridge.send(
        OverlayMessage.now(
          type: OverlayMessageType.configUpdated,
          payload: <String, dynamic>{
            'source': 'driveSync',
            'lastSyncedAt': merged.lastSyncedAt,
          },
        ),
      );

      final timeStr = merged.lastSyncedAt != null
          ? _formatSyncTime(merged.lastSyncedAt!)
          : 'vừa xong';
      final rulesNote = fetched.rules != null
          ? ' • Bộ quy tắc: ${merged.rules.length} ký tự'
          : (fetched.rulesError != null ? ' • Chưa đọc được bộ quy tắc' : '');
      final summary = 'Đồng bộ thành công ($timeStr)$rulesNote';
      _log(summary);
      return (ok: true, message: summary);
    } catch (e) {
      if (!silent) {
        _log('Đồng bộ Drive lỗi: $e');
      }
      return (ok: false, message: 'Đồng bộ thất bại: $e');
    } finally {
      if (mounted) {
        setState(() => _isSyncingDrive = false);
      }
    }
  }

  /// Appends an entry to the Bridge Log from outside (e.g. AI error logger).
  void appendExternalLog(String line) {
    _log(line);
  }

  static PetMood? _moodFrom(Map<String, dynamic> payload) {
    final raw = payload['mood'];
    for (final mood in PetMood.values) {
      if (mood.name == raw) return mood;
    }
    return null;
  }

  static String _clock(DateTime t) {
    final l = t.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
  }

  AppLog get _appLog => widget.appLog ?? AppLog.instance;

  void _addLog(String line) => _appLog.add(line);

  void _applyIncoming(OverlayMessage message) {
    final mood = _moodFrom(message.payload);
    final time = _clock(message.timestamp);
    switch (message.type) {
      case OverlayMessageType.pong:
        final size = message.payload['size'];
        final dpr = message.payload['dpr'];
        final image = message.payload['image'];
        final extra = (size != null || image != null)
            ? ', size=${size ?? '?'}, dpr=${dpr ?? '?'}, img=${image ?? '?'}'
            : '';
        _addLog('[$time] pong từ Overlay (mood: ${mood?.name ?? '?'}$extra)');
      case OverlayMessageType.petTapped:
        _addLog('[$time] Pet được chạm (mood: ${mood?.name ?? '?'})');
      case OverlayMessageType.moodChanged:
        _addLog('[$time] Overlay đổi mood: ${mood?.name ?? '?'}');
      case OverlayMessageType.chatUpdated:
        final source = message.payload['source'] ?? 'unknown';
        _addLog('[$time] chatUpdated từ $source');
        unawaited(_refreshChatCount());
      case OverlayMessageType.custom:
        final event = message.payload['event'];
        if (event == 'overlayDiag') {
          _addLog(
            '[$time] diag: size=${message.payload['size']}, dpr=${message.payload['dpr']}, img=${message.payload['image']}',
          );
        } else if (event == 'aiError') {
          _addLog(
            '[$time] AI Lỗi [${message.payload['code']}]: ${message.payload['detail']}',
          );
        } else {
          _addLog('[$time] ${message.type.name}: ${message.payload}');
        }
      default:
        _addLog('[$time] ${message.type.name}: ${message.payload}');
    }
    if (mood != null) _currentMood = mood;
  }

  void _log(String line) {
    _addLog('[${_clock(DateTime.now())}] $line');
  }

  Future<void> _refreshChatCount() async {
    try {
      final count = await widget.memoryRepository.countMessages();
      if (mounted) {
        setState(() => _chatMessageCount = count);
      }
    } catch (_) {}
  }

  Future<void> _refreshStatus({String? reason}) async {
    try {
      final granted = await widget.permissionService.isGranted();
      final active = await FlutterOverlayWindow.isActive();
      if (!mounted) return;
      setState(() {
        _hasPermission = granted;
        _isOverlayActive = active;
        if (reason != null) {
          _addLog(
            '[${_clock(DateTime.now())}] $reason: quyền=$granted, isActive=$active',
          );
        }
      });
    } catch (e, st) {
      _log('LỖI refresh trạng thái: $e\n${_shortStack(st)}');
    }
  }

  static String _shortStack(StackTrace st) {
    return st.toString().split('\n').take(2).join('\n');
  }

  Future<void> _requestPermission() async {
    try {
      final granted = await widget.permissionService.request();
      if (!mounted) return;
      setState(() {
        _hasPermission = granted;
      });
      _log('Xin quyền overlay: granted=$granted');
    } catch (e, st) {
      _log('LỖI xin quyền: $e\n${_shortStack(st)}');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    widget.zMemory?.foreground(state == AppLifecycleState.resumed);
    widget.sharedMemory?.foreground(state == AppLifecycleState.resumed);
    HealthDrive.shared.foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) {
      if (widget.zMemory != null) unawaited(ZDefDrive.shared.resume());
      unawaited(HealthDrive.shared.resume());
      setState(_refreshDate);
      unawaited(_refreshStatus());
      unawaited(_refreshChatCount());
    }
  }

  Future<void> _toggleOverlay() async {
    if (_isTogglingOverlay) return;
    setState(() {
      _isTogglingOverlay = true;
      _isHidingOverlay = _isOverlayActive;
    });
    try {
      await _refreshStatus();
      if (!mounted) return;
      setState(() => _isHidingOverlay = _isOverlayActive);
      if (_isOverlayActive) {
        await _hideOverlay();
      } else {
        await _showOverlay();
      }
    } finally {
      await _refreshStatus();
      if (mounted) setState(() => _isTogglingOverlay = false);
    }
  }

  Future<void> _showOverlay() async {
    try {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final widthPx = (OverlayConstants.defaultWidth * dpr).round();
      final heightPx = (OverlayConstants.defaultHeight * dpr).round();

      _log('Bấm Hiện Pet (quyền=$_hasPermission)');
      if (!_hasPermission) {
        await _requestPermission();
        if (!_hasPermission) {
          _log('Chưa có quyền overlay, dừng.');
          return;
        }
      }

      if (await FlutterOverlayWindow.isActive()) {
        _log('Overlay đã chạy sẵn (isActive=true).');
      } else {
        await FlutterOverlayWindow.showOverlay(
          height: heightPx,
          width: widthPx,
          alignment: OverlayAlignment.center,
          enableDrag: true,
          flag: OverlayFlag.defaultFlag,
          overlayTitle: OverlayConstants.notificationTitle,
          overlayContent: OverlayConstants.notificationContent,
        );
        _log(
          'showOverlay(${widthPx}x${heightPx}px ~ ${OverlayConstants.defaultWidth}x${OverlayConstants.defaultHeight}dp, dpr=${dpr.toStringAsFixed(2)}, center)',
        );
      }
      if (mounted) setState(() => _currentMood = PetMood.idle);

      for (var i = 1; i <= 4; i++) {
        if (i > 1) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        await _refreshStatus(reason: 'Kiểm tra lần $i');
        if (_isOverlayActive) break;
      }
      if (_isOverlayActive) {
        await widget.bridge.send(
          OverlayMessage.now(
            type: OverlayMessageType.themeChanged,
            payload: <String, dynamic>{'themeMode': widget.themeMode.name},
          ),
        );
      }
      if (!_isOverlayActive) {
        _log(
          'CẢNH BÁO: Android chưa xác nhận overlay đang chạy (overlay có thể crash).',
        );
      }
    } catch (e, st) {
      _log('LỖI Hiện Pet: $e\n${_shortStack(st)}');
      await _refreshStatus(reason: 'Sau lỗi');
    }
  }

  Future<void> _hideOverlay() async {
    try {
      final result = await FlutterOverlayWindow.closeOverlay();
      _log('closeOverlay() trả về: $result');
    } catch (e, st) {
      _log('LỖI Ẩn Pet: $e\n${_shortStack(st)}');
    }
    await _refreshStatus(reason: 'Sau khi ẩn');
    for (
      var attempt = 0;
      mounted && _isOverlayActive && attempt < 4;
      attempt++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await _refreshStatus();
    }
  }

  Future<void> _setMood(PetMood mood) async {
    setState(() {
      _currentMood = mood;
    });

    await widget.bridge.send(
      OverlayMessage.now(
        type: OverlayMessageType.setPetState,
        payload: PetState(mood: mood).toJson(),
      ),
    );
  }

  Future<void> _sendPing() async {
    _addLog('[${_clock(DateTime.now())}] Đã gửi ping');
    await widget.bridge.send(OverlayMessage.now(type: OverlayMessageType.ping));
  }

  Future<void> _clearChatHistory() async {
    await ConversationEvents.clear(
      widget.memoryRepository,
      bridge: widget.bridge,
    );
    await _refreshChatCount();
    _log(
      'Đã làm mới cuộc trò chuyện. Tin cũ vẫn còn trong Lịch sử chat '
      '(Cài đặt → Google Drive và bộ nhớ).',
    );
  }

  Future<void> _onChatLogChanged(bool currentChatChanged) async {
    ConversationEvents.changed();
    try {
      await widget.bridge.send(
        OverlayMessage.now(
          type: OverlayMessageType.chatUpdated,
          payload: <String, dynamic>{'source': 'chatHistory'},
        ),
      );
    } catch (_) {}
    await _refreshChatCount();
    _log('Đã xóa một phiên trong Lịch sử chat.');
  }

  final _chatDraft = TextEditingController();

  void _openQuickChatSheet({bool mic = false}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(14, 24, 14, 14 + bottomInset),
          child: SizedBox(
            height: 430,
            child: MiniChatPanel(
              draftController: _chatDraft,
              bridge: widget.bridge,
              aiBrain: widget.aiBrain,
              memoryRepository: widget.memoryRepository,
              quickChips: _aiConfig.quickChips,
              startWithMic: mic,
              onClose: () => Navigator.of(sheetContext).pop(),
              deskJobsBuilder: () =>
                  DeskJobController(store: const SecureRemoteDesktopStore()),
              onChatUpdated: () {
                unawaited(_refreshChatCount());
                unawaited(
                  widget.bridge.send(
                    OverlayMessage.now(
                      type: OverlayMessageType.chatUpdated,
                      payload: <String, dynamic>{'source': 'controlPanel'},
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleThemeChanged(ThemeMode mode) async {
    await widget.onThemeModeChanged(mode);
    _log('Đổi giao diện sang: ${mode.name}');
  }

  @override
  void dispose() {
    widget.zMemory?.foreground(false);
    widget.routes.healthSignIn = null;
    _midnight?.cancel();
    _chatDraft.dispose();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_chatChanges?.cancel());
    unawaited(_bridgeSubscription?.cancel());
    super.dispose();
  }

  Future<void> _openMoneyFlow() async {
    if (!await openMoney() && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Không mở được MoneyFlow.')));
    }
  }

  void _push(Widget Function() page) {
    unawaited(
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => page())),
    );
  }

  ChatLogStore? get _chatLog => widget.memoryRepository is ChatLogStore
      ? widget.memoryRepository as ChatLogStore
      : null;

  List<HomeFeature> _features() {
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final mobile =
        android || (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);
    return <HomeFeature>[
      HomeFeature(
        id: 'chat',
        label: 'Chat',
        icon: Icons.forum_rounded,
        onTap: _openQuickChatSheet,
        onLongPress: () => _openQuickChatSheet(mic: true),
        longPressHint: 'nói với Z',
      ),
      HomeFeature(
        id: 'desk',
        label: 'Máy tính',
        icon: Icons.computer_rounded,
        onTap: () => _push(() => const RemoteDesktopScreen()),
      ),
      if (android)
        HomeFeature(
          id: 'money',
          label: 'MoneyFlow',
          icon: Icons.account_balance_wallet_outlined,
          onTap: () => unawaited(_openMoneyFlow()),
        ),
      if (mobile)
        HomeFeature(
          id: 'music',
          label: 'Nhạc',
          icon: Icons.library_music_outlined,
          onTap: () => _push(() => const LocalMusicScreen()),
        ),
      HomeFeature(
        id: 'alarm',
        label: 'Báo thức',
        icon: Icons.alarm_rounded,
        onTap: () =>
            _push(() => AlarmListScreen(platform: AlarmPlatform.instance)),
      ),
      HomeFeature(
        id: 'tasks',
        label: 'Việc',
        icon: Icons.checklist_rounded,
        onTap: () => _push(() => const TasksScreen()),
      ),
      HomeFeature(
        id: AppRoutes.zDef,
        label: 'Z def',
        icon: Icons.yard_outlined,
        onTap: widget.routes.openZDef,
      ),
      if (android)
        HomeFeature(
          id: HealthScreen.routeName,
          label: 'Sức khỏe',
          icon: Icons.monitor_heart_outlined,
          onTap: widget.routes.openHealth,
        ),
    ];
  }

  void _openSection(_SettingsSection? section) {
    setState(() {
      _selectedTab = 1;
      _section = section;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    final section = _section;
    final inSection = _selectedTab == 1 && section != null;

    return PopScope(
      canPop: _selectedTab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() {
          if (inSection) {
            _section = null;
          } else {
            _selectedTab = 0;
          }
        });
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: inSection ? 0 : PetServeSpace.lg,
          automaticallyImplyLeading: false,
          leading: inSection
              ? IconButton(
                  key: const Key('settings-back'),
                  tooltip: 'Quay lại Cài đặt',
                  onPressed: () => setState(() => _section = null),
                  icon: const Icon(Icons.arrow_back_rounded),
                )
              : null,
          title: inSection
              ? Text(section.label)
              : Row(
                  children: <Widget>[
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: tokens.accentSoft,
                        borderRadius: BorderRadius.circular(PetServeRadius.sm),
                        border: Border.all(
                          color: tokens.accent.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Icon(
                        Icons.pets_rounded,
                        size: 18,
                        color: tokens.accentText,
                      ),
                    ),
                    const SizedBox(width: PetServeSpace.md),
                    Flexible(
                      child: Text(
                        'PetServe Z',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
        ),
        body: SafeArea(
          child: IndexedStack(
            index: _selectedTab,
            children: <Widget>[
              _buildHomeTab(tokens),
              _buildSettingsTab(tokens),
            ],
          ),
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: tokens.border, width: 1)),
          ),
          child: NavigationBar(
            selectedIndex: _selectedTab,
            onDestinationSelected: (index) {
              setState(() {
                // Bấm lại Cài đặt khi đang ở trang con thì về danh sách.
                if (index == 1) _section = null;
                _selectedTab = index;
              });
            },
            destinations: const <NavigationDestination>[
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Trang chủ',
              ),
              NavigationDestination(
                icon: Icon(Icons.tune_outlined),
                selectedIcon: Icon(Icons.tune_rounded),
                label: 'Cài đặt',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(PetServeTokens tokens, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(
      4,
      PetServeSpace.lg,
      4,
      PetServeSpace.sm,
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: tokens.textSecondary,
      ),
    ),
  );

  Widget _buildHomeTab(PetServeTokens tokens) {
    final syncLabel = _isSyncingDrive
        ? 'Đang đồng bộ Drive...'
        : (_aiConfig.lastSyncedAt != null
              ? 'Đồng bộ Drive: ${_formatSyncTime(_aiConfig.lastSyncedAt!)}'
              : 'Chưa đồng bộ Drive');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(PetServeSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (!_hasPermission) ...<Widget>[
            Card(
              key: const Key('permission-warning'),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(PetServeRadius.lg),
                side: BorderSide(color: tokens.accent.withValues(alpha: 0.7)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: PetServeSpace.lg,
                  vertical: PetServeSpace.sm,
                ),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.gpp_maybe_rounded, color: tokens.accentText),
                    const SizedBox(width: PetServeSpace.md),
                    Expanded(
                      child: Text(
                        'Z cần quyền hiển thị trên ứng dụng khác để nổi.',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _requestPermission,
                      child: const Text('Cấp quyền'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: PetServeSpace.md),
          ],
          Card(
            child: Padding(
              padding: const EdgeInsets.all(PetServeSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 72,
                        height: 72,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: tokens.accentSoft,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: tokens.accent.withValues(alpha: 0.45),
                            width: 1.2,
                          ),
                        ),
                        child: RepaintBoundary(
                          child: AnimatedPetRenderer(
                            size: 62,
                            enableBreathing: false,
                          ).build(context, PetState(mood: _currentMood)),
                        ),
                      ),
                      const SizedBox(width: PetServeSpace.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Flexible(
                                  child: Text(
                                    'Trợ lý Z',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: tokens.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: PetServeSpace.sm),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _isOverlayActive
                                        ? tokens.successSoft
                                        : tokens.surfaceMuted,
                                    borderRadius: BorderRadius.circular(
                                      PetServeRadius.pill,
                                    ),
                                  ),
                                  child: Text(
                                    _isOverlayActive ? 'Đang nổi' : 'Đang ẩn',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: _isOverlayActive
                                          ? tokens.success
                                          : tokens.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: PetServeSpace.xs),
                            Text(
                              _aiConfig.primaryModel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: tokens.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              syncLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: PetServeSpace.sm),
                  Text(
                    homeDate(DateTime.now()),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: tokens.textSecondary,
                    ),
                  ),
                  const SizedBox(height: PetServeSpace.md),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: FilledButton.icon(
                          key: const Key('toggle_pet'),
                          onPressed: _isTogglingOverlay ? null : _toggleOverlay,
                          icon: Icon(
                            _isOverlayActive
                                ? Icons.visibility_off_outlined
                                : Icons.pets_rounded,
                            size: 18,
                          ),
                          label: Text(
                            _isTogglingOverlay
                                ? (_isHidingOverlay ? 'Đang ẩn…' : 'Đang hiện…')
                                : (_isOverlayActive ? 'Ẩn Z' : 'Hiện Z'),
                          ),
                        ),
                      ),
                      if (_isOverlayActive) ...<Widget>[
                        const SizedBox(width: PetServeSpace.sm),
                        OutlinedButton.icon(
                          key: const Key('reveal_pet'),
                          onPressed: PetEdge.reveal,
                          icon: const Icon(Icons.my_location_rounded, size: 18),
                          label: const Text('Gọi Z về'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          _sectionTitle(tokens, 'Chức năng'),
          FeatureGrid(features: _features()),
          _sectionTitle(tokens, 'Tổng quan'),
          ListTile(
            leading: const Icon(Icons.today_outlined),
            title: const Text('Hôm nay'),
            subtitle: const Text('Việc cần làm, ghi chú riêng và phân tích'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => AppRoutes.openDaily(context),
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: _MetricTile(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'Tin nhắn đã lưu',
                  value: '$_chatMessageCount',
                  onTap: _openQuickChatSheet,
                ),
              ),
              const SizedBox(width: PetServeSpace.md),
              Expanded(
                child: ListenableBuilder(
                  listenable: Listenable.merge([widget.sharedMemory]),
                  builder: (_, _) => _MetricTile(
                    icon: Icons.psychology_alt_outlined,
                    label: 'Điều Z nhớ',
                    value: '${widget.sharedMemory?.items.length ?? 0} điều',
                    onTap: _openSharedMemory,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsTab(PetServeTokens tokens) {
    final section = _section;
    if (section == null) {
      return ListView(
        padding: const EdgeInsets.all(PetServeSpace.lg),
        children: <Widget>[
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: <Widget>[
                for (final item in _SettingsSection.values) ...<Widget>[
                  if (item.index > 0) Divider(height: 1, color: tokens.border),
                  ListTile(
                    key: Key('settings-${item.name}'),
                    leading: Icon(item.icon, color: tokens.accentText),
                    title: Text(item.label),
                    subtitle: Text(item.subtitle),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => setState(() => _section = item),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }
    return SingleChildScrollView(
      key: Key('settings-page-${section.name}'),
      padding: const EdgeInsets.all(PetServeSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: switch (section) {
          _SettingsSection.pet => <Widget>[
            const EdgeSettings(),
            const PetMenuSettings(),
            const WakeSettings(),
            _moodCard(tokens),
          ],
          _SettingsSection.ai => <Widget>[_aiCard()],
          _SettingsSection.drive => _driveCards(),
          _SettingsSection.actions => <Widget>[
            ActionSettings(widget.memoryRepository),
          ],
          _SettingsSection.look => <Widget>[_themeCard(tokens)],
          _SettingsSection.advanced => <Widget>[
            LogSection(
              log: _appLog,
              onPing: _sendPing,
              statusLine:
                  'Quyền: ${_hasPermission ? 'đã cấp' : 'chưa cấp'} • Z: ${_isOverlayActive ? 'đang nổi' : 'đang ẩn'}',
            ),
          ],
        },
      ),
    );
  }

  Widget _moodCard(PetServeTokens tokens) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PetServeSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  'Biểu cảm của Z',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
                const Spacer(),
                Text(
                  _currentMood.name,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.accentText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: PetServeSpace.md),
            Wrap(
              spacing: PetServeSpace.sm,
              runSpacing: PetServeSpace.sm,
              children: <Widget>[
                for (final item in _moodItems)
                  _MoodChipButton(
                    label: item.label,
                    icon: item.icon,
                    selected: _currentMood == item.mood,
                    reduceMotion: reduceMotion,
                    onTap: () => unawaited(_setMood(item.mood)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _themeCard(PetServeTokens tokens) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PetServeSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Màu giao diện (app và Z nổi)',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: PetServeSpace.md),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemeMode>(
                segments: const <ButtonSegment<ThemeMode>>[
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.system,
                    label: Text('Tự động'),
                    icon: Icon(Icons.brightness_auto_rounded, size: 17),
                  ),
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.light,
                    label: Text('Sáng'),
                    icon: Icon(Icons.light_mode_outlined, size: 17),
                  ),
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.dark,
                    label: Text('Tối'),
                    icon: Icon(Icons.dark_mode_outlined, size: 17),
                  ),
                ],
                selected: <ThemeMode>{widget.themeMode},
                onSelectionChanged: (selection) {
                  if (selection.isNotEmpty) {
                    unawaited(_handleThemeChanged(selection.first));
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _aiCard() {
    return AiSettingsCard(
      keyStorage: widget.keyStorage,
      configStore: widget.configStore,
      aiBrain: widget.aiBrain,
      onOpenQuickChat: _openQuickChatSheet,
      onClearChatHistory: _clearChatHistory,
      onLog: _log,
      chatMessageCount: _chatMessageCount,
      configRevision: _configRevision,
      onConfigSaved: (updated) {
        setState(() => _aiConfig = updated);
        unawaited(
          widget.bridge.send(
            OverlayMessage.now(
              type: OverlayMessageType.configUpdated,
              payload: <String, dynamic>{
                'source': 'aiSettings',
                'quickChips': updated.quickChips,
              },
            ),
          ),
        );
      },
    );
  }

  void _openSharedMemory() {
    final memory = widget.sharedMemory;
    if (memory == null) {
      _openSection(_SettingsSection.drive);
      return;
    }
    unawaited(
      Navigator.of(context).push<void>(
        SharedMemoryScreen.route(memory, legacy: _aiConfig.memoryCore),
      ),
    );
  }

  Widget _memoryScreen(ZMemory memory) {
    final game = ZDefDrive.shared;
    final health = HealthDrive.shared;
    return MemoryScreen(
      memory: memory,
      otherGroups: Column(
        children: [
          ListenableBuilder(
            listenable: game,
            builder: (_, _) => ListTile(
              leading: const Icon(Icons.sports_esports_outlined),
              title: const Text('Z def'),
              subtitle: Text(game.status),
              onTap: widget.routes.openZDef,
            ),
          ),
          ListenableBuilder(
            listenable: health,
            builder: (_, _) => ListTile(
              leading: const Icon(Icons.directions_bike),
              title: const Text('Sức khỏe và đường đi'),
              subtitle: Text(
                health.lastError.isEmpty ? health.status : health.lastError,
              ),
              onTap: widget.routes.openHealth,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.account_balance_wallet_outlined),
            title: const Text('MoneyFlow'),
            subtitle: const Text('Kiểm tra lần lưu và các bản tài chính'),
            onTap: () async {
              if (!await openMoney('Kiểm tra dữ liệu tài chính') && mounted) {
                await _openMoneyFlow();
              }
            },
          ),
          DriveMemoryCard(
            config: _aiConfig,
            chatLog: _chatLog,
            sync: widget.chatLogSync,
            onChatChanged: _onChatLogChanged,
          ),
        ],
      ),
    );
  }

  List<Widget> _driveCards() {
    return <Widget>[
      if (widget.sharedMemory case final memory?) ...[
        ListenableBuilder(
          listenable: memory,
          builder: (_, _) => Card(
            child: ListTile(
              key: const Key('open-shared-memory'),
              leading: const Icon(Icons.psychology_alt_outlined),
              title: const Text('Điều Z nhớ'),
              subtitle: Text(
                '${memory.items.length} điều · ${memorySyncLine(memory)}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openSharedMemory,
            ),
          ),
        ),
        const SizedBox(height: PetServeSpace.md),
      ],
      if (widget.zMemory case final memory?) ...[
        ListenableBuilder(
          listenable: memory,
          builder: (_, _) => Card(
            child: ListTile(
              leading: const Icon(Icons.storage_rounded),
              title: const Text('Bộ nhớ của Z'),
              subtitle: Text(
                memory.paused
                    ? 'Đang tạm dừng'
                    : memory.notice ??
                          (memory.pending > 0
                              ? '${memory.pending} nhóm cần kiểm tra'
                              : 'Quản lý bản lưu và khôi phục'),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _push(() => _memoryScreen(memory)),
            ),
          ),
        ),
        const SizedBox(height: PetServeSpace.md),
      ],
      if (widget.driveHubService.google != null)
        GoogleDriveCard(
          backend: widget.driveHubService.google!,
          driveHubService: widget.driveHubService,
          onChanged: () async {
            unawaited(widget.zMemory?.sync(force: true));
            unawaited(widget.sharedMemory?.sync());
            unawaited(HealthDrive.shared.sync());
            // Đổi tài khoản thì đổi luôn bộ đệm cấu hình và việc.
            final config = await widget.configStore.load(reload: true);
            if (mounted) {
              setState(() {
                _aiConfig = config;
                _configRevision++;
              });
            }
            await widget.bridge.send(
              OverlayMessage.now(type: OverlayMessageType.configUpdated),
            );
            await _syncFromDrive(silent: true);
            unawaited(widget.chatLogSync?.syncNow());
          },
          onSyncNow: () => _syncFromDrive(silent: false),
          lastSyncedAt: _aiConfig.lastSyncedAt,
          isAutoSyncing: _isSyncingDrive,
          onLog: _log,
        )
      else
        DriveHubCard(
          storage: widget.driveHubStorage,
          driveHubService: widget.driveHubService,
          onConnectionChanged: (oldScope) async {
            await widget.configStore.forgetScope(oldScope);
            final config = await widget.configStore.load(reload: true);
            if (mounted) {
              setState(() {
                _aiConfig = config;
                _configRevision++;
              });
            }
            await widget.bridge.send(
              OverlayMessage.now(type: OverlayMessageType.configUpdated),
            );
          },
          onSyncFromDrive: () => _syncFromDrive(silent: false),
          lastSyncedAt: _aiConfig.lastSyncedAt,
          isAutoSyncing: _isSyncingDrive,
          onLog: _log,
        ),
      const SizedBox(height: PetServeSpace.lg),
      DriveMemoryCard(
        config: _aiConfig,
        chatLog: _chatLog,
        sync: widget.chatLogSync,
        onChatChanged: _onChatLogChanged,
      ),
    ];
  }
}

/// Các trang con trong Cài đặt.
enum _SettingsSection {
  pet('Z nổi', 'Mép màn hình, menu giữ Z, biểu cảm', Icons.pets_rounded),
  ai(
    'Trí tuệ AI',
    'Model, khóa API, Gemini và Claude',
    Icons.psychology_rounded,
  ),
  drive(
    'Google Drive và bộ nhớ',
    'Đăng nhập, đồng bộ, bộ nhớ chung',
    Icons.cloud_outlined,
  ),
  actions('Hành động', 'Những việc Z được làm', Icons.bolt_rounded),
  look('Giao diện', 'Sáng, tối hoặc theo máy', Icons.palette_outlined),
  advanced('Nâng cao', 'Nhật ký, kiểm tra kết nối Z', Icons.build_outlined);

  const _SettingsSection(this.label, this.subtitle, this.icon);

  final String label;
  final String subtitle;
  final IconData icon;
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(PetServeRadius.lg),
        child: Padding(
          padding: const EdgeInsets.all(PetServeSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(icon, size: 20, color: tokens.accentText),
              const SizedBox(height: PetServeSpace.sm),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: tokens.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoodChipButton extends StatelessWidget {
  const _MoodChipButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.reduceMotion,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: 'Biểu cảm $label',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(PetServeRadius.md),
          child: AnimatedContainer(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 160),
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? tokens.accentSoft : tokens.surfaceMuted,
              borderRadius: BorderRadius.circular(PetServeRadius.md),
              border: Border.all(
                color: selected ? tokens.accent : tokens.border,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  icon,
                  size: 16,
                  color: selected ? tokens.accentText : tokens.textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? tokens.accentText : tokens.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
