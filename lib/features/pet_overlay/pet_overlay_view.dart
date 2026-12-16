import 'dart:async';

import 'voice_input.dart';

import '../../core/storage/connection_storage.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

import '../../core/bridge/overlay_bridge.dart';
import '../../core/bridge/overlay_message.dart';
import '../../core/constants/overlay_constants.dart';
import '../ai_brain/ai_brain_provider.dart';
import '../ai_brain/ai_config.dart';
import '../ai_brain/mock_ai_brain_provider.dart';
import '../memory/memory_repository.dart';
import 'renderer/animated_pet_renderer.dart';
import 'renderer/pet_avatar_renderer.dart';
import 'renderer/pet_speech_bubble.dart';
import 'state/pet_behavior_controller.dart';
import 'state/pet_state.dart';
import 'widgets/mini_chat_panel.dart';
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
  bool _isOpeningGemini = false;
  bool _isChatFullscreen = false;
  bool _isMaximizingChat = false;
  int _chatWindowRevision = 0;
  final TextEditingController _chatDraft = TextEditingController();
  OverlayPosition? _savedPetPosition;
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
    if (_isMiniChatOpen) return;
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
    unawaited(_loadHoldPreference());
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

  bool _startWithMic = false;
  bool _holdToTalk = false, _holdDragged = false, _voiceWindow = false;

  Future<void> _loadHoldPreference() async {
    final enabled = await VoiceInput.holdEnabled().catchError((_) => false);
    if (mounted && enabled != _holdToTalk) {
      setState(() => _holdToTalk = enabled);
    }
  }

  Future<void> _voiceWindowChanged(bool active) async {
    if (!mounted || !_isMiniChatOpen) return;
    setState(() => _voiceWindow = active);
    await widget.flagUpdater(
      active ? OverlayFlag.clickThrough : OverlayFlag.focusPointer,
    );
  }

  Future<void> _openMiniChat({bool mic = false}) async {
    if (_isMiniChatOpen) return;
    unawaited(_reloadQuickChips());
    _savedPetPosition = await widget.positionReader().catchError(
      (Object _) => const OverlayPosition(0, 0),
    );
    final screen = await widget.screenSizeReader().catchError(
      (Object _) => const OverlayPosition(390, 840),
    );
    if (!mounted || _isMiniChatOpen) return;

    _controller.applyExternalState(const PetState(mood: PetMood.idle));
    setState(() {
      _isMiniChatOpen = true;
      _startWithMic = false;
      _voiceWindow = false;
      _chatWindowRevision++;
      _bubbleShown = false;
    });

    await widget
        .flagUpdater(OverlayFlag.focusPointer)
        .catchError((Object _) {});
    await widget
        .resizer(
          OverlayConstants.miniChatWidth,
          OverlayConstants.miniChatHeight,
          false,
        )
        .catchError((Object _) {});

    final targetPos = _computeChatOpenPosition(screen);
    _currentChatPosition = targetPos;
    await widget.positionMover(targetPos).catchError((Object _) {});
    if (mic && mounted && _isMiniChatOpen) setState(() => _startWithMic = true);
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
            if (mounted && _isMiniChatOpen) {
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
      await widget.resizer(screen.x.round(), screen.y.round(), false);
      if (!mounted || !_isMiniChatOpen || revision != _chatWindowRevision) {
        return;
      }
      await widget.positionMover(const OverlayPosition(0, 0));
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
    final restorePos = _savedPetPosition;
    _savedPetPosition = null;
    _dragGrabPoint = null;
    setState(() {
      _isMiniChatOpen = false;
      _chatWindowRevision++;
      _isChatFullscreen = false;
      _bubbleShown = false;
    });
    await widget.flagUpdater(OverlayFlag.defaultFlag).catchError((Object _) {});
    await widget
        .resizer(
          OverlayConstants.defaultWidth,
          OverlayConstants.defaultHeight,
          true,
        )
        .catchError((Object _) {});
    if (restorePos != null) {
      await widget.positionMover(restorePos).catchError((Object _) {});
    }
  }

  void _handleMessage(OverlayMessage message) {
    _heartbeat?.cancel();
    _heartbeat = null;
    switch (message.type) {
      case OverlayMessageType.setPetState:
        _controller.applyExternalState(PetState.fromJson(message.payload));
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
      case OverlayMessageType.pong:
      case OverlayMessageType.petTapped:
      case OverlayMessageType.moodChanged:
      case OverlayMessageType.userPrompt:
      case OverlayMessageType.aiReply:
      case OverlayMessageType.hideOverlay:
      case OverlayMessageType.themeChanged:
        break;
      case OverlayMessageType.chatUpdated:
        unawaited(_loadHoldPreference());
        break;
      case OverlayMessageType.custom:
        break;
    }
  }

  @override
  void dispose() {
    _chatDraft.dispose();
    _heartbeat?.cancel();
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

    if (_isMiniChatOpen) {
      return Opacity(
        opacity: _voiceWindow ? 0 : 1,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: MiniChatPanel(
            startWithMic: _startWithMic,
            onVoiceWindow: _voiceWindowChanged,
            showQuickChips: false,
            onAvatarTap: () => unawaited(_maximizeMiniChat()),
            onGeminiTap: () => unawaited(_openGemini()),
            bridge: widget.bridge,
            draftController: _chatDraft,
            onOpenApp:
                widget.appOpener ??
                () async =>
                    await const MethodChannel('petserve/app')
                        .invokeMethod<bool>('openApp') ??
                    false,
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
              unawaited(_loadHoldPreference());
              _send(OverlayMessageType.chatUpdated, {'source': 'overlay'});
            },
          ),
        ),
      );
    }

    final bubble = _controller.bubbleText;
    final petWidget = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _controller.onTap,
      onDoubleTap: () => unawaited(_openMiniChat()),
      onLongPress: () {
        if (!_holdToTalk) unawaited(_openMiniChat());
      },
      onLongPressStart: (_) => _holdDragged = false,
      onLongPressMoveUpdate: (details) {
        if (details.offsetFromOrigin.distance > 12) _holdDragged = true;
      },
      onLongPressEnd: (_) {
        if (_holdToTalk && !_holdDragged) unawaited(_openMiniChat(mic: true));
      },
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
  }
}
