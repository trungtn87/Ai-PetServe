import '../../actions/plan.dart';
import '../../actions/coordinator.dart';
import '../../actions/action_card.dart';
import '../../actions/guess.dart';
import '../../actions/phrase_book.dart';

import 'package:moneyflow/command.dart';

import '../../money.dart';
import '../../personal_memory/personal_memory_screen.dart';
import '../../personal_memory/private_note_host.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show listEquals;

import '../../../core/theme/app_theme.dart';
import '../../../core/bridge/overlay_bridge.dart';
import '../../../core/bridge/overlay_message.dart';
import '../../health/health_chat_widgets.dart';
import '../../health/health_question.dart';
import '../../memory/conversation_events.dart';
import '../../shared_memory/chat_card.dart';
import '../../shared_memory/commands.dart';
import '../../shared_memory/controller.dart';
import '../../shared_memory/model.dart';
import '../../shared_memory/remember.dart';
import '../../shared_memory/talk.dart';
import '../../shared_memory/screen.dart';
import '../../music/music_commands.dart';
import '../../music/youtube_link.dart';
import '../../memory/interpreter_mode.dart';
import '../voice_input.dart';
import '../voice_mode.dart';
import '../voice_session.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../../ai_brain/models/ai_response.dart';
import '../../ai_brain/ai_brain_provider.dart';
import '../../ai_brain/ai_config.dart';
import '../../ai_brain/ai_routes.dart';
import '../../ai_brain/chat_question.dart';
import '../../memory/memory_repository.dart';
import '../../memory/models/chat_message.dart';
import '../../remote_desktop/desk_assistants.dart';
import '../../remote_desktop/desk_job_card.dart';
import '../../remote_desktop/desk_jobs.dart';
import '../renderer/animated_pet_renderer.dart';
import '../renderer/pet_avatar_renderer.dart';
import '../state/pet_state.dart';
import 'gemini_launch_button.dart';

/// Shared mini chat card with "Pet thò đầu" header and Light/Dark themes.
class MiniChatPanel extends StatefulWidget {
  const MiniChatPanel({
    super.key,
    required this.aiBrain,
    required this.memoryRepository,
    required this.onClose,
    this.onChatUpdated,
    this.startWithMic = false,
    this.startWithDesk = false,
    this.onVoiceWindow,
    this.bridge,
    this.onOpenApp,
    this.draftController,
    this.petRendererBuilder,
    this.quickChips,
    this.showQuickChips = true,
    this.onGeminiTap,
    this.onAvatarTap,
    this.onHeaderPanStart,
    this.onHeaderPanUpdate,
    this.onHeaderPanEnd,
    this.onHeaderPanCancel,
    this.deskJobsBuilder,
  });

  final AiBrainProvider aiBrain;
  final ChatMemoryRepository memoryRepository;
  final VoidCallback onClose;
  final bool startWithMic;

  /// Mở chat với nút "Máy tính" bật sẵn (từ menu giữ Z).
  final bool startWithDesk;
  final Future<void> Function(bool active)? onVoiceWindow;
  final VoidCallback? onChatUpdated;
  final OverlayBridge? bridge;
  final Future<bool> Function()? onOpenApp;
  final TextEditingController? draftController;
  final PetAvatarRenderer Function(double size)? petRendererBuilder;
  final List<String>? quickChips;
  final bool showQuickChips;
  final VoidCallback? onGeminiTap;
  final VoidCallback? onAvatarTap;
  final GestureDragStartCallback? onHeaderPanStart;
  final GestureDragUpdateCallback? onHeaderPanUpdate;
  final GestureDragEndCallback? onHeaderPanEnd;
  final VoidCallback? onHeaderPanCancel;

  /// Tạo bộ giao việc cho máy tính (D4). Bỏ trống thì Mini Chat không có nút "Máy tính".
  final DeskJobController Function()? deskJobsBuilder;

  @override
  State<MiniChatPanel> createState() => _MiniChatPanelState();
}

// The parent keeps its controller when the panel collapses. Keep the matching
// session and outstanding local write for exactly that lifetime, in RAM only.
class _DraftState {
  static final _states = Expando<_DraftState>();
  static _DraftState of(TextEditingController controller) =>
      _states[controller] ??= _DraftState();

  int? session;
  int? savingSession;
  String? saving;
  String? confirmed;
  String? failure;
  final held = <String>[];
  VoidCallback? refresh;

  /// Khác null khi đang chờ AI trả lời [saving].
  Object? asking;

  /// Câu AI chưa trả lời được, trả lại ô nhập kèm lý do.
  ({String raw, String reason, bool desk})? returned;

  void giveBack(String raw, String reason, {bool desk = false}) {
    asking = null;
    saving = null;
    if (savingSession != null && savingSession != session) {
      if (!held.contains(raw)) held.add(raw);
    } else {
      returned = (raw: raw, reason: reason, desk: desk);
    }
    savingSession = null;
    refresh?.call();
  }

  void finish(String raw, bool saved) {
    asking = null;
    saving = null;
    if (savingSession != null && savingSession != session) {
      if (!saved && !held.contains(raw)) held.add(raw);
    } else if (saved) {
      confirmed = raw;
    } else {
      failure = raw;
    }
    savingSession = null;
    refresh?.call();
  }
}

/// [heard] là câu người dùng đã nói. [ai] là true khi chính AI hỏi lại, nên câu
/// tiếp theo được hiểu là câu trả lời.
class _Choice {
  const _Choice(
    this.question,
    this.ideas, {
    required this.heard,
    required this.learn,
    this.ai = false,
  });
  final String question, heard;
  final List<Idea> ideas;
  final bool learn, ai;
}

class _MiniChatPanelState extends State<MiniChatPanel>
    with WidgetsBindingObserver {
  static const double _peekPetSize = 76;
  static const double _topOverflow = 28;

  List<String> get _effectiveQuickChips {
    final custom = widget.quickChips;
    if (custom != null &&
        custom.isNotEmpty &&
        !listEquals(custom, AiConfig.defaultQuickChips)) {
      return custom;
    }
    return const ['Nhắc', 'Đếm ngược', 'Ghi chú riêng:'];
  }

  late final TextEditingController _inputController =
      widget.draftController ?? TextEditingController();
  late final _draft = _DraftState.of(_inputController);
  static const _notSaved = 'Chưa lưu được tin. Bạn có thể thử lại.';
  static const _noReply = 'Tin đã lưu trên máy. Z chưa trả lời được.';

  void _settleDraft() {
    final confirmed = _draft.confirmed;
    final failed = _draft.failure;
    final returned = _draft.returned;
    _draft.confirmed = null;
    _draft.failure = null;
    _draft.returned = null;
    if (returned != null) {
      if (_inputController.text.isEmpty) {
        _inputController.text = returned.raw;
      } else if (_inputController.text != returned.raw &&
          !_draft.held.contains(returned.raw)) {
        _draft.held.add(returned.raw);
      }
      _voiceNotice = returned.reason;
      _heldByDesk = returned.desk ? returned.raw : null;
    }
    if (confirmed != null && _inputController.text == confirmed) {
      _inputController.clear();
    }
    if (failed != null) {
      if (_inputController.text != failed && !_draft.held.contains(failed)) {
        _draft.held.add(failed);
      }
      _voiceNotice = _notSaved;
    }
    if (mounted &&
        (confirmed != null ||
            failed != null ||
            returned != null ||
            _draft.held.isNotEmpty)) {
      setState(() {});
    }
  }

  void _bindDraft(int session) {
    if (_draft.session != null && _draft.session != session) {
      final text = _inputController.text;
      if (text.isNotEmpty) {
        if (text != _draft.saving) _draft.held.add(text);
        _inputController.clear();
      }
      _voiceNotice = '';
    }
    _draft.session = session;
  }

  StreamSubscription<void>? _localChanges;
  StreamSubscription<OverlayMessage>? _remoteChanges;
  Timer? _historyPoll;
  int? _session;
  int _lastInsertedId = 0;
  int _requestId = 0;
  int _loadRevision = 0;
  bool _openingApp = false;
  bool _listening = false, _reading = false;
  bool _voiceWindowHidden = false;
  int _voiceRequest = 0, _readingRequest = 0;
  String _voiceNotice = '', _voiceHeard = '';
  late final _questions = ChatQuestion(widget.memoryRepository, widget.aiBrain);
  static const _askingAi = 'Đang hỏi AI…';
  String _askingLabel = _askingAi;

  /// Câu PC đã nhận mà chưa trả lời. Chỉ hỏi AI trên điện thoại khi người dùng bấm.
  String? _heldByDesk;
  bool get _waitingAi => _draft.asking != null && _draft.saving != null;

  void _onRoute(String modelUsed) =>
      _askingLabel = 'Đang hỏi ${routeLabel(modelUsed)}…';
  DeskJobController? _desk;
  bool _assistants = false;
  final _reportDraft = DeskDraft();

  bool get _deskOn => _desk?.enabled ?? false;

  void _onDeskChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _restoreVoiceWindow() async {
    // A cancelled listen can finish while a new one owns the window.
    if (!_voiceWindowHidden || _listening) return;
    _voiceWindowHidden = false;
    await widget.onVoiceWindow?.call(false);
  }

  VoiceSettings _voiceSettings = const VoiceSettings();
  bool _commands = false;
  VoiceSession? _commandSession;

  Future<void> _refreshVoiceSettings({bool choose = false}) async {
    try {
      var value = await VoiceSettings.load();
      if (!mounted) return;
      if (choose) {
        final next = await value.choose(context);
        if (next == null) return;
        await next.save();
        if (!mounted) return;
        value = next;
      }
      if (mounted) setState(() => _voiceSettings = value);
    } catch (_) {
      if (choose && mounted) {
        setState(() => _voiceNotice = 'Chưa lưu được chế độ mic.');
      }
    }
  }

  Future<void> _commandLoop(
    int request,
    VoiceMode mode,
    (int, int) revision,
  ) async {
    bool live() =>
        mounted && request == _voiceRequest && _inputController.text.isEmpty;
    setState(() {
      _commands = true;
      _working = true;
      _listening = false;
    });
    final session = _commandSession = VoiceSession();
    String? note;
    try {
      await session.run(
        runner: _runner,
        revision: revision,
        continuous: mode == VoiceMode.conversation,
        active: live,
        foreground: () =>
            widget.onOpenApp != null ||
            WidgetsBinding.instance.lifecycleState ==
                    AppLifecycleState.resumed &&
                ModalRoute.of(context)?.isCurrent == true,
        desk: _desk,
        transient: _transient,
        show: (plan, temporary) {
          setState(() => _transient = temporary ? plan : null);
          _display(temporary ? null : plan);
        },
        microphone: (listening, again) async {
          setState(() {
            _voiceHeard = '';
            _listening = listening;
            _voiceNotice = !listening
                ? ''
                : again
                ? 'Đang nghe tiếp · 8 giây'
                : 'Đang nghe lệnh…';
          });
          if (!listening) {
            await _restoreVoiceWindow();
          } else if (widget.onVoiceWindow != null) {
            _voiceWindowHidden = true;
            await widget.onVoiceWindow!(true);
          }
        },
        heard: (words) => _voiceHeard = words,
        questions: _questions,
        asking: (modelUsed) {
          if (!live()) return;
          setState(() {
            _onRoute(modelUsed);
            _voiceNotice = _askingLabel;
          });
        },
        present: (reply) {
          note = reply.note;
          setState(() => _voiceNotice = reply.text);
          return reply;
        },
        draft: (text) => _inputController.text = text,
      );
    } finally {
      if (_commandSession == session) _commandSession = null;
      if (mounted && request == _voiceRequest) {
        setState(() {
          _commands = false;
          _working = false;
          _listening = false;
        });
        await _restoreVoiceWindow();
        await _syncPlan();
        // A result shown beside a waiting card must not reappear after it.
        if (mounted && _plan != null && _transient != null) {
          setState(() => _transient = null);
        }
        final privateNote = note;
        if (live() &&
            privateNote != null &&
            privateNoteCommand(privateNote) != null) {
          _inputController.text = privateNote;
          await _sendMessage();
        }
      }
    }
  }

  void _cancelVoice() {
    _voiceHeard = '';
    if (_commands) {
      _commands = false;
      _working = false;
      _commandSession?.cancel();
      _commandSession = null;
    }
    _voiceRequest++;
    _readingRequest++;
    if (_listening) {
      unawaited(VoiceInput.release('cancel'));
    }
    if (_reading) unawaited(VoiceInput.release('stopReading'));
    _listening = false;
    _reading = false;
    unawaited(_restoreVoiceWindow());
  }

  Future<void> _listen({bool dictate = false}) async {
    if (_commands || _listening) {
      setState(() {
        _cancelVoice();
        _voiceNotice = 'Đã dừng nghe.';
      });
      return;
    }
    if (_isSending || _working) return;
    if (_reading) {
      _reading = false;
      await VoiceInput.release('stopReading');
      if (!mounted || _isSending || _listening) return;
    }
    final token = ++_voiceRequest;
    final draft = _inputController.value;
    setState(() {
      _listening = true;
      _voiceNotice = _voiceHeard = '';
    });
    try {
      final snapshot = await widget.memoryRepository.readConversation(limit: 0);
      final settings = await VoiceSettings.load();
      if (!mounted || token != _voiceRequest) return;
      setState(() => _voiceSettings = settings);
      if (!dictate &&
          settings.mode != VoiceMode.dictate &&
          draft.text.isEmpty) {
        await _commandLoop(token, settings.mode, (
          snapshot.session,
          snapshot.lastInsertedId,
        ));
        return;
      }
      final locale = await VoiceInput.microphoneLanguage(interpreting: false);
      if (!mounted || token != _voiceRequest) return;
      final onVoiceWindow = widget.onVoiceWindow;
      if (onVoiceWindow != null) {
        _voiceWindowHidden = true;
        await onVoiceWindow(true);
      }
      if (!mounted || token != _voiceRequest) return;
      final words = await VoiceInput.channel.invokeMethod<String>('listen', {
        'language': locale,
      });
      if (!mounted ||
          token != _voiceRequest ||
          words == null ||
          words.trim().isEmpty) {
        return;
      }
      final current = await widget.memoryRepository.revision();
      if (!mounted ||
          token != _voiceRequest ||
          snapshot.session != current.$1 ||
          draft.text != _inputController.text) {
        return;
      }
      _inputController.value = VoiceInput.insert(draft, words);
      _inputFocusNode.requestFocus();
    } on PlatformException catch (e) {
      if (mounted && token == _voiceRequest) {
        setState(() => _voiceNotice = e.message ?? 'Chưa mở được mic.');
      }
    } on MissingPluginException {
      if (mounted && token == _voiceRequest) {
        setState(
          () => _voiceNotice =
              'Mic của Z cần Android hỗ trợ nhận giọng trên thiết bị.',
        );
      }
    } catch (_) {
      if (mounted && token == _voiceRequest) {
        setState(
          () =>
              _voiceNotice = 'Đã dừng. Hãy kiểm tra kết quả trước khi thử lại.',
        );
      }
    } finally {
      if (mounted && token == _voiceRequest) {
        setState(() => _listening = false);
      }
      await _restoreVoiceWindow();
    }
  }

  Future<void> _readAloud(String text, String? overrideLanguage) async {
    final token = ++_readingRequest;
    _reading = true;
    try {
      final locale = await VoiceInput.language();
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      if (!mounted || token != _readingRequest || !_reading) return;
      await VoiceInput.channel.invokeMethod<void>('speak', {
        'text': text,
        'language': overrideLanguage ?? locale,
        'rate': prefs.getDouble('voice.rate') ?? 1.0,
      });
    } on PlatformException catch (e) {
      if (mounted && token == _readingRequest) {
        setState(
          () => _voiceNotice = e.message ?? 'Chưa đọc được câu trả lời.',
        );
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() => _voiceNotice = 'Đọc thành tiếng cần Android.');
      }
    } finally {
      if (token == _readingRequest) _reading = false;
    }
  }

  // Resolve an exact command without effects. Only execute it after the
  // session-checked write, so an unrecognized draft never enters chat sync.
  Future<AiResponse> Function(List<ChatMessage>)? _voiceCommand(String text) {
    final command = InterpreterMode.command(text)
        .toLowerCase()
        .replaceFirst(RegExp(r'[.!?]+$'), '');
    if (command == 'dừng đọc' || command == 'ngừng đọc') {
      return (_) async {
        _readingRequest++;
        _reading = false;
        await VoiceInput.release('stopSpeaking');
        return const AiResponse(text: 'Đã dừng đọc.');
      };
    }
    final speed = {
      'đọc chậm hơn': 0.8,
      'đọc nhanh hơn': 1.2,
      'đọc tốc độ bình thường': 1.0,
    }[command];
    if (speed != null) {
      return (_) async {
        await (await SharedPreferences.getInstance()).setDouble(
          'voice.rate',
          speed,
        );
        return const AiResponse(text: 'Đã đổi tốc độ đọc.');
      };
    }
    final read = RegExp(
      r'^(?:đọc lại|đọc câu trả lời|đọc to câu trả lời vừa rồi)(?: bằng tiếng (.+))?$',
    ).firstMatch(command);
    if (read != null) {
      return (history) async {
        final target = read.group(1);
        if (target != null && !VoiceInput.languages.containsKey(target)) {
          return const AiResponse(
            text: 'Z chưa có lựa chọn giọng đọc cho ngôn ngữ đó.',
          );
        }
        final previous = history
            .where(
              (m) =>
                  m.role == ChatRole.model && m.modelUsed != 'petserve.local',
            )
            .lastOrNull;
        if (previous == null) {
          return const AiResponse(text: 'Chưa có câu trả lời để đọc.');
        }
        unawaited(_readAloud(previous.content, VoiceInput.languages[target]));
        return const AiResponse(text: 'Đã yêu cầu đọc câu trả lời.');
      };
    }
    if (command == 'bật giữ pet để nói' || command == 'tắt giữ pet để nói') {
      return (_) async => const AiResponse(
        text: 'Giữ Z giờ mở menu nhanh. Bấm Nói trong menu để nói với Z.',
      );
    }
    return null;
  }

  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  List<ChatMessage> _messages = <ChatMessage>[];
  bool _isLoadingHistory = true;
  bool _isSending = false;
  bool _hasInputText = false;
  PetMood _petMood = PetMood.idle;
  int? _copiedMessageIndex;
  Timer? _happyRevertTimer;
  Timer? _copiedResetTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshVoiceSettings());
    if (widget.startWithMic) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_listen(dictate: widget.onVoiceWindow != null));
      });
    }
    _draft.refresh = _settleDraft;
    _settleDraft();
    _inputController.addListener(_onInputChanged);
    _hasInputText = _inputController.text.isNotEmpty;
    _localChanges = ConversationEvents.changes.listen(
      (_) => unawaited(_loadHistory()),
    );
    _remoteChanges = widget.bridge?.messages.listen((event) {
      if (event.type == OverlayMessageType.chatUpdated) {
        unawaited(_loadHistory());
      }
    });
    WidgetsBinding.instance.addObserver(this);
    final desk = widget.deskJobsBuilder?.call();
    if (desk != null) {
      _desk = desk..addListener(_onDeskChanged);
      unawaited(
        desk
            .attach()
            .then((_) async {
              if (!mounted || !widget.startWithDesk) return;
              if (desk.available) {
                await desk.setEnabled(true);
              } else {
                setState(
                  () => _voiceNotice =
                      'Chưa ghép cặp máy tính. Mở app → Máy tính để ghép cặp.',
                );
              }
            })
            .catchError((Object _) {}),
      );
    }
    _watchHistory();
    unawaited(_loadHistory());
    // App tự khớp mỗi 20 giây. Z nổi chỉ khớp khi mở khung chat.
    final memory = SharedMemory.instance;
    unawaited(widget.onOpenApp != null ? memory.sync() : memory.load());
  }

  @override
  void didUpdateWidget(MiniChatPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.startWithMic && !oldWidget.startWithMic) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_listen(dictate: widget.onVoiceWindow != null));
      });
    }
  }

  void _watchHistory() {
    _historyPoll?.cancel();
    _historyPoll = Timer.periodic(const Duration(seconds: 5), (_) async {
      try {
        await _syncPlan();
        final revision = await widget.memoryRepository.revision();
        if (mounted && revision != (_session, _lastInsertedId)) {
          await _loadHistory();
        }
      } catch (_) {
        /* Read again on the next event or visibility change. */
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _watchHistory();
      unawaited(_loadHistory());
    } else if (widget.onOpenApp == null) {
      _historyPoll?.cancel();
      if (_commands && !_listening) setState(_cancelVoice);
    }
  }

  void _onInputChanged() {
    final hasText = _inputController.text.isNotEmpty;
    if (hasText != _hasInputText && mounted) {
      setState(() => _hasInputText = hasText);
    }
  }

  Future<void> _loadHistory({bool keepHealthQuestion = false}) async {
    unawaited(_syncPlan());
    final revision = ++_loadRevision;
    try {
      final snapshot = await widget.memoryRepository.readConversation();
      if (!mounted || revision != _loadRevision) return;
      final loaded = snapshot.messages;
      final changedSession = _session != null && _session != snapshot.session;
      final unchanged =
          _lastInsertedId == snapshot.lastInsertedId &&
          _session == snapshot.session &&
          loaded.length == _messages.length &&
          (loaded.isEmpty || loaded.last.id == _messages.last.id);
      if (unchanged && !_isLoadingHistory) return;
      // Before a health question is accepted, preserve its existing manual
      // re-confirmation path. No health read or request has started yet.
      if (keepHealthQuestion && _draft.saving == null) {
        _draft.session = snapshot.session;
      } else {
        _bindDraft(snapshot.session);
      }
      _session = snapshot.session;
      _lastInsertedId = snapshot.lastInsertedId;
      if (changedSession) {
        _plan = null;
        _transient = null;
        _memoryReply = null;
        _askMemory = null;
        _keptMemory = null;
        _choice = null;
        _cancelVoice();
        _requestId++;
        _isSending = false;
        _petMood = PetMood.idle;
        _happyRevertTimer?.cancel();
      }
      setState(() {
        _messages = loaded;
        _isLoadingHistory = false;
      });
      _scrollToBottom();
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingHistory = false);
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  late final _slot = ActionSlot(widget.memoryRepository);
  late final _runner = ActionRunner(_slot);
  Plan? _plan;
  Plan? _transient;
  bool _working = false;
  int _planRead = 0;

  void _display(Plan? next) {
    if (!mounted) return;
    _planRead++;
    setState(() => _plan = next);
  }

  Future<void> _syncPlan() async {
    if (_working || !mounted) return;
    final token = ++_planRead;
    try {
      var plan = (await _slot.read()).$2;
      if (plan != null && plan.busy) plan = await _runner.recover(plan);
      if (mounted &&
          !_working &&
          token == _planRead &&
          _plan?.encode() != plan?.encode()) {
        _display(plan);
      }
    } catch (_) {
      /* A failed read must never authorize a write. */
    }
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (!mounted || _working) return;
    setState(() {
      _working = true;
      _voiceNotice = _voiceHeard = '';
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(
          () => _voiceNotice =
              'Chưa xác minh được kết quả. Kiểm tra trước khi thử lại.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _working = false);
        await _syncPlan();
      }
    }
  }

  Future<void> _replace(Plan? old, Plan? value) async {
    if (await _slot.swap(old, value)) {
      _display(value);
    } else if (mounted) {
      setState(
        () => _voiceNotice = 'Thẻ đã đổi hoặc hết hạn. Hãy kiểm tra lại.',
      );
    }
  }

  Widget _actionCard(Plan plan) => ActionCard(
    plan: plan,
    runner: _runner,
    locked: _working || plan.busy,
    onEdit: (value) =>
        _perform(() => _replace(plan, value..touched())),
    onRun: () => _perform(() => _runner.run(plan, _display)),
    onClose: () {
      if (plan == _transient) {
        setState(() => _transient = null);
      } else {
        unawaited(_perform(() => _replace(plan, null)));
      }
    },
    onMemory: (s) => _perform(() async {
      if (_inputController.text.trim().isNotEmpty || _deskOn) {
        setState(
          () =>
              _voiceNotice = 'Để trống ô nhập và tắt Máy tính trước khi soạn.',
        );
        return;
      }
      if (await _slot.swap(plan, null) && mounted) {
        _display(null);
        _inputController.text = s.label;
        _inputFocusNode.requestFocus();
      }
    }),
  );

  /// Câu Z đã học từ lần trước, chạy như khi gõ câu lệnh mẫu.
  Future<Plan?> _learned(String text, int session, bool enabled) async {
    final command = await PhraseBook.find(text);
    if (command == null) return null;
    return Planner.parse(command, session, DateTime.now(), enabled: enabled);
  }

  Future<bool> _routeActions(String text, {bool answering = false}) async {
    if (_working) return true;
    final revision = _session;
    final visible = _plan;
    setState(() => _working = true);
    try {
      final (enabled, stored) = await _slot.read();
      if (!mounted) return true;
      if (visible?.encode() != stored?.encode()) {
        _display(stored);
        setState(() => _voiceNotice = 'Thẻ đã đổi. Xem lại trước khi gửi.');
        return true;
      }
      if (stored?.busy == true) return true;
      final next =
          stored != null &&
              !stored.immediate &&
              (stored.steps.any((step) => step.editable && !step.separate) ||
                  !Planner.isLocalTask(text))
          ? (stored.copy()..touched())
          : null;
      final issue = next?.correct(text);
      // Thẻ "Mình hiểu là…" mà người dùng nói câu khác thì hiểu lại từ đầu.
      if (stored != null &&
          next != null &&
          (issue == null || stored.guess == null)) {
        if (issue != null) {
          setState(() => _voiceNotice = issue);
          return true;
        }
        if (!await _slot.swap(stored, next)) {
          await _stale();
          return true;
        }
        _display(next);
      } else {
        final snapshot = await widget.memoryRepository.readConversation(
          limit: 1,
        );
        if (!mounted) return true;
        if (revision != null && revision != snapshot.session) {
          await _loadHistory(
            keepHealthQuestion: mayAskHealth(text) && !_deskOn,
          );
          return true;
        }
        final session = snapshot.session;
        final previous = enabled ? stored : _transient;
        var plan = Planner.parse(
          text,
          session,
          DateTime.now(),
          enabled: enabled,
        );
        if (plan == null || plan.unclear) {
          plan =
              Planner.resume(previous, text, session, DateTime.now()) ??
              await _learned(text, session, enabled) ??
              plan;
          if (!mounted) return true;
        }
        final private = Planner.keepsLocal(text);
        if (plan != null && plan.unclear && private) {
          if (_offer(text)) return true;
        } else if (plan != null &&
            _questions.available &&
            !private &&
            !_deskOn &&
            (plan.unclear ||
                answering && plan.steps.any((s) => s.kind == Kind.unknown))) {
          plan = null;
        }
        if (_transient != null) setState(() => _transient = null);
        if (plan == null) {
          if (stored != null) {
            if (!await _slot.swap(stored, null)) {
              await _stale();
              return true;
            }
            _display(null);
          }
          return false;
        }
        if (plan.immediate) {
          final result = await _runner.runImmediate(
            plan,
            previous,
            enabled: enabled,
            lastMessageId: snapshot.lastInsertedId,
          );
          if (!mounted) return true;
          if (result == null) {
            await _stale();
            return true;
          }
          if (enabled) {
            _display(result);
          } else {
            setState(() => _transient = result);
          }
        } else {
          if (!enabled) {
            setState(() => _voiceNotice = 'Hãy gửi từng yêu cầu riêng.');
            return true;
          }
          await _runner.prepareTasks(plan);
          if (!await _slot.swap(stored, plan)) {
            await _stale();
            return true;
          }
          _display(plan);
          if (plan.steps.every((s) => s.readOnly)) {
            await _runner.run(plan, _display);
          }
        }
      }
      if (mounted) {
        if (_inputController.text.trim() == text) _inputController.clear();
        _inputFocusNode.unfocus();
        setState(() => _voiceNotice = '');
      }
      return true;
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _voiceNotice = 'Z chưa đọc được thẻ. Nội dung chưa gửi ra ngoài.',
        );
      }
      return true;
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  MemoryReply? _memoryReply;

  /// Nhớ, hỏi lại, quên: chạy trên máy, không vào lịch sử chat, không gọi AI.
  Future<void> _runMemory(MemoryCommand command, String text) async {
    setState(() => _working = true);
    try {
      final reply = await MemoryReply.run(SharedMemory.instance, command);
      if (!mounted) return;
      if (_inputController.text.trim() == text) _inputController.clear();
      _inputFocusNode.unfocus();
      setState(() {
        _memoryReply = reply;
        _voiceNotice = '';
      });
    } on SharedMemoryIssue catch (e) {
      if (mounted) setState(() => _voiceNotice = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _voiceNotice = 'Chưa mở được Điều Z nhớ. Hãy thử lại.');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _stale() async {
    final current = await _slot.read();
    if (!mounted) return;
    _display(current.$2);
    setState(() => _voiceNotice = 'Thẻ đã đổi, hãy kiểm tra lại.');
  }

  Future<void> _sendMessage([String? overrideText]) async {
    if (_isSending || _working || _draft.saving != null) return;
    if (_listening) _cancelVoice();
    _voiceHeard = '';
    final raw = overrideText ?? _inputController.text;
    final text = raw.trim();
    if (text.isEmpty) return;
    final asked = _choice;
    if (_memoryReply != null || _heldByDesk != null || asked != null) {
      setState(() {
        _memoryReply = null;
        _heldByDesk = null;
        _choice = null;
      });
    }
    final answering = asked != null && asked.ai ? asked.heard : null;
    if (answering != null && _dropChoice.hasMatch(text.toLowerCase())) {
      if (_inputController.text.trim() == text) _inputController.clear();
      return;
    }
    final originalSession = _session ?? _draft.session;
    if (originalSession != null && _session == null) {
      await _loadHistory();
      if (!mounted || originalSession != _session || _isSending || _working) {
        return;
      }
    }

    // A private command is consumed even if the app cannot accept it.
    if (privateNoteCommand(text) != null) {
      setState(() => _working = true);
      final openApp = widget.onOpenApp;
      var opened = false;
      try {
        opened = openApp == null
            ? await PrivateNoteHost.open(
                Navigator.of(context, rootNavigator: true),
                text,
                () => mounted && ModalRoute.of(context)?.isCurrent == true,
              )
            : await PrivateNoteHost.handoff(text, openApp);
      } catch (_) {
        // Never log a private draft or fall through to chat.
      }
      if (!mounted) return;
      final unchanged = _inputController.text.trim() == text;
      if (opened && unchanged) _inputController.clear();
      setState(() {
        _working = false;
        _voiceNotice = opened ? '' : 'Chưa mở được ghi chú riêng. Hãy mở khóa, kết thúc báo thức rồi thử lại.';
      });
      if (opened && openApp != null && unchanged) widget.onClose();
      return;
    }
    // Xét trước mọi phần khác, vì mã video có thể trông như số tiền hay lệnh.
    if (parseMusicCommand(text) case ('download', final link)) {
      await _download(raw, link, typed: overrideText == null);
      return;
    }
    final memory = MemoryCommand.parse(text);
    if (memory != null) {
      await _runMemory(memory, text);
      return;
    }
    if (manyYoutube(text)) {
      setState(() => _voiceNotice = 'Gửi từng link một để Z giao PC tải.');
      return;
    }
    // Có link nhưng còn chữ lạ, ví dụ tên bài. Hỏi lại chứ không tự tải.
    if (readYoutube(text)?.wanted == true && _offer(text)) return;
    if (_questions.available && Planner.forAi(text)) {
      await _askAi(raw);
      return;
    }
    final notice = Planner.localNotice(text);
    if (notice != null) {
      setState(() => _voiceNotice = notice);
      return;
    }
    if (await _routeActions(text, answering: answering != null) || !mounted) {
      return;
    }
    if (originalSession != null && originalSession != _session) return;
    if (overrideText == null && _inputController.text.trim() != text) return;
    final repository = widget.memoryRepository;
    HealthQuestion? health;
    if (Planner.createAlarm(text)) {
      setState(() => _working = true);
      try {
        final openApp = widget.onOpenApp;
        final time = Planner.alarmTime(text);
        final opened = openApp == null
            ? await PrivateNoteHost.openAlarm(
                Navigator.of(context, rootNavigator: true),
                () => mounted && ModalRoute.of(context)?.isCurrent == true,
                time: time,
              )
            : await PrivateNoteHost.handoffAlarm(openApp, time: time);
        if (!mounted) return;
        if (opened && openApp != null) widget.onClose();
        if (!opened) {
          setState(
            () => _voiceNotice =
                'Mở Báo thức → Thêm báo thức để chọn giờ và ngày lặp.',
          );
        }
      } catch (_) {
        if (mounted) {
          setState(
            () => _voiceNotice = 'Chưa mở được Báo thức. Lịch vẫn giữ nguyên.',
          );
        }
      } finally {
        if (mounted) setState(() => _working = false);
      }
      return;
    }
    if (!_deskOn && mayAskHealth(text)) {
      setState(() => _working = true);
      try {
        final snapshot = await repository.readConversation(limit: 10);
        if (!mounted) return;
        if (_session != null && snapshot.session != _session) {
          await _loadHistory(keepHealthQuestion: true);
          return;
        }
        if (!_deskOn) {
          health = healthQuestion(text, snapshot.messages, DateTime.now());
        }
      } catch (_) {
        if (mounted) {
          setState(
            () => _voiceNotice = 'Chưa kiểm tra được phiên Chat. Hãy thử lại.',
          );
        }
        return;
      } finally {
        if (mounted) setState(() => _working = false);
      }
      if (!mounted ||
          overrideText == null && _inputController.text.trim() != text) {
        return;
      }
    }
    final money = health == null ? MoneyCommand.parse(text) : null;
    // Có số tiền nhưng không rõ là khoản thu chi, mà lại giống lời nhắc.
    if (money?.action == 'home' &&
        !_namesMoney.hasMatch(text.toLowerCase()) &&
        Ideas.near(text).any((idea) => idea.use != IdeaUse.money) &&
        _offer(text)) {
      return;
    }
    if (money != null) {
      setState(() => _isSending = true);
      final opened = await openMoney(text);
      if (!mounted) return;
      if (opened && _inputController.text.trim() == text) {
        _inputController.clear();
      }
      setState(() {
        _isSending = false;
        _voiceNotice = opened
            ? ''
            : 'Không mở được MoneyFlow. Chưa gửi nội dung.';
      });
      return;
    }
    final voice = _voiceCommand(text);
    if (health != null || voice == null) {
      await _askAi(raw, health: health, answering: answering);
      return;
    }

    await _answerHere(raw, overrideText == null, voice);
  }

  /// Giao PC tải một link YouTube, qua hàng chuyển tệp có sẵn.
  Future<void> _download(String raw, String link, {required bool typed}) =>
      _answerHere(
        raw,
        typed,
        (_) => dispatchMusicCommand('download', link),
      );

  /// Lệnh Z làm ngay trên máy rồi ghi cả câu lẫn kết quả vào Chat.
  Future<void> _answerHere(
    String raw,
    bool typed,
    Future<AiResponse> Function(List<ChatMessage>) run,
  ) async {
    final text = raw.trim();
    final repository = widget.memoryRepository;
    _happyRevertTimer?.cancel();
    var saved = false;
    final draft = _draft;
    if (typed) {
      draft.saving = raw;
      draft.savingSession = _session;
    }

    setState(() {
      _voiceNotice = '';
      _isSending = true;
      _petMood = PetMood.thinking;
    });

    final requestId = ++_requestId;
    final displayedSession = _session;
    final bridge = widget.bridge;
    try {
      final snapshot = await repository.readConversation(limit: 10);
      if (!mounted || requestId != _requestId) return;
      if (displayedSession != null && snapshot.session != displayedSession) {
        await _loadHistory();
        return;
      }
      _session = snapshot.session;
      _bindDraft(snapshot.session);
      if (typed) draft.savingSession = snapshot.session;
      final user = await repository.insertMessageIfSession(
        ChatMessage.now(role: ChatRole.user, content: text),
        snapshot.session,
      );
      if (user == null) {
        if (mounted) await _loadHistory();
        return;
      }
      saved = true;
      if (typed) draft.finish(raw, true);
      if (mounted) await _loadHistory();
      ConversationEvents.changed();
      if (requestId != _requestId || _session != snapshot.session) return;
      if (mounted) widget.onChatUpdated?.call();
      if ((await repository.revision()).$1 != snapshot.session ||
          requestId != _requestId) {
        return;
      }
      final reply = await run(snapshot.messages);
      final stored = await repository.insertMessageIfSession(
        ChatMessage.now(
          role: ChatRole.model,
          content: reply.text,
          modelUsed: localModel,
        ),
        snapshot.session,
      );
      if (stored != null) {
        ConversationEvents.changed();
        if (mounted) {
          widget.onChatUpdated?.call();
        } else {
          await bridge?.send(
            OverlayMessage.now(type: OverlayMessageType.chatUpdated),
          );
        }
      }
      if (!mounted || requestId != _requestId) return;
      await _loadHistory();
      if (!mounted || requestId != _requestId) return;
      setState(() {
        if (_deskOn || (_plan ?? _transient) != null) {
          // Danh sách tin đang bị che nên báo kết quả ngay dưới ô nhập.
          _voiceNotice = reply.text;
        } else if (stored != null && reply.isError) {
          _voiceNotice = _noReply;
        }
        _petMood = stored == null || reply.isError
            ? PetMood.idle
            : PetMood.happy;
      });
      _happyRevertTimer = Timer(const Duration(seconds: 3), () {
        if (mounted && !_isSending) setState(() => _petMood = PetMood.idle);
      });
    } catch (_) {
      if (mounted && requestId == _requestId) {
        setState(() {
          _petMood = PetMood.idle;
          _voiceNotice = saved ? _noReply : _notSaved;
        });
      }
    } finally {
      if (!saved && typed) draft.finish(raw, false);
      if (mounted && requestId == _requestId) {
        setState(() => _isSending = false);
      }
    }
  }

  /// Câu Z không tự làm được, hoặc câu hỏi sức khỏe. Hỏi xong mới lưu, nên lỗi
  /// hay mất mạng thì câu trở lại ô nhập.
  Future<void> _askAi(
    String raw, {
    HealthQuestion? health,
    String? answering,
    bool phoneOnly = false,
  }) async {
    final text = raw.trim();
    if (_isSending || _draft.saving != null) return;
    if (health == null) {
      final reason = _deskOn
          ? 'Chưa gửi nội dung. Đóng phần Z Desk để hỏi Z, hoặc mở Trợ lý Z Desk để giao báo cáo.'
          : !_questions.available
          ? 'Z chưa nhận diện được lệnh. Bạn có thể sửa nội dung trong ô nhập.'
          : Planner.keepsLocal(text)
          ? ChatQuestion.keptLocal
          : null;
      if (reason != null) {
        if (_deskOn || !_offer(text)) setState(() => _voiceNotice = reason);
        return;
      }
    }

    _happyRevertTimer?.cancel();
    final draft = _draft, bridge = widget.bridge;
    final onChatUpdated = widget.onChatUpdated;
    final requestId = ++_requestId;
    final token = Object();
    draft
      ..saving = raw
      ..savingSession = _session
      ..asking = token;
    if (_inputController.text == raw) _inputController.clear();
    setState(() {
      _voiceNotice = '';
      _heldByDesk = null;
      _askMemory = null;
      _keptMemory = null;
      _askingLabel = _askingAi;
      _isSending = true;
      _petMood = PetMood.thinking;
    });
    _scrollToBottom();

    AiResponse? reply;
    JudgedMemory? askMemory;
    ChatAnswer? answer;
    var saved = false;
    try {
      answer = await _questions.ask(
        text,
        answering: answering,
        health: health,
        phoneOnly: phoneOnly,
        // Đóng khung chat vẫn chờ tiếp. Bấm Dừng thì thôi.
        live: () async => identical(draft.asking, token),
        onRoute: (modelUsed) {
          if (mounted && requestId == _requestId) {
            setState(() => _onRoute(modelUsed));
          }
        },
      );
      reply = answer.response;
      saved = answer.saved;
      askMemory = answer.ask;
    } catch (_) {
      // Báo chung ở dưới, không ghi nội dung câu hỏi ra nhật ký.
    }
    if (identical(draft.asking, token)) {
      if (saved) {
        draft.finish(raw, true);
      } else {
        draft.giveBack(
          raw,
          reply?.isError == true ? reply!.text : _notSaved,
          desk: reply?.errorCode == deskNoReply,
        );
      }
    }
    if (saved) {
      if (mounted) {
        onChatUpdated?.call();
        await _loadHistory();
      } else {
        await bridge?.send(
          OverlayMessage.now(type: OverlayMessageType.chatUpdated),
        );
      }
    }
    if (!mounted || requestId != _requestId) return;
    setState(() {
      _isSending = false;
      _askMemory = askMemory;
      _petMood = saved ? PetMood.happy : PetMood.idle;
    });
    if (answer?.plan case final Plan plan when saved) _display(plan);
    if (health == null) _afterAsking(text, answer, answering);
    // Thẻ hỏi chiếm chỗ của danh sách, nên kéo lại xuống câu trả lời.
    if (askMemory != null || _choice != null) _scrollToBottom();
    _happyRevertTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && !_isSending) setState(() => _petMood = PetMood.idle);
    });
  }

  void _stopAsking() {
    final raw = _draft.saving;
    if (!_waitingAi || raw == null) return;
    _requestId++;
    setState(() {
      _isSending = false;
      _petMood = PetMood.idle;
    });
    _draft.giveBack(raw, 'Đã dừng chờ AI.');
  }

  /// Câu hỏi lại kèm nút chọn. Chỉ ở RAM, gửi câu khác là bỏ.
  _Choice? _choice;
  static final _choiceStyle = TextButton.styleFrom(
    visualDensity: VisualDensity.compact,
  );
  static final _dropChoice = RegExp(
    r'^(?:thôi|hủy|huỷ|bỏ qua|không|không cần|để sau)(?: nhé| nha| đi)?[.!]?$',
  );

  /// AI hỏi lại thì hiện các lựa chọn của nó. Không hỏi được AI, hoặc AI cũng
  /// không hiểu, thì gợi ý vài việc gần giống.
  void _afterAsking(String text, ChatAnswer? answer, String? answering) {
    final heard = answering == null ? text : '$answering · $text';
    final saved = answer?.saved ?? false;
    switch (answer?.guess) {
      case GuessAsk(:final question, :final choices) when saved:
        setState(
          () => _choice = _Choice(
            question,
            [for (final c in choices) (label: c, text: c, use: IdeaUse.run)],
            heard: heard,
            learn: answering == null,
            ai: true,
          ),
        );
      case GuessNone():
        _offer(text);
      case GuessDo() || GuessAsk():
        break;
      case null:
        // Câu đã trở lại ô nhập, lý do vẫn hiện ở dưới.
        if (answer == null || answer.response.isError) _offer(text);
    }
  }

  static final _namesMoney = RegExp('moneyflow|tài chính|thu chi|công nợ');

  bool _offer(String text) {
    final ideas = Ideas.near(text);
    if (ideas.isEmpty) return false;
    final private = Planner.keepsLocal(text);
    setState(
      () => _choice = _Choice(
        ideas.first.use == IdeaUse.download
            ? Ideas.aboutLink
            : private
            ? Ideas.localChoice
            : Ideas.nearby,
        ideas,
        heard: text,
        learn: !private,
      ),
    );
    return true;
  }

  Future<void> _pick(_Choice choice, Idea idea) async {
    if (_working || _isSending) return;
    if (idea.use == IdeaUse.money) {
      if (!await openMoney() && mounted) {
        setState(() => _voiceNotice = 'Không mở được MoneyFlow.');
      }
      return;
    }
    if (idea.use == IdeaUse.download) {
      if (_inputController.text.trim() == choice.heard) {
        _inputController.clear();
      }
      setState(() => _choice = null);
      await _sendMessage(idea.text);
      return;
    }
    if (idea.use == IdeaUse.fill) {
      _inputController.value = TextEditingValue(
        text: idea.text,
        selection: TextSelection.collapsed(offset: idea.text.length),
      );
      _inputFocusNode.requestFocus();
      setState(() => _choice = null);
      return;
    }
    await _perform(() async {
      final plan = await _runner.propose(
        idea.text,
        heard: choice.heard,
        learn: choice.learn,
      );
      if (!mounted) return;
      if (plan == null) {
        setState(
          () => _voiceNotice =
              'Đang có thẻ khác chờ, hoặc đang tắt Tách lệnh trong Mini Chat.',
        );
        return;
      }
      if (_inputController.text.trim() == choice.heard) {
        _inputController.clear();
      }
      _inputFocusNode.unfocus();
      _display(plan);
      setState(() => _choice = null);
    });
  }

  /// Điều Z hỏi trước khi nhớ, và mã sau khi người dùng bấm Nhớ. Chỉ ở RAM.
  JudgedMemory? _askMemory;
  String? _keptMemory;

  Future<void> _keepMemory(JudgedMemory asked) async {
    try {
      final item = await SharedMemory.instance.add(
        asked.text,
        kind: asked.kind,
      );
      if (!mounted) return;
      setState(() {
        _askMemory = null;
        _keptMemory = item.id;
      });
    } on SharedMemoryIssue catch (e) {
      if (mounted) setState(() => _voiceNotice = e.message);
    }
  }

  /// Chuyển vài lượt gần nhất sang trang Trò chuyện của Z Desk.
  Future<void> _sendTalk() async {
    final memory = SharedMemory.instance;
    var notice = 'Chưa chuyển được. Hãy thử lại.';
    try {
      final snapshot = await widget.memoryRepository.readConversation();
      final turns = pickTalk(talkExchangesOf(snapshot.messages), memory.now());
      if (turns.isEmpty) {
        notice =
            'Chưa có lượt hỏi AI nào chuyển được trong 12 giờ qua. Tin về tiền bạc và sức khỏe không đi theo.';
      } else {
        await memory.sendTalk(turns);
        notice =
            'Đã chuyển ${turns.length ~/ 2} lượt gần nhất. Trên PC, mở Z Desk, trang Trò chuyện rồi bấm Tiếp tục.';
      }
    } catch (_) {
      // Báo chung ở trên, không ghi nội dung chat ra nhật ký.
    }
    if (mounted) setState(() => _voiceNotice = notice);
  }

  Future<void> _takeTalk(Talk talk, {required bool accept}) async {
    try {
      final taken = await SharedMemory.instance.takeTalk(talk.id);
      if (taken == null || !accept) return;
      final repository = widget.memoryRepository;
      final session = (await repository.forReply()).session;
      for (final turn in taken.turns) {
        await repository.insertMessageIfSession(
          ChatMessage.now(
            role: turn.user ? ChatRole.user : ChatRole.model,
            content: turn.text,
            modelUsed: turn.user ? null : deskModel,
          ),
          session,
        );
      }
      ConversationEvents.changed();
      await widget.bridge?.send(
        OverlayMessage.now(type: OverlayMessageType.chatUpdated),
      );
      if (mounted) await _loadHistory();
    } catch (_) {
      if (mounted) {
        setState(() => _voiceNotice = 'Chưa mở được chuyện từ PC. Hãy thử lại.');
      }
    }
  }

  Widget _talkCard(MiniChatPalette palette) => ListenableBuilder(
    listenable: SharedMemory.instance,
    builder: (context, _) {
      final talk = SharedMemory.instance.inbox;
      if (talk == null) return const SizedBox.shrink();
      final first = talk.turns[talk.turns.length - 2].text;
      return _noteCard(
        palette,
        key: const Key('talk-inbox'),
        text: 'Tiếp chuyện từ PC: “$first”',
        actions: [
          TextButton(
            onPressed: () => unawaited(_takeTalk(talk, accept: false)),
            child: const Text('Bỏ qua'),
          ),
          TextButton(
            onPressed: () => unawaited(_takeTalk(talk, accept: true)),
            child: const Text('Tiếp tục'),
          ),
        ],
      );
    },
  );

  Widget _noteCard(
    MiniChatPalette palette, {
    required Key key,
    required String text,
    required List<Widget> actions,
  }) => Container(
    key: key,
    margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
    padding: const EdgeInsets.fromLTRB(12, 8, 6, 0),
    decoration: BoxDecoration(
      color: palette.petBubbleBg,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: palette.petBubbleBorder),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          text,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: palette.petBubbleText, fontSize: 13),
        ),
        Wrap(alignment: WrapAlignment.end, children: actions),
      ],
    ),
  );

  Future<void> _showUsedMemories(List<String> ids) async {
    final reply = await MemoryReply.used(SharedMemory.instance, ids);
    if (mounted) setState(() => _memoryReply = reply);
  }

  Future<void> _clearConversation() async {
    setState(_cancelVoice);
    await ConversationEvents.clear(
      widget.memoryRepository,
      bridge: widget.bridge,
    );
    await _loadHistory();
    widget.onChatUpdated?.call();
  }

  Future<void> _openApp() async {
    if (_openingApp) return;
    _openingApp = true;
    try {
      if (await widget.onOpenApp!() && mounted) widget.onClose();
    } catch (_) {
    } finally {
      _openingApp = false;
    }
  }

  void _onChipTapped(String rawChip) {
    final trimmed = rawChip.trim();
    if (trimmed.isEmpty) return;
    final prefill = '$trimmed ';
    _inputController.value = TextEditingValue(
      text: prefill,
      selection: TextSelection.collapsed(offset: prefill.length),
    );
    _inputFocusNode.requestFocus();
  }

  static String _chipLabel(String rawChip) {
    final trimmed = rawChip.trim();
    if (trimmed.endsWith(':')) {
      final withoutColon = trimmed.substring(0, trimmed.length - 1).trim();
      if (withoutColon.isNotEmpty) return withoutColon;
    }
    return trimmed;
  }

  Future<void> _copyReply(int index, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _copiedResetTimer?.cancel();
    setState(() => _copiedMessageIndex = index);
    _copiedResetTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() => _copiedMessageIndex = null);
      }
    });
  }

  @override
  void dispose() {
    // Also restore the window before the pending listen returns.
    _cancelVoice();
    WidgetsBinding.instance.removeObserver(this);
    _happyRevertTimer?.cancel();
    _copiedResetTimer?.cancel();
    if (_draft.refresh == _settleDraft) _draft.refresh = null;
    _inputController.removeListener(_onInputChanged);
    _historyPoll?.cancel();
    unawaited(_localChanges?.cancel());
    unawaited(_remoteChanges?.cancel());
    _desk
      ?..removeListener(_onDeskChanged)
      ..dispose();
    if (widget.draftController == null) _inputController.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = MiniChatPalette.of(context);
    final tokens = PetServeTokens.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final petRenderer =
        widget.petRendererBuilder?.call(_peekPetSize) ??
        const AnimatedPetRenderer(size: _peekPetSize);
    final avatarTap = widget.onAvatarTap;

    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: _topOverflow),
          child: Container(
            decoration: BoxDecoration(
              color: palette.cardBackground,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: palette.cardBorder, width: 1),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: <Widget>[
                _buildHeader(palette, tokens),
                Divider(height: 1, thickness: 1, color: palette.cardBorder),
                if (!_deskOn) _talkCard(palette),
                Expanded(
                  child: _memoryReply != null
                      ? MemoryReplyCard(
                          key: ObjectKey(_memoryReply),
                          memory: SharedMemory.instance,
                          reply: _memoryReply!,
                          onClose: () => setState(() => _memoryReply = null),
                          onOpen: widget.onOpenApp != null
                              ? null
                              : () => unawaited(
                                  Navigator.of(context, rootNavigator: true)
                                      .push<void>(
                                        SharedMemoryScreen.route(
                                          SharedMemory.instance,
                                        ),
                                      ),
                                ),
                        )
                      : (_plan ?? _transient) != null
                      ? _actionCard((_plan ?? _transient)!)
                      : _deskOn
                      ? _assistants
                            ? DeskAssistants(
                                draft: _reportDraft,
                                call: assistantCall(
                                  _desk!.api.client,
                                  _desk!.peer!,
                                ),
                                onBack: () =>
                                    setState(() => _assistants = false),
                              )
                            : DeskJobPane(
                                controller: _desk!,
                                onAssistants: () {
                                  if (_listening ||
                                      _commands ||
                                      _isSending ||
                                      _working) {
                                    return;
                                  }
                                  FocusScope.of(context).unfocus();
                                  setState(() => _assistants = true);
                                },
                              )
                      : _buildMessagesList(palette, tokens, reduceMotion),
                ),
                if (!_commands &&
                    widget.showQuickChips &&
                    _askMemory == null &&
                    _choice == null &&
                    !_deskOn &&
                    _plan == null &&
                    _transient == null)
                  AnimatedSize(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    curve: Curves.easeOutCubic,
                    child: _hasInputText
                        ? const SizedBox.shrink()
                        : AnimatedOpacity(
                            opacity: _hasInputText ? 0 : 1,
                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 140),
                            child: _buildQuickChips(palette),
                          ),
                  ),
                if (_draft.held.isNotEmpty) _heldDraft(),
                if (_choice case final _Choice choice
                    when choice.ideas.isNotEmpty)
                  // Khung nhỏ hoặc đang mở bàn phím thì cuộn trong thẻ.
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 190),
                    child: SingleChildScrollView(
                      child: _noteCard(
                        palette,
                        key: const Key('guess-choices'),
                        text: choice.question,
                        actions: [
                          for (final idea in choice.ideas)
                            TextButton(
                              style: _choiceStyle,
                              onPressed: () => unawaited(_pick(choice, idea)),
                              child: Text(
                                idea.label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          TextButton(
                            style: _choiceStyle,
                            onPressed: () => setState(() => _choice = null),
                            child: const Text('Bỏ qua'),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_askMemory case final JudgedMemory asked)
                  _noteCard(
                    palette,
                    key: const Key('ask-memory'),
                    text: 'Z nhớ điều này nhé? “${asked.text}”',
                    actions: [
                      TextButton(
                        onPressed: () => setState(() => _askMemory = null),
                        child: const Text('Thôi'),
                      ),
                      TextButton(
                        onPressed: () => unawaited(_keepMemory(asked)),
                        child: const Text('Nhớ'),
                      ),
                    ],
                  ),
                if (_keptMemory case final String id)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: AutoMemoryLine(
                      key: ValueKey(id),
                      memory: SharedMemory.instance,
                      id: id,
                    ),
                  ),
                // An unknown command is already in the input, ready to edit.
                if (_voiceNotice.isNotEmpty &&
                    _voiceHeard.isNotEmpty &&
                    _voiceHeard != _inputController.text)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      'Z nghe: “$_voiceHeard”',
                      key: const Key('voice-heard'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                if (_voiceNotice.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      _voiceNotice,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
                if (_heldByDesk case final String question)
                  TextButton(
                    key: const Key('ask-phone-ai'),
                    onPressed: _isSending
                        ? null
                        : () => unawaited(_askAi(question, phoneOnly: true)),
                    child: const Text('Hỏi AI trên điện thoại'),
                  ),
                if (!_deskOn || !_assistants) _buildInputBar(palette),
              ],
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 10,
          child: Semantics(
            button: avatarTap != null,
            label: avatarTap == null ? null : 'Phóng chat toàn màn hình',
            child: GestureDetector(
              key: const Key('mini_chat_avatar'),
              behavior: HitTestBehavior.opaque,
              onTap: avatarTap,
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: SizedBox(
                    width: _peekPetSize,
                    height: _peekPetSize,
                    child: petRenderer.build(context, PetState(mood: _petMood)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(MiniChatPalette palette, PetServeTokens tokens) {
    final statusLabel = (_plan ?? _transient) != null
        ? 'Tại máy'
        : _deskOn
        ? (_assistants ? 'Trợ lý Z Desk' : 'Lịch sử Z Desk')
        : _waitingAi
        ? _askingLabel
        : _isSending
        ? 'Đang xử lý…'
        : 'Sẵn sàng';
    final canDrag =
        widget.onHeaderPanStart != null ||
        widget.onHeaderPanUpdate != null ||
        widget.onHeaderPanEnd != null;

    final titleArea = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          'PetServe • Z',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          children: <Widget>[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: _isSending ? tokens.accent : tokens.success,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.bolt_rounded,
              size: 13,
              color: _isSending ? tokens.accentText : tokens.success,
            ),
            const SizedBox(width: 2),
            Expanded(
              child: Text(
                statusLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ],
    );

    final headerContent = canDrag
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(left: 42, bottom: 4),
                child: Container(
                  width: 34,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.cardBorder,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              titleArea,
            ],
          )
        : titleArea;

    return Padding(
      padding: EdgeInsets.fromLTRB(88, canDrag ? 6 : 10, 10, 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: canDrag
                ? GestureDetector(
                    key: const Key('mini_chat_drag_handle'),
                    behavior: HitTestBehavior.opaque,
                    onPanStart: widget.onHeaderPanStart,
                    onPanUpdate: widget.onHeaderPanUpdate,
                    onPanEnd: widget.onHeaderPanEnd,
                    onPanCancel: widget.onHeaderPanCancel,
                    child: headerContent,
                  )
                : headerContent,
          ),
          if (_desk?.available ?? false) ...<Widget>[
            const SizedBox(width: 6),
            _HeaderIconButton(
              key: const Key('mini_chat_desk_toggle'),
              icon: Icons.computer_rounded,
              tooltip: _deskOn ? 'Đóng Z Desk' : 'Lịch sử và Trợ lý Z Desk',
              selected: _deskOn,
              backgroundColor: _deskOn ? tokens.accent : palette.iconButtonBg,
              iconColor: _deskOn ? Colors.white : palette.textPrimary,
              onPressed: () {
                if (_commands) setState(_cancelVoice);
                _assistants = false;
                unawaited(_desk!.setEnabled(!_deskOn));
              },
            ),
          ],
          const SizedBox(width: 6),
          PopupMenuButton<String>(
            key: const Key('mini_chat_menu'),
            tooltip: 'Tùy chọn hội thoại',
            icon: Icon(Icons.more_vert, color: palette.textSecondary),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 160),
            onSelected: (value) {
              if (value == 'voiceMode') {
                unawaited(_refreshVoiceSettings(choose: true));
              }
              if (value == 'talk') unawaited(_sendTalk());
              if (value == 'open') unawaited(_openApp());
              if (value == 'clear') unawaited(_clearConversation());
            },
            onOpened: () {
              if (_commands) setState(_cancelVoice);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'voiceMode',
                child: Text('Chế độ mic'),
              ),
              if (_messages.isNotEmpty)
                const PopupMenuItem(
                  value: 'talk',
                  child: Text('Tiếp chuyện trên PC'),
                ),
              if (widget.onOpenApp != null)
                const PopupMenuItem(value: 'open', child: Text('Vào app')),
              const PopupMenuItem(
                value: 'clear',
                child: Text('Bắt đầu hội thoại mới'),
              ),
            ],
          ),
          const SizedBox(width: 6),
          _HeaderIconButton(
            icon: Icons.close_rounded,
            tooltip: 'Thu gọn khung chat',
            backgroundColor: palette.iconButtonBg,
            iconColor: palette.textPrimary,
            onPressed: widget.onClose,
          ),
        ],
      ),
    );
  }

  Widget _buildMessagesList(
    MiniChatPalette palette,
    PetServeTokens tokens,
    bool reduceMotion,
  ) {
    if (_isLoadingHistory) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.2),
        ),
      );
    }

    if (_messages.isEmpty && !_isSending && !_waitingAi) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tokens.accentSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 22,
                  color: tokens.accentText,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Chào bạn! Mình là Z.\nBạn cứ hỏi, nhắc việc, đếm ngược hoặc xem số bước chân.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Câu đang hỏi AI chưa vào lịch sử, nên hiện tạm ở cuối.
    final pending = _waitingAi ? _draft.saving : null;
    final shown = [
      ..._messages,
      if (pending != null)
        ChatMessage.now(role: ChatRole.user, content: pending.trim()),
    ];
    final itemCount =
        shown.length + (_isSending || pending != null ? 1 : 0);
    return ListView.builder(
      controller: _scrollController,
      padding: EdgeInsets.fromLTRB(12, 10, 12, widget.showQuickChips ? 8 : 4),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        if (index >= shown.length) {
          return _buildThinkingBubble(palette);
        }
        final message = shown[index];
        final isUser = message.role == ChatRole.user;
        return _buildMessageBubble(
          palette: palette,
          tokens: tokens,
          reduceMotion: reduceMotion,
          message: message,
          index: index,
          isUser: isUser,
        );
      },
    );
  }

  Widget _buildMessageBubble({
    required MiniChatPalette palette,
    required PetServeTokens tokens,
    required bool reduceMotion,
    required ChatMessage message,
    required int index,
    required bool isUser,
  }) {
    final copied = _copiedMessageIndex == index;
    final used = isUser ? const <String>[] : usedMemories(message);
    final remembered = isUser ? null : savedMemory(message);
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        constraints: const BoxConstraints(maxWidth: 248),
        padding: isUser
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 9)
            : const EdgeInsets.fromLTRB(12, 9, 10, 6),
        decoration: BoxDecoration(
          color: isUser ? palette.userBubbleBg : palette.petBubbleBg,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(isUser ? 14 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 14),
          ),
          border: isUser
              ? null
              : Border.all(color: palette.petBubbleBorder, width: 1),
        ),
        child: isUser
            ? Text(
                message.content,
                style: TextStyle(
                  color: palette.userBubbleText,
                  fontSize: 13.5,
                  height: 1.38,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    message.content,
                    style: TextStyle(
                      color: palette.petBubbleText,
                      fontSize: 13.5,
                      height: 1.38,
                    ),
                  ),
                  if (message.private && message.sentNote != null)
                    SentNote(message.sentNote!),
                  if (remembered != null)
                    AutoMemoryLine(
                      key: ValueKey('auto-$remembered'),
                      memory: SharedMemory.instance,
                      id: remembered,
                    ),
                  if (used.isNotEmpty)
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        alignment: Alignment.centerLeft,
                      ),
                      onPressed: () => unawaited(_showUsedMemories(used)),
                      child: Text(
                        'Dùng ${used.length} điều Z nhớ ›',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          routeLabel(message.modelUsed),
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: 'Sao chép câu trả lời',
                        child: InkWell(
                          onTap: () => _copyReply(index, message.content),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: AnimatedSwitcher(
                              duration: reduceMotion
                                  ? Duration.zero
                                  : const Duration(milliseconds: 150),
                              child: Icon(
                                copied
                                    ? Icons.check_rounded
                                    : Icons.copy_rounded,
                                key: ValueKey<bool>(copied),
                                size: 14,
                                color: copied
                                    ? tokens.success
                                    : palette.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildThinkingBubble(MiniChatPalette palette) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: palette.petBubbleBg,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(14),
            topRight: Radius.circular(14),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(14),
          ),
          border: Border.all(color: palette.petBubbleBorder, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: palette.sendButtonBg,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _waitingAi ? _askingLabel : 'Z đang nghĩ...',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 13.5,
                  height: 1.35,
                ),
              ),
            ),
            if (_waitingAi)
              TextButton(
                key: const Key('stop-asking'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _stopAsking,
                child: const Text('Dừng'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickChips(MiniChatPalette palette) {
    final chips = [
      healthPrefix,
      for (final chip in _effectiveQuickChips)
        if (chip.trim() != healthPrefix) chip,
    ];
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        itemCount: chips.length,
        separatorBuilder: (context, index) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final rawChip = chips[index];
          return ActionChip(
            label: Text(
              rawChip == healthPrefix ? rawChip : _chipLabel(rawChip),
              style: TextStyle(
                color: palette.chipText,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            shape: const StadiumBorder(),
            backgroundColor: palette.chipBg,
            side: BorderSide(color: palette.chipBorder, width: 1),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            onPressed: _isSending ? null : () => _onChipTapped(rawChip),
          );
        },
      ),
    );
  }

  Widget _heldDraft() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Row(
      children: [
        const Expanded(
          child: Text(
            'Nháp chưa gửi',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        IconButton(
          tooltip: 'Sao chép nháp',
          icon: const Icon(Icons.copy, size: 18),
          onPressed: () async {
            try {
              await Clipboard.setData(ClipboardData(text: _draft.held.first));
              if (mounted) setState(() => _voiceNotice = 'Đã sao chép nháp.');
            } catch (_) {
              if (mounted) {
                setState(() => _voiceNotice = 'Chưa sao chép được nháp.');
              }
            }
          },
        ),
        IconButton(
          tooltip: 'Bỏ nháp',
          icon: const Icon(Icons.close, size: 18),
          onPressed: () => setState(() {
            _draft.held.removeAt(0);
            _voiceNotice = '';
          }),
        ),
      ],
    ),
  );

  Widget _buildInputBar(MiniChatPalette palette) {
    return Padding(
      padding: EdgeInsets.fromLTRB(10, widget.showQuickChips ? 6 : 4, 10, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Expanded(
            child: TextField(
              controller: _inputController,
              focusNode: _inputFocusNode,
              onChanged: (_) {
                if (_commands || _listening || _voiceNotice.isNotEmpty) {
                  setState(() {
                    _cancelVoice();
                    _voiceNotice = '';
                    _heldByDesk = null;
                  });
                }
              },
              minLines: 1,
              maxLines: 3,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => unawaited(_sendMessage()),
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 13.5,
                height: 1.35,
              ),
              decoration: InputDecoration(
                suffixIcon: IconButton(
                  tooltip: _commands
                      ? 'Dừng phiên nói'
                      : _listening
                      ? 'Hủy nhận giọng'
                      : _hasInputText ||
                            _voiceSettings.mode == VoiceMode.dictate
                      ? 'Nói với Z'
                      : 'Nói với Z · ${_voiceSettings.mode.label}',
                  onPressed: _isSending ? null : _listen,
                  icon: Icon(
                    _commands
                        ? Icons.stop_circle_outlined
                        : _listening
                        ? Icons.mic_off
                        : _hasInputText
                        ? Icons.mic_none
                        : _voiceSettings.mode.icon,
                    size: 21,
                  ),
                ),
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 40,
                  minHeight: 40,
                ),
                prefixIcon: widget.onGeminiTap == null
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(left: 3, right: 3),
                        child: GeminiLaunchButton(
                          key: const Key('mini_chat_gemini'),
                          onPressed: widget.onGeminiTap!,
                        ),
                      ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 40,
                  minHeight: 34,
                ),
                hintText: _plan?.immediate == false
                    ? 'Sửa yêu cầu…'
                    : _deskOn
                    ? 'Z không tự gửi nội dung cho PC'
                    : 'Nhắn gì cho Z...',
                hintStyle: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 13.5,
                ),
                filled: true,
                fillColor: palette.inputBg,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(color: palette.inputBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(color: palette.inputBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(
                    color: palette.sendButtonBg,
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Gửi tin nhắn',
            child: Material(
              color: palette.sendButtonBg,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _isSending || (_desk?.busy ?? false)
                    ? null
                    : () => unawaited(_sendMessage()),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(
                    Icons.arrow_upward_rounded,
                    size: 20,
                    color: palette.sendButtonIcon,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    super.key,
    this.selected,
    required this.icon,
    required this.tooltip,
    required this.backgroundColor,
    required this.iconColor,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final Color backgroundColor;
  final Color iconColor;
  final VoidCallback onPressed;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: selected,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: onPressed,
            child: SizedBox(
              width: 32,
              height: 32,
              child: Icon(icon, size: 17, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}
