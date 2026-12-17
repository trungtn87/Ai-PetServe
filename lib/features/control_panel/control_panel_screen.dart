import '../actions/action_settings.dart';
import '../pet_overlay/edge_settings.dart';
import '../pet_overlay/pet_menu_settings.dart';
import '../money.dart';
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
import '../memory/memory_repository.dart';
import '../music/local_music_screen.dart';
import '../remote_desktop/transfer_screen.dart';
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
    required this.permissionService,
    required this.bridge,
    required this.keyStorage,
    required this.configStore,
    required this.driveHubStorage,
    required this.driveHubService,
    required this.aiBrain,
    required this.memoryRepository,
    this.chatLogSync,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  final OverlayPermissionService permissionService;
  final OverlayBridge bridge;
  final SecureKeyStorage keyStorage;
  final AiConfigStore configStore;
  final DriveHubStorage driveHubStorage;
  final DriveHubService driveHubService;
  final AiBrainProvider aiBrain;
  final ChatMemoryRepository memoryRepository;
  final ChatLogSync? chatLogSync;
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode mode) onThemeModeChanged;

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
  final List<String> _bridgeLog = <String>['Chưa có tín hiệu từ Overlay'];
  StreamSubscription<OverlayMessage>? _bridgeSubscription;

  @override
  void initState() {
    super.initState();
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
      final memChars = merged.memoryCore.length;
      final rulesNote = fetched.rules != null
          ? ' • Bộ quy tắc: ${merged.rules.length} ký tự'
          : (fetched.rulesError != null ? ' • Chưa đọc được bộ quy tắc' : '');
      final summary =
          'Đồng bộ thành công ($timeStr) • Bộ nhớ chung: $memChars ký tự$rulesNote';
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

  void _addLog(String line) {
    if (_bridgeLog.length == 1 && _bridgeLog.first.startsWith('Chưa')) {
      _bridgeLog.clear();
    }
    _bridgeLog.insert(0, line);
    if (_bridgeLog.length > 20) _bridgeLog.removeLast();
  }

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
    if (!mounted) return;
    setState(() => _addLog('[${_clock(DateTime.now())}] $line'));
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
    if (state == AppLifecycleState.resumed) {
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
    setState(() => _addLog('[${_clock(DateTime.now())}] Đã gửi ping'));
    await widget.bridge.send(OverlayMessage.now(type: OverlayMessageType.ping));
  }

  Future<void> _clearChatHistory() async {
    await ConversationEvents.clear(
      widget.memoryRepository,
      bridge: widget.bridge,
    );
    await _refreshChatCount();
    _log('Đã làm mới cuộc trò chuyện. Tin cũ vẫn còn trong Lịch sử chat.');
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

  void _openQuickChatSheet() {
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
    _chatDraft.dispose();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_chatChanges?.cancel());
    unawaited(_bridgeSubscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: PetServeSpace.lg,
        title: Row(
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
            const Flexible(
              child: Text(
                'PetServe • Z',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: PetServeSpace.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: tokens.surfaceMuted,
                borderRadius: BorderRadius.circular(PetServeRadius.pill),
                border: Border.all(color: tokens.border),
              ),
              child: Text(
                'Mốc 5',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: tokens.textSecondary,
                ),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'Báo thức với Z',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    AlarmListScreen(platform: AlarmPlatform.instance),
              ),
            ),
            icon: const Icon(Icons.alarm_rounded),
          ),
          IconButton(
            tooltip: 'Máy tính',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const RemoteDesktopScreen(),
              ),
            ),
            icon: const Icon(Icons.computer_rounded),
          ),
          IconButton(
            tooltip: 'Chat nhanh trong App',
            onPressed: _openQuickChatSheet,
            icon: const Icon(Icons.forum_rounded),
          ),
          const SizedBox(width: PetServeSpace.xs),
        ],
      ),
      body: SafeArea(
        child: IndexedStack(
          index: _selectedTab,
          children: <Widget>[
            _buildOverviewTab(tokens),
            _buildSettingsTab(),
            _buildLogsTab(tokens),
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
            setState(() => _selectedTab = index);
          },
          destinations: const <NavigationDestination>[
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard_rounded),
              label: 'Tổng quan',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune_rounded),
              label: 'Cài đặt',
            ),
            NavigationDestination(
              icon: Icon(Icons.terminal_outlined),
              selectedIcon: Icon(Icons.terminal_rounded),
              label: 'Nhật ký',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewTab(PetServeTokens tokens) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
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
          Card(
            child: Padding(
              padding: const EdgeInsets.all(PetServeSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 84,
                        height: 84,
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
                            size: 74,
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
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(
                                        _isOverlayActive
                                            ? Icons.circle
                                            : Icons.visibility_off_outlined,
                                        size: 9,
                                        color: _isOverlayActive
                                            ? tokens.success
                                            : tokens.textSecondary,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        _isOverlayActive
                                            ? 'Đang nổi'
                                            : 'Đang ẩn',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: _isOverlayActive
                                              ? tokens.success
                                              : tokens.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: PetServeSpace.xs),
                            Text(
                              'Model: ${_aiConfig.primaryModel}',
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
                  const SizedBox(height: PetServeSpace.lg),
                  SizedBox(
                    width: double.infinity,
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
                            : (_isOverlayActive ? 'Ẩn Pet' : 'Hiện Pet'),
                      ),
                    ),
                  ),
                  const SizedBox(height: PetServeSpace.sm),
                  if (_isOverlayActive)
                    TextButton.icon(
                      onPressed: PetEdge.reveal,
                      icon: const Icon(Icons.visibility_outlined),
                      label: const Text('Gọi Z trở lại'),
                    ),
                  FilledButton.tonalIcon(
                    onPressed: _openQuickChatSheet,
                    icon: const Icon(Icons.forum_rounded, size: 18),
                    label: const Text('Chat nhanh trong App'),
                  ),
                  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        if (!await openMoney() && mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Không mở được MoneyFlow.')),
                          );
                        }
                      },
                      icon: const Icon(Icons.account_balance_wallet_outlined),
                      label: const Text('MoneyFlow'),
                    ),
                ],
              ),
            ),
          ),
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
            Card(
              child: ListTile(
                leading: const Icon(Icons.swap_horiz),
                title: const Text('Chuyển tệp'),
                subtitle: const Text('Gửi và nhận với Z Desk'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const TransferScreen(),
                  ),
                ),
              ),
            ),
          if (!kIsWeb &&
              (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS)) ...[
            const SizedBox(height: PetServeSpace.md),
            Card(
              child: ListTile(
                leading: const Icon(Icons.library_music_outlined),
                title: const Text('Nhạc trên máy'),
                subtitle: const Text('Nghe tệp âm thanh trên điện thoại'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const LocalMusicScreen(),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: PetServeSpace.md),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(PetServeRadius.lg),
              side: BorderSide(
                color: _hasPermission
                    ? tokens.border
                    : tokens.accent.withValues(alpha: 0.7),
                width: 1,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: PetServeSpace.lg,
                vertical: PetServeSpace.md,
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: _hasPermission
                          ? tokens.successSoft
                          : tokens.accentSoft,
                      borderRadius: BorderRadius.circular(PetServeRadius.sm),
                    ),
                    child: Icon(
                      _hasPermission
                          ? Icons.verified_user_rounded
                          : Icons.gpp_maybe_rounded,
                      size: 20,
                      color: _hasPermission
                          ? tokens.success
                          : tokens.accentText,
                    ),
                  ),
                  const SizedBox(width: PetServeSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Quyền hiển thị trên ứng dụng khác',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _hasPermission ? 'Đã cấp quyền' : 'Chưa cấp quyền',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _hasPermission
                                ? tokens.success
                                : tokens.accentText,
                          ),
                        ),
                      ],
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
                child: _MetricTile(
                  icon: _aiConfig.memoryCore.isNotEmpty
                      ? Icons.cloud_done_rounded
                      : Icons.cloud_queue_rounded,
                  label: 'Bộ nhớ Drive',
                  value: '${_aiConfig.memoryCore.length} ký tự',
                  onTap: () => setState(() => _selectedTab = 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: PetServeSpace.md),
          Card(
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
          ),
          const SizedBox(height: PetServeSpace.md),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(PetServeSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Giao diện (App & Overlay)',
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
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(PetServeSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const EdgeSettings(),
          const PetMenuSettings(),
          ActionSettings(widget.memoryRepository),
          AiSettingsCard(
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
          ),
          if (widget.driveHubService.google != null) ...<Widget>[
            const SizedBox(height: PetServeSpace.lg),
            GoogleDriveCard(
              backend: widget.driveHubService.google!,
              driveHubService: widget.driveHubService,
              onChanged: () async {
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
            ),
          ] else ...<Widget>[
            const SizedBox(height: PetServeSpace.lg),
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
          ],
          const SizedBox(height: PetServeSpace.lg),
          DriveMemoryCard(
            config: _aiConfig,
            chatLog: widget.memoryRepository is ChatLogStore
                ? widget.memoryRepository as ChatLogStore
                : null,
            sync: widget.chatLogSync,
            onChatChanged: _onChatLogChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildLogsTab(PetServeTokens tokens) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(PetServeSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(PetServeSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Kiểm tra kết nối 2 Isolate',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: PetServeSpace.xs),
                  Text(
                    'Quyền: ${_hasPermission ? 'OK' : 'Chưa cấp'} • Overlay: ${_isOverlayActive ? 'Hoạt động' : 'Tắt'} • Mood: ${_currentMood.name}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: tokens.textSecondary,
                    ),
                  ),
                  const SizedBox(height: PetServeSpace.md),
                  FilledButton.tonalIcon(
                    onPressed: _sendPing,
                    icon: const Icon(Icons.network_ping_rounded, size: 18),
                    label: const Text('Ping Overlay'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: PetServeSpace.md),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(PetServeSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.terminal_rounded,
                        size: 18,
                        color: tokens.accentText,
                      ),
                      const SizedBox(width: PetServeSpace.sm),
                      Expanded(
                        child: Text(
                          'Overlay Bridge Log',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _bridgeLog
                              ..clear()
                              ..add('Chưa có tín hiệu từ Overlay');
                          });
                        },
                        child: const Text('Xóa log'),
                      ),
                    ],
                  ),
                  const SizedBox(height: PetServeSpace.sm),
                  Container(
                    padding: const EdgeInsets.all(PetServeSpace.md),
                    decoration: BoxDecoration(
                      color: tokens.surfaceMuted,
                      borderRadius: BorderRadius.circular(PetServeRadius.sm),
                      border: Border.all(color: tokens.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        for (var i = 0; i < _bridgeLog.length; i++) ...<Widget>[
                          if (i > 0)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Divider(color: tokens.border),
                            ),
                          Text(
                            _bridgeLog[i],
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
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
