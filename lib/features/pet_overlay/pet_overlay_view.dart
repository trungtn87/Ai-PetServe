import 'dart:async';

import '../../core/storage/connection_storage.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

import '../../core/bridge/overlay_bridge.dart';
import '../../core/bridge/overlay_message.dart';
import '../../core/constants/overlay_constants.dart';
import '../daily_dashboard/daily_board.dart';
import '../daily_dashboard/daily_data.dart';
import '../daily_dashboard/daily_gate.dart';
import '../ai_brain/ai_brain_provider.dart';
import '../ai_brain/ai_config.dart';
import '../ai_brain/mock_ai_brain_provider.dart';
import '../memory/memory_repository.dart';
import 'edge_settings.dart';
import 'pet_menu_items.dart';
import '../actions/coordinator.dart';
import 'voice_conversation.dart';
import 'voice_mode.dart';
import 'voice_session.dart';
import 'renderer/animated_pet_renderer.dart';
import 'renderer/pet_avatar_renderer.dart';
import 'renderer/pet_speech_bubble.dart';
import 'state/pet_behavior_controller.dart';
import 'state/pet_state.dart';
import 'widgets/mini_chat_panel.dart';
import 'widgets/pet_quick_menu.dart';
import '../ai_brain/models/ai_response.dart';
import '../money.dart';
import '../music/music_commands.dart';
import '../remote_desktop/desk_jobs.dart';
import '../remote_desktop/remote_desktop_store.dart';

typedef OverlayResizer = Future<void> Function(
  int width,
  int height,
  bool enableDrag,
);
typedef OverlayFlagUpdater = Future<void> Function(OverlayFlag flag);
typedef OverlayPositionReader = Future<OverlayPosition> Function();
typedef OverlayPositionMover = Future<void> Function(OverlayPosition position);
typedef OverlayScreenSizeReader = Future<OverlayPosition> Function();

/// Gửi lệnh nhạc ('previous', 'play', 'pause', 'next') sang trình phát của app.
typedef OverlayMusicCommand = Future<AiResponse> Function(
  String action,
  String value,
);

/// Trạng thái trình phát: 'đang phát', 'đang tạm dừng'... hoặc null khi app chưa chạy.
typedef OverlayMusicStatus = Future<String?> Function();

Future<void> _defaultResizer(int width, int height, bool enableDrag) async {
  await FlutterOverlayWindow.resizeOverlay(width, height, enableDrag);
}

Future<void> _defaultFlagUpdater(OverlayFlag flag) async {
  await FlutterOverlayWindow.updateFlag(flag);
}

Future<OverlayPosition> _defaultPositionReader() {
  return FlutterOverlayWindow.getOverlayPosition();
}

Future<void> _defaultPositionMover(OverlayPosition position) async {
  await FlutterOverlayWindow.moveOverlay(position);
}

Future<OverlayPosition> _defaultScreenSizeReader() {
  return FlutterOverlayWindow.getScreenSize();
}

/// Chỗ đặt cửa sổ menu giữ Z: khung menu nằm ngay trên hoặc dưới Z.
class PetMenuPlacement {
  const PetMenuPlacement({
    required this.window,
    required this.width,
    required this.height,
    required this.above,
  });

  /// Tâm cửa sổ, tính từ giữa màn hình (dp).
  final OverlayPosition window;
  final int width;
  final int height;

  /// true: menu ở trên Z (Z nằm nửa dưới màn hình).
  final bool above;

  /// Z ở nửa dưới thì menu bật lên trên, ở nửa trên thì bật xuống dưới.
  /// Cửa sổ luôn nằm trọn trong màn hình.
  static PetMenuPlacement around(
    OverlayPosition pet,
    OverlayPosition screen,
    int buttons, {
    bool music = false,
  }) {
    const width = OverlayConstants.petMenuWidth;
    final height = OverlayConstants.petMenuWindowHeight(buttons, music: music);
    const band = OverlayConstants.defaultHeight;
    final above = pet.y >= 0;
    final y = above
        ? pet.y + band / 2 - height / 2
        : pet.y - band / 2 + height / 2;
    double clamp(double value, double screenSide, int windowSide) {
      if (screenSide <= 0) return value;
      final limit = (screenSide - windowSide) / 2;
      if (limit <= 0) return 0;
      return value.clamp(-limit, limit).toDouble();
    }

    return PetMenuPlacement(
      window: OverlayPosition(
        clamp(pet.x, screen.x, width),
        clamp(y, screen.y, height),
      ),
      width: width,
      height: height,
      above: above,
    );
  }

  /// Tâm của Z bên trong cửa sổ menu (gốc ở góc trên trái cửa sổ).
  Offset petCenter(OverlayPosition pet, OverlayPosition actualWindow) {
    const half = OverlayConstants.defaultWidth / 2;
    final x = width / 2 + pet.x - actualWindow.x;
    final y = height / 2 + pet.y - actualWindow.y;
    return Offset(
      x.clamp(half, width - half).toDouble(),
      y.clamp(half, height - half).toDouble(),
    );
  }
}

/// Root widget displayed inside the Android system overlay window.
class PetOverlayView extends StatefulWidget {
  const PetOverlayView({
    super.key,
    required this.bridge,
    this.controller,
    this.resizer = _defaultResizer,
    this.flagUpdater = _defaultFlagUpdater,
    this.positionReader = _defaultPositionReader,
    this.positionMover = _defaultPositionMover,
    this.screenSizeReader = _defaultScreenSizeReader,
    this.rendererBuilder,
    this.miniChatPetRendererBuilder,
    this.aiBrain,
    this.memoryRepository,
    this.configStore,
    this.appOpener,
    this.moneyOpener = openMoney,
    this.healthOpener = openHealth,
    this.musicCommand = dispatchMusicCommand,
    this.musicStatus = musicPlaybackContext,
    this.menuItemsReader,
  });

  final OverlayBridge bridge;

  /// Optional injected controller (tests). Owned by the view when null.
  final PetBehaviorController? controller;
  final OverlayResizer resizer;
  final OverlayFlagUpdater flagUpdater;
  final OverlayPositionReader positionReader;
  final OverlayPositionMover positionMover;
  final OverlayScreenSizeReader screenSizeReader;

  /// Builds the renderer; receives the controller's bounce signal.
  final PetAvatarRenderer Function(Listenable bounceSignal)? rendererBuilder;
  final PetAvatarRenderer Function(double size)? miniChatPetRendererBuilder;
  final AiBrainProvider? aiBrain;
  final ChatMemoryRepository? memoryRepository;
  final AiConfigStore? configStore;
  final Future<bool> Function()? appOpener;

  /// Mở MoneyFlow trong app chính (thay được trong test).
  final Future<bool> Function() moneyOpener;

  /// Mở màn Sức khỏe từ menu giữ Z.
  final Future<bool> Function() healthOpener;
  final OverlayMusicCommand musicCommand;
  final OverlayMusicStatus musicStatus;

  /// Các nút của menu giữ Z, đọc lại mỗi lần mở menu.
  final Future<List<PetMenuItem>> Function()? menuItemsReader;

  @override
  State<PetOverlayView> createState() => _PetOverlayViewState();
}

class _PetOverlayViewState extends State<PetOverlayView> {
  late final PetBehaviorController _controller;
  late final bool _ownsController;
  late final PetAvatarRenderer _renderer;
  late final AiBrainProvider _aiBrain;
  late final ChatMemoryRepository _memoryRepository;
  late final AiConfigStore _configStore;
  StreamSubscription<OverlayMessage>? _subscription;
  bool _bubbleShown = false;
  bool _isMiniChatOpen = false;
  bool _todayEnabled = false;
  DailySource? _daily;
  bool get _panelOpen => _daily != null || _isMiniChatOpen;
  bool _isOpeningGemini = false;
  bool _isChatFullscreen = false;
  bool _isMaximizingChat = false;
  int _chatWindowRevision = 0;
  final TextEditingController _chatDraft = TextEditingController();
  late OverlayPosition _savedPetPosition;
  OverlayPosition _currentChatPosition = const OverlayPosition(0, 0);
  Offset? _dragGrabPoint;
  bool _isMoveInFlight = false;
  List<String> _quickChips = AiConfig.defaultQuickChips;
  Timer? _heartbeat;
  int _beats = 0;

  String _imageStatus = 'pending';
  Size _lastSize = Size.zero;
  double _lastDpr = 0;
  String? _lastDiagSent;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller =
        widget.controller ??
        PetBehaviorController(
          onTapped: _sendTapped,
          onMoodChanged: _sendMoodChanged,
        );
    _renderer =
        widget.rendererBuilder?.call(_controller.bounceSignal) ??
        AnimatedPetRenderer(
          bounceSignal: _controller.bounceSignal,
          onImageStatus: _onImageStatus,
        );
    _aiBrain = widget.aiBrain ?? const MockAiBrainProvider();
    _memoryRepository = widget.memoryRepository ?? InMemoryChatRepository();
    _configStore =
        widget.configStore ??
        const AiConfigStore(connection: PetServeConnectionStorage());
    _controller.addListener(_onControllerChanged);
    _subscription = widget.bridge.messages.listen(_handleMessage);
    unawaited(_reloadQuickChips());
    _announce('overlayReady');
    // The overlay engine boots with the app, before the window exists, so the
    // first message can be lost. Keep announcing until the app talks to us.
    _heartbeat = Timer.periodic(const Duration(seconds: 2), (timer) {
      _beats++;
      if (_beats > 30) {
        timer.cancel();
        return;
      }
      _announce('overlayAlive');
    });
  }

  void _onImageStatus(String assetPath, bool loaded, String? error) {
    _imageStatus = loaded ? 'OK ($assetPath)' : 'ERR ($assetPath): $error';
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeSendDiag());
  }

  void _maybeSendDiag() {
    if (!mounted) return;
    final sizeLabel =
        '${_lastSize.width.toStringAsFixed(1)}x${_lastSize.height.toStringAsFixed(1)}dp';
    final dprVal = double.parse(_lastDpr.toStringAsFixed(2));
    final key = '$sizeLabel@$dprVal|$_imageStatus';
    if (_lastDiagSent == key) return;
    _lastDiagSent = key;

    _send(OverlayMessageType.custom, <String, dynamic>{
      'event': 'overlayDiag',
      'size': sizeLabel,
      'dpr': dprVal,
      'image': _imageStatus,
    });
  }

  void _announce(String event) {
    _send(OverlayMessageType.custom, <String, dynamic>{
      'event': event,
      'beat': _beats,
    });
  }

  void _send(OverlayMessageType type, Map<String, dynamic> payload) {
    unawaited(
      widget.bridge
          .send(OverlayMessage.now(type: type, payload: payload))
          .catchError((Object _) {}),
    );
  }

  void _sendTapped(PetMood mood) {
    _send(OverlayMessageType.petTapped, <String, dynamic>{'mood': mood.name});
  }

  void _sendMoodChanged(PetMood mood) {
    _send(OverlayMessageType.moodChanged, <String, dynamic>{'mood': mood.name});
  }

  void _onControllerChanged() {
    if (_panelOpen || _isMenuOpen || _isOpeningMenu) return;
    final hasBubble = _controller.bubbleText != null;
    if (hasBubble != _bubbleShown) {
      _bubbleShown = hasBubble;
      unawaited(
        widget
            .resizer(
              hasBubble
                  ? OverlayConstants.bubbleWidth
                  : OverlayConstants.defaultWidth,
              hasBubble
                  ? OverlayConstants.bubbleHeight
                  : OverlayConstants.defaultHeight,
              true,
            )
            .catchError((Object _) {}),
      );
    }
    if (mounted) setState(() {});
  }

  Future<void> _reloadQuickChips() async {
    try {
      final config = await _configStore.load(reload: true);
      if (mounted && config.quickChips.isNotEmpty) {
        setState(() => _quickChips = config.quickChips);
      }
    } catch (_) {}
  }

  OverlayPosition _computeChatOpenPosition(OverlayPosition screenSize) {
    final screenH = screenSize.y > 0 ? screenSize.y : 800.0;
    final chatH = OverlayConstants.miniChatHeight.toDouble();
    final topMargin = screenH >= 780
        ? OverlayConstants.miniChatTopMargin
        : OverlayConstants.miniChatCompactTopMargin;
    // Overlay uses Gravity.CENTER (0, 0 is screen center; negative Y moves up).
    final targetY = topMargin + (chatH / 2) - (screenH / 2);
    return OverlayPosition(0, targetY);
  }

  bool _startWithMic = false, _startWithDesk = false;
  bool _voiceWindow = false;

  // Menu nhanh khi giữ Z.
  bool _isMenuOpen = false;
  bool _isOpeningMenu = false;
  bool _musicPlaying = false;
  bool _musicBusy = false;
  String? _menuNote;
  List<PetMenuItem> _menuItems = PetMenuSetup.defaultShown;
  PetMenuPlacement? _menuPlacement;
  Offset _menuPetCenter = Offset.zero;
  Timer? _menuIdle;
  bool get _commandOpen => _menuSession != null || _menuAnswer != null;
  VoiceSession? _menuSession;
  bool _menuListening = false;
  bool _menuReview = false;
  String? _menuAnswer;
  int _menuRevision = 0;

  void _touchMenu({bool pauseMenu = false}) {
    _menuIdle?.cancel();
    final timeout = pauseMenu
        ? const Duration(seconds: 30)
        : OverlayConstants.petMenuIdle;
    _menuIdle = Timer(timeout, () {
      if (!mounted || !_isMenuOpen) return;
      // PopupMenuButton đặt các lựa chọn ẩn Z trên một route riêng.
      if (pauseMenu && ModalRoute.of(context)?.isCurrent == false) {
        Navigator.of(context).pop();
      }
      unawaited(_closeMenu());
    });
  }

  Future<void> _updateWindow(
    OverlayPosition position,
    int width,
    int height, {
    bool enableDrag = false,
  }) async {
    await FlutterOverlayWindow.updateOverlay(
      x: position.x.round(),
      y: position.y.round(),
      width: width,
      height: height,
      enableDrag: enableDrag,
    );
  }

  Future<void> _restorePet(OverlayPosition position) => _updateWindow(
    position,
    OverlayConstants.defaultWidth,
    OverlayConstants.defaultHeight,
    enableDrag: true,
  ).catchError((Object _) {});

  Future<(List<PetMenuItem>, bool)> _readMenu() async {
    try {
      final custom = widget.menuItemsReader;
      if (custom != null) return (await custom(), false);
      return await const PetMenuStore().readMenu();
    } catch (_) {
      return (PetMenuSetup.defaultShown, false);
    }
  }

  Future<void> _openMenu() async {
    if (_isOpeningMenu || _isMenuOpen || _panelOpen) return;
    _isOpeningMenu = true;
    // Hủy lần mở chat còn đang đọc vị trí nếu người dùng chuyển sang giữ Z.
    _chatWindowRevision++;
    unawaited(HapticFeedback.lightImpact().catchError((Object _) {}));
    final OverlayPosition pet, screen;
    final List<PetMenuItem> chosen;
    final bool today;
    final String? status;
    try {
      (pet, screen, (chosen, today)) = await (
        widget.positionReader().catchError(
          (Object _) => const OverlayPosition(0, 0),
        ),
        widget.screenSizeReader().catchError(
          (Object _) => const OverlayPosition(390, 840),
        ),
        _readMenu(),
      ).wait;
      if (!mounted) return;
      status = chosen.contains(PetMenuItem.music)
          ? await widget.musicStatus().catchError((Object _) => null)
          : null;
    } finally {
      _isOpeningMenu = false;
    }
    if (!mounted) return;
    _savedPetPosition = pet;
    final items = visibleMenuItems(
      chosen.isEmpty ? PetMenuSetup.defaultShown : chosen,
      isMusicOpen(status),
    );
    final music = items.contains(PetMenuItem.music);
    final placement = PetMenuPlacement.around(
      pet,
      screen,
      items.where((item) => item != PetMenuItem.music).length + (today ? 1 : 0),
      music: music,
    );
    setState(() {
      _isMenuOpen = true;
      _musicBusy = false;
      _musicPlaying = status == 'đang phát';
      _menuItems = items;
      _todayEnabled = today;
      _menuPlacement = placement;
      _menuPetCenter = placement.petCenter(pet, placement.window);
      _menuNote = null;
      _bubbleShown = false;
      _menuRevision++;
    });
    final revision = _menuRevision;
    _touchMenu();
    await _updateWindow(
      placement.window,
      placement.width,
      placement.height,
    ).catchError((Object _) {});
    if (!mounted || !_isMenuOpen || revision != _menuRevision) return;
    // Android có thể đẩy cửa sổ tránh thanh trạng thái; đọc lại để vẽ Z
    // đúng chỗ cũ.
    final actual = await widget.positionReader().catchError(
      (Object _) => placement.window,
    );
    if (mounted && _isMenuOpen && revision == _menuRevision) {
      setState(() => _menuPetCenter = placement.petCenter(pet, actual));
    }
  }

  Future<void> _music(String action) async {
    if (_musicBusy || !_isMenuOpen) return;
    final revision = _menuRevision;
    _touchMenu();
    setState(() => _musicBusy = true);
    String note;
    try {
      note = (await widget.musicCommand(action, '')).text;
    } catch (_) {
      note = 'Z chưa điều khiển được nhạc.';
    }
    if (!mounted || !_isMenuOpen || revision != _menuRevision) return;
    final status = await widget.musicStatus().catchError((Object _) => null);
    if (!mounted || !_isMenuOpen || revision != _menuRevision) return;
    setState(() {
      _musicBusy = false;
      _menuNote = note;
      _musicPlaying = status == 'đang phát';
    });
  }

  // Keep the command on the existing overlay, without a text controller,
  // chat route, desktop connection or keyboard. Only the Android listening
  // activity takes focus. The user can explicitly open a pending card.
  Future<void> _commandFromMenu() async {
    if (!_isMenuOpen || _commandOpen) return;
    _menuIdle?.cancel();
    final session = VoiceSession();
    bool current() => mounted && _isMenuOpen && _menuSession == session;
    setState(() {
      _menuSession = session;
      _menuAnswer = null;
      _menuReview = false;
    });
    try {
      final continuous = await VoiceSettings.menuConversation();
      final revision = await _memoryRepository.revision();
      if (!current()) return;
      await session.run(
        runner: ActionRunner(ActionSlot(_memoryRepository)),
        revision: revision,
        continuous: continuous,
        active: current,
        foreground: () => _controller.state.isVisible,
        microphone: (listening, again) async {
          setState(() => _menuListening = listening);
          await widget.flagUpdater(
            listening ? OverlayFlag.clickThrough : OverlayFlag.defaultFlag,
          );
        },
        show: (plan, temporary) {
          _menuReview =
              !temporary &&
              plan != null &&
              plan.steps.any((step) => step.editable);
        },
        present: (reply) {
          final result = reply.draft != null
              ? const VoiceReply(
                  'Z chưa hiểu lệnh này. Chưa thực hiện.',
                  finish: true,
                )
              : reply.note != null
              ? const VoiceReply(
                  'Hãy dùng Chat để soạn ghi chú riêng.',
                  finish: true,
                )
              : reply;
          setState(() => _menuAnswer = result.text);
          return result;
        },
      );
    } on PlatformException catch (e) {
      if (current()) {
        // A missing TTS voice must not hide an already completed action.
        final error = e.message ?? 'Chưa dùng được mic.';
        setState(
          () => _menuAnswer = _menuAnswer == null
              ? error
              : '$_menuAnswer\n$error',
        );
      }
    } catch (_) {
      if (current()) {
        setState(
          () => _menuAnswer = 'Đã dừng. Kiểm tra kết quả trước khi thử lại.',
        );
      }
    } finally {
      if (current()) {
        final noAnswer = _menuAnswer == null;
        setState(() => _menuSession = null);
        if (noAnswer) {
          await _closeMenu();
        } else {
          _touchMenu();
        }
      }
    }
  }

  Future<void> _closeMenu({bool restore = true}) async {
    if (!_isMenuOpen) return;
    _menuIdle?.cancel();
    _menuIdle = null;
    _menuSession?.cancel();
    _menuSession = null;
    final hidden = _menuListening;
    setState(() {
      _menuAnswer = null;
      _menuListening = false;
      _isMenuOpen = false;
      _menuRevision++;
    });
    if (hidden) {
      await widget
          .flagUpdater(OverlayFlag.defaultFlag)
          .catchError((Object _) {});
    }
    if (!restore) return;
    await _restorePet(_savedPetPosition);
  }

  Future<bool> _openApp() async {
    try {
      final opener = widget.appOpener;
      if (opener != null) return await opener();
      return await const MethodChannel('petserve/app')
              .invokeMethod<bool>('openApp') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _menuOpen(Future<bool> Function() open) async {
    if (!_isMenuOpen) return;
    await _closeMenu();
    await open().catchError((Object _) => false);
  }

  /// Từ menu sang Mini Chat: giữ vị trí cũ của Z để đóng chat thì Z về chỗ cũ.
  Future<void> _menuToChat({bool mic = false, bool desk = false}) async {
    if (!_isMenuOpen) return;
    final petPosition = _savedPetPosition;
    await _closeMenu(restore: false);
    if (!mounted) return;
    await _openMiniChat(mic: mic, desk: desk, petPosition: petPosition);
  }

  Future<void> _menuToToday() async {
    if (!_isMenuOpen || _panelOpen) return;
    final revision = ++_chatWindowRevision;
    final source = DailySource();
    await _closeMenu(restore: false);
    if (!mounted || _chatWindowRevision != revision) return;
    setState(() {
      _daily = source;
      _bubbleShown = false;
    });
    final screen = await widget.screenSizeReader().catchError(
      (Object _) => const OverlayPosition(390, 840),
    );
    if (!mounted || _daily != source) return;
    final width = screen.x > 0
        ? screen.x.toInt().clamp(1, OverlayConstants.miniChatWidth)
        : OverlayConstants.miniChatWidth;
    final height = screen.y > 0
        ? screen.y.toInt().clamp(1, OverlayConstants.miniChatHeight)
        : OverlayConstants.miniChatHeight;
    _currentChatPosition = screen.y < height + 100
        ? const OverlayPosition(0, 0)
        : _computeChatOpenPosition(screen);
    try {
      await _updateWindow(_currentChatPosition, width, height);
    } catch (_) {
      if (mounted && _daily == source) await _closeToday();
    }
  }

  Future<void> _closeToday() async {
    if (_daily == null) return;
    _dragGrabPoint = null;
    setState(() {
      _daily = null;
      _chatWindowRevision++;
    });
    await _restorePet(_savedPetPosition);
  }

  Future<void> _voiceWindowChanged(bool active) async {
    if (!mounted || !_isMiniChatOpen) return;
    setState(() => _voiceWindow = active);
    await widget.flagUpdater(
      active ? OverlayFlag.clickThrough : OverlayFlag.focusPointer,
    );
  }

  Future<void> _openMiniChat({
    bool mic = false,
    bool desk = false,
    OverlayPosition? petPosition,
  }) async {
    if (_panelOpen || _isMenuOpen || _isOpeningMenu) return;
    final revision = ++_chatWindowRevision;
    bool current() => mounted && revision == _chatWindowRevision;
    unawaited(_reloadQuickChips());
    final pet =
        petPosition ??
        await widget.positionReader().catchError(
          (Object _) => const OverlayPosition(0, 0),
        );
    if (!current()) return;
    final screen = await widget.screenSizeReader().catchError(
      (Object _) => const OverlayPosition(390, 840),
    );
    if (!current() || _isMenuOpen || _isOpeningMenu) return;

    _savedPetPosition = pet;
    setState(() {
      _isMiniChatOpen = true;
      _startWithMic = false;
      _startWithDesk = desk;
      _voiceWindow = false;
      _bubbleShown = false;
    });
    _controller.applyExternalState(const PetState(mood: PetMood.idle));

    await widget
        .flagUpdater(OverlayFlag.focusPointer)
        .catchError((Object _) {});
    if (!current() || !_isMiniChatOpen || _isChatFullscreen) return;
    _currentChatPosition = _computeChatOpenPosition(screen);
    await _updateWindow(
      _currentChatPosition,
      OverlayConstants.miniChatWidth,
      OverlayConstants.miniChatHeight,
    ).catchError((Object _) {});
    if (mic && current() && _isMiniChatOpen) {
      setState(() => _startWithMic = true);
    }
  }

  void _onHeaderPanStart(DragStartDetails details) {
    if (_isChatFullscreen || _isMaximizingChat) return;
    _dragGrabPoint = details.globalPosition;
  }

  void _onHeaderPanUpdate(DragUpdateDetails details) {
    if (_isChatFullscreen || _isMaximizingChat) return;
    final grab = _dragGrabPoint;
    if (grab == null || _isMoveInFlight) return;
    final dx = details.globalPosition.dx - grab.dx;
    final dy = details.globalPosition.dy - grab.dy;
    if (dx.abs() < 1.0 && dy.abs() < 1.0) return;

    final nextPos = OverlayPosition(
      _currentChatPosition.x + dx,
      _currentChatPosition.y + dy,
    );
    _isMoveInFlight = true;
    _currentChatPosition = nextPos;
    unawaited(
      widget
          .positionMover(nextPos)
          .catchError((Object _) {})
          .whenComplete(() => _isMoveInFlight = false),
    );
  }

  void _onHeaderPanEnd(DragEndDetails _) {
    _finishHeaderDrag();
  }

  void _onHeaderPanCancel() {
    _finishHeaderDrag();
  }

  void _finishHeaderDrag() {
    _dragGrabPoint = null;
    unawaited(
      widget
          .positionReader()
          .then((pos) {
            if (mounted && _panelOpen) {
              _currentChatPosition = pos;
            }
          })
          .catchError((Object _) {}),
    );
  }

  Future<void> _maximizeMiniChat() async {
    if (!_isMiniChatOpen || _isChatFullscreen || _isMaximizingChat) return;
    _isMaximizingChat = true;
    final revision = _chatWindowRevision;
    try {
      await HapticFeedback.lightImpact().catchError((Object _) {});
      final screen = await widget.screenSizeReader();
      if (!mounted ||
          !_isMiniChatOpen ||
          revision != _chatWindowRevision ||
          screen.x <= 0 ||
          screen.y <= 0) {
        return;
      }
      await _updateWindow(
        const OverlayPosition(0, 0),
        screen.x.round(),
        screen.y.round(),
      );
      if (!mounted || !_isMiniChatOpen || revision != _chatWindowRevision) {
        return;
      }
      _dragGrabPoint = null;
      _currentChatPosition = const OverlayPosition(0, 0);
      setState(() => _isChatFullscreen = true);
    } catch (_) {
    } finally {
      _isMaximizingChat = false;
    }
  }

  Future<void> _openGemini() async {
    if (_isOpeningGemini) return;
    _isOpeningGemini = true;
    try {
      await HapticFeedback.lightImpact().catchError((Object _) {});
      await const MethodChannel('petserve/app')
          .invokeMethod<bool>('openGemini');
    } catch (_) {
    } finally {
      if (mounted) await _closeMiniChat();
      _isOpeningGemini = false;
    }
  }

  Future<void> _closeMiniChat() async {
    if (!_isMiniChatOpen) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _dragGrabPoint = null;
    setState(() {
      _voiceWindow = false;
      _isMiniChatOpen = false;
      _chatWindowRevision++;
      _isChatFullscreen = false;
      _bubbleShown = false;
    });
    await Future.wait([
      widget.flagUpdater(OverlayFlag.defaultFlag).catchError((Object _) {}),
      _restorePet(_savedPetPosition),
    ]);
  }

  void _handleMessage(OverlayMessage message) {
    _heartbeat?.cancel();
    _heartbeat = null;
    switch (message.type) {
      case OverlayMessageType.setPetState:
        _controller.applyExternalState(PetState.fromJson(message.payload));
        if (!_controller.state.isVisible && _commandOpen) {
          unawaited(_closeMenu());
        }
      case OverlayMessageType.ping:
        _send(OverlayMessageType.pong, <String, dynamic>{
          'mood': _controller.state.mood.name,
          'size':
              '${_lastSize.width.toStringAsFixed(1)}x${_lastSize.height.toStringAsFixed(1)}dp',
          'dpr': double.parse(_lastDpr.toStringAsFixed(2)),
          'image': _imageStatus,
          'pingAt': message.timestamp.toIso8601String(),
          'pongAt': DateTime.now().toUtc().toIso8601String(),
        });
      case OverlayMessageType.configUpdated:
        unawaited(_reloadQuickChips());
      case OverlayMessageType.hideOverlay:
        if (_commandOpen) unawaited(_closeMenu());
      case OverlayMessageType.pong:
      case OverlayMessageType.petTapped:
      case OverlayMessageType.moodChanged:
      case OverlayMessageType.userPrompt:
      case OverlayMessageType.aiReply:
      case OverlayMessageType.themeChanged:
        break;
      case OverlayMessageType.chatUpdated:
        break;
      case OverlayMessageType.custom:
        break;
    }
  }

  @override
  void dispose() {
    _menuSession?.cancel();
    if (_menuListening) {
      unawaited(
        widget.flagUpdater(OverlayFlag.defaultFlag).catchError((Object _) {}),
      );
    }
    _chatDraft.dispose();
    _heartbeat?.cancel();
    _menuIdle?.cancel();
    unawaited(_subscription?.cancel());
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _controller.state;
    if (!state.isVisible) {
      return const SizedBox.shrink();
    }

    final mq = MediaQuery.of(context);
    _lastSize = mq.size;
    _lastDpr = mq.devicePixelRatio;
    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybeSendDiag());
    }

    if (_daily case final source?) {
      void close() => unawaited(_closeToday());
      return Padding(
        padding: const EdgeInsets.all(4),
        child: DailyGate(
          source: source,
          overlay: true,
          onClose: close,
          child: DailyBoard(
            source: source,
            onClose: close,
            onPanStart: _onHeaderPanStart,
            onPanUpdate: _onHeaderPanUpdate,
            onPanEnd: _onHeaderPanEnd,
            onPanCancel: _onHeaderPanCancel,
          ),
        ),
      );
    }

    if (_isMiniChatOpen) {
      return Opacity(
        opacity: _voiceWindow ? 0 : 1,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: MiniChatPanel(
            startWithMic: _startWithMic,
            startWithDesk: _startWithDesk,
            onVoiceWindow: _voiceWindowChanged,
            showQuickChips: false,
            onAvatarTap: () => unawaited(_maximizeMiniChat()),
            onGeminiTap: () => unawaited(_openGemini()),
            bridge: widget.bridge,
            draftController: _chatDraft,
            onOpenApp: _openApp,
            aiBrain: _aiBrain,
            memoryRepository: _memoryRepository,
            quickChips: _quickChips,
            petRendererBuilder: widget.miniChatPetRendererBuilder,
            onHeaderPanStart: _onHeaderPanStart,
            onHeaderPanUpdate: _onHeaderPanUpdate,
            onHeaderPanEnd: _onHeaderPanEnd,
            onHeaderPanCancel: _onHeaderPanCancel,
            deskJobsBuilder: () =>
                DeskJobController(store: const SecureRemoteDesktopStore()),
            onClose: () => unawaited(_closeMiniChat()),
            onChatUpdated: () {
              _send(OverlayMessageType.chatUpdated, {'source': 'overlay'});
            },
          ),
        ),
      );
    }

    if (_isMenuOpen) {
      if (_menuListening) return const SizedBox.shrink();
      final placement = _menuPlacement!;
      const band = OverlayConstants.defaultHeight;
      final panelHeight = (placement.height - band).toDouble();
      return SizedBox(
        width: placement.width.toDouble(),
        height: placement.height.toDouble(),
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            // Chạm vào khoảng trống quanh Z thì đóng menu.
            Positioned.fill(
              child: GestureDetector(
                key: const Key('pet-menu-outside'),
                behavior: HitTestBehavior.opaque,
                onTap: () => unawaited(_closeMenu()),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: placement.above ? 0 : null,
              bottom: placement.above ? null : 0,
              height: panelHeight,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: placement.above
                      ? Alignment.bottomCenter
                      : Alignment.topCenter,
                  child: SizedBox(
                    width: OverlayConstants.petMenuWidth - 8,
                    child: _commandOpen
                        ? PetCommandResult(
                            text: _menuAnswer ?? 'Đang chuẩn bị mic…',
                            active: _menuSession != null,
                            onClose: () => unawaited(_closeMenu()),
                            onReview: _menuReview && _menuSession == null
                                ? () => unawaited(_menuToChat())
                                : null,
                          )
                        : PetQuickMenu(
                            items: _menuItems,
                            onPauseMenu: (opened) {
                              if (mounted && _isMenuOpen) {
                                _touchMenu(pauseMenu: opened);
                              }
                            },
                            onPause: (minutes) async {
                              if (!_isMenuOpen) return;
                              await _closeMenu();
                              await PetEdge.send('pause', minutes);
                            },
                            playing: _musicPlaying,
                            musicBusy: _musicBusy,
                            note: _menuNote,
                            onChat: () => unawaited(_menuToChat()),
                            onVoice: () => unawaited(_menuToChat(mic: true)),
                            onCommand: () => unawaited(_commandFromMenu()),
                            onDesk: () => unawaited(_menuToChat(desk: true)),
                            onMusic: (action) => unawaited(_music(action)),
                            onOpenApp: () => unawaited(_menuOpen(_openApp)),
                            onMoney: () =>
                                unawaited(_menuOpen(widget.moneyOpener)),
                            onRide: () =>
                                unawaited(_menuOpen(widget.healthOpener)),
                            onZDef: () => unawaited(_menuOpen(openZDef)),
                            onToday: _todayEnabled
                                ? () => unawaited(_menuToToday())
                                : null,
                            onClose: () => unawaited(_closeMenu()),
                          ),
                  ),
                ),
              ),
            ),
            // Z vẫn đứng đúng chỗ cũ, menu bật ra sát cạnh.
            Positioned(
              key: const Key('pet-menu-z'),
              left: _menuPetCenter.dx - band / 2,
              top: _menuPetCenter.dy - band / 2,
              width: band.toDouble(),
              height: band.toDouble(),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => unawaited(_closeMenu()),
                child: Center(child: _renderer.build(context, state)),
              ),
            ),
          ],
        ),
      );
    }

    final bubble = _bubbleShown ? _controller.bubbleText : null;
    // Android shrinks the actual touch window. Crop the avatar instead of
    // scaling it down to a tiny square along with the window.
    return LayoutBuilder(
      builder: (context, bounds) {
        if (bubble == null && bounds.maxWidth > 0 && bounds.maxWidth < 48) {
          return GestureDetector(
            key: const Key('z-edge'),
            behavior: HitTestBehavior.opaque,
            onTap: PetEdge.reveal,
            onDoubleTap: () async {
              await PetEdge.reveal();
              if (mounted) await _openMiniChat();
            },
            onLongPress: () async {
              await PetEdge.reveal();
              if (mounted) await _openMenu();
            },
            child: Semantics(
              label: 'Hiện Z',
              button: true,
              child: Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: SizedBox(
                    height: OverlayConstants.petSize,
                    width: double.infinity,
                    child: ColoredBox(
                      color: const Color(0x66F59E0B),
                      child: OverflowBox(
                        minWidth: OverlayConstants.petSize,
                        maxWidth: OverlayConstants.petSize,
                        child: _renderer.build(context, state),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }
        final petWidget = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _controller.onTap,
          onDoubleTap: () => unawaited(_openMiniChat()),
          // Giữ Z: hiện menu nhanh (Chat, Nói, Máy tính, nút nhạc).
          onLongPress: () => unawaited(_openMenu()),
          child: _renderer.build(context, state),
        );

        return Container(
          width: double.infinity,
          height: double.infinity,
          decoration: OverlayConstants.debugFrame
              ? BoxDecoration(
                  color: Colors.transparent,
                  border: Border.all(
                    color: Colors.amber.withValues(alpha: 0.85),
                    width: 1,
                  ),
                )
              : const BoxDecoration(color: Colors.transparent),
          child: bubble == null
              ? Center(child: petWidget)
              : Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.bottomCenter,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          PetSpeechBubble(text: bubble, maxWidth: 170),
                          const SizedBox(height: 4),
                          petWidget,
                        ],
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}
