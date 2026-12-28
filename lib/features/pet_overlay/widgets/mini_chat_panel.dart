import '../../actions/plan.dart';
import '../../actions/coordinator.dart';
import '../../actions/action_card.dart';

import 'package:moneyflow/command.dart';

import '../../money.dart';
import '../../personal_memory/personal_memory_screen.dart';
import '../../personal_memory/private_note_host.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/bridge/overlay_bridge.dart';
import '../../../core/bridge/overlay_message.dart';
import '../../health/health_chat.dart';
import '../../health/health_chat_widgets.dart';
import '../../health/health_question.dart';
import '../../memory/conversation_events.dart';
import '../../music/music_commands.dart';
import '../../memory/interpreter_mode.dart';
import '../voice_input.dart';
import '../voice_mode.dart';
import '../voice_session.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../../ai_brain/models/ai_response.dart';
import '../../ai_brain/ai_brain_provider.dart';
import '../../ai_brain/ai_config.dart';
import '../../memory/memory_repository.dart';
import '../../memory/models/chat_message.dart';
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

  void finish(String raw, bool saved) {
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

class _MiniChatPanelState extends State<MiniChatPanel>
    with WidgetsBindingObserver {
  static const double _peekPetSize = 76;
  static const double _topOverflow = 28;

  List<String> get _effectiveQuickChips {
    final custom = widget.quickChips;
    if (custom != null && custom.isNotEmpty) {
      return custom;
    }
    return AiConfig.defaultQuickChips;
  }

  late final TextEditingController _inputController =
      widget.draftController ?? TextEditingController();
  late final _draft = _DraftState.of(_inputController);
  static const _notSaved = 'Chưa lưu được tin. Bạn có thể thử lại.';
  static const _noReply = 'Tin đã lưu trên máy. Z chưa trả lời được.';

  void _settleDraft() {
    final confirmed = _draft.confirmed;
    final failed = _draft.failure;
    _draft.confirmed = null;
    _draft.failure = null;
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
        (confirmed != null || failed != null || _draft.held.isNotEmpty)) {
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
  String _voiceNotice = '';
  DeskJobController? _desk;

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
      _voiceNotice = '';
    });
    try {
      final snapshot = await widget.memoryRepository.readConversation(limit: 0);
      final settings = await VoiceSettings.load();
      if (!mounted || token != _voiceRequest) return;
      setState(() => _voiceSettings = settings);
      if (!dictate &&
          settings.mode != VoiceMode.dictate &&
          draft.text.isEmpty &&
          snapshot.interpreter == null &&
          _confirmation == null) {
        await _commandLoop(token, settings.mode, (
          snapshot.session,
          snapshot.lastInsertedId,
        ));
        return;
      }
      final locale = await VoiceInput.microphoneLanguage(
        interpreting: snapshot.interpreter != null,
      );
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

  Future<AiResponse?> _voiceCommand(
    String text,
    List<ChatMessage> history, {
    required bool interpreting,
  }) async {
    final command = InterpreterMode.command(text)
        .toLowerCase()
        .replaceFirst(RegExp(r'[.!?]+$'), '');
    if (command == 'dừng đọc' || command == 'ngừng đọc') {
      _readingRequest++;
      _reading = false;
      await VoiceInput.release('stopSpeaking');
      return const AiResponse(text: 'Đã dừng đọc.');
    }
    final speed = {
      'đọc chậm hơn': 0.8,
      'đọc nhanh hơn': 1.2,
      'đọc tốc độ bình thường': 1.0,
    }[command];
    if (speed != null) {
      await (await SharedPreferences.getInstance()).setDouble(
        'voice.rate',
        speed,
      );
      return const AiResponse(text: 'Đã đổi tốc độ đọc.');
    }
    final read = RegExp(
      r'^(?:đọc lại|đọc câu trả lời|đọc to câu trả lời vừa rồi)(?: bằng tiếng (.+))?$',
    ).firstMatch(command);
    if (read != null) {
      final target = read.group(1);
      if (target != null && !VoiceInput.languages.containsKey(target)) {
        return const AiResponse(
          text: 'Z chưa có lựa chọn giọng đọc cho ngôn ngữ đó.',
        );
      }
      final previous = history
          .where(
            (m) => m.role == ChatRole.model && m.modelUsed != 'petserve.local',
          )
          .lastOrNull;
      if (previous == null) {
        return const AiResponse(text: 'Chưa có câu trả lời để đọc.');
      }
      unawaited(_readAloud(previous.content, VoiceInput.languages[target]));
      return const AiResponse(text: 'Đã yêu cầu đọc câu trả lời.');
    }
    final match = RegExp(r'^(?:nghe|nhận giọng|chuyển mic sang) tiếng (.+)$')
        .firstMatch(command);
    if (match != null) {
      final name = match.group(1)!;
      final code = VoiceInput.languages[name];
      if (!interpreting) {
        return const AiResponse(
          text: 'Mic luôn nghe tiếng Việt. Bật phiên dịch để đổi ngôn ngữ mic.',
        );
      }
      if (code == null) {
        return const AiResponse(
          text: 'Z chưa có lựa chọn mic cho ngôn ngữ đó.',
        );
      }
      final ok = await (await SharedPreferences.getInstance()).setString(
        'voice.language',
        code,
      );
      return AiResponse(
        text: ok
            ? 'Khi phiên dịch, mic sẽ nghe tiếng $name nếu Google có gói nhận giọng.'
            : 'Chưa lưu được ngôn ngữ.',
      );
    }
    if (command == 'bật giữ pet để nói' || command == 'tắt giữ pet để nói') {
      return const AiResponse(
        text: 'Giữ Z giờ mở menu nhanh. Bấm Nói trong menu để nói với Z.',
      );
    }
    return null;
  }

  Completer<bool>? _confirmation;
  String _proposal = '';

  void _answer(bool accepted) {
    final pending = _confirmation;
    if (pending == null) return;
    _confirmation = null;
    pending.complete(accepted);
  }

  Future<bool> _confirm(String description) async {
    if (!mounted) return false;
    final pending = Completer<bool>();
    setState(() {
      _proposal = description;
      _confirmation = pending;
    });
    final timer = Timer(const Duration(minutes: 2), () {
      if (_confirmation == pending && mounted) setState(() => _answer(false));
    });
    try {
      return await pending.future;
    } finally {
      timer.cancel();
    }
  }

  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  List<ChatMessage> _messages = <ChatMessage>[];
  bool _isLoadingHistory = true;
  bool _isSending = false;
  bool _hasInputText = false;
  bool _isFallbackActive = false;
  bool _isClaudeActive = false;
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
        _cancelVoice();
        _answer(false);
        _requestId++;
        _isSending = false;
        _petMood = PetMood.idle;
        _happyRevertTimer?.cancel();
      }
      bool lastFallback = false;
      bool lastClaude = false;
      for (var i = loaded.length - 1; i >= 0; i--) {
        if (loaded[i].role == ChatRole.model) {
          lastFallback = loaded[i].isFallback;
          lastClaude = loaded[i].modelUsed?.startsWith('claude-') ?? false;
          break;
        }
      }
      setState(() {
        _messages = loaded;
        _isFallbackActive = lastFallback;
        _isClaudeActive = lastClaude;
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
      _voiceNotice = '';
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

  Future<void> _deskStep(Plan plan, StepDraft s) async {
    final desk = _desk;
    if (desk == null || !desk.available) {
      setState(() => _voiceNotice = 'Chưa ghép cặp máy tính.');
      return;
    }
    final next = plan.copy();
    final item = next.steps.singleWhere((e) => e.id == s.id);
    item.stage = Stage.running;
    item.data['started'] = DateTime.now().millisecondsSinceEpoch;
    if (!await _slot.swap(plan, next)) return;
    _display(next);
    final done = next.copy();
    final output = done.steps.singleWhere((e) => e.id == s.id);
    if (!await _slot.current(next)) return;
    // Sending one explicit step must not route later messages to Desk.
    final sent = await desk.submit(s.label);
    output.stage = sent ? Stage.done : Stage.uncertain;
    output.result = sent
        ? 'Đã gửi. Xem tiến độ tại Máy tính.'
        : 'Cần kiểm tra Z Desk.';
    await _replace(next, done);
  }

  Widget _actionCard(Plan plan) => ActionCard(
    plan: plan,
    runner: _runner,
    locked: _working || plan.busy,
    onEdit: (value) => _perform(() => _replace(plan, value)),
    onRun: () => _perform(() => _runner.run(plan, _display)),
    onClose: () {
      if (plan == _transient) {
        setState(() => _transient = null);
      } else {
        unawaited(_perform(() => _replace(plan, null)));
      }
    },
    onDesk: (s) => _perform(() => _deskStep(plan, s)),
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

  Future<bool> _routeActions(String text) async {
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
      if (stored != null &&
          !stored.immediate &&
          (stored.steps.any((step) => step.editable && !step.separate) ||
              !Planner.isLocalTask(text))) {
        final next = stored.copy();
        final issue = next.correct(text);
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
        final plan = Planner.parse(
          text,
          snapshot.session,
          DateTime.now(),
          interpreter:
              snapshot.interpreter != null && !InterpreterMode.stops(text),
          desk: _deskOn,
          enabled: enabled,
        );
        final previous = enabled ? stored : _transient;
        if (_transient != null) setState(() => _transient = null);
        if (plan == null) {
          if (stored != null) {
            if (!await _slot.swap(stored, null)) {
              await _stale();
              return true;
            }
            _display(null);
          }
          // A translation example must not become a desktop job.
          if (_deskOn &&
              (snapshot.interpreter != null ||
                  InterpreterMode.oneTurn(text) ||
                  InterpreterMode.after(null, text) != null)) {
            if (mounted) {
              setState(
                () => _voiceNotice =
                    'Tắt Máy tính để tiếp tục phiên dịch. Nội dung chưa gửi.',
              );
            }
            return true;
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

  Future<void> _stale() async {
    final current = await _slot.read();
    if (!mounted) return;
    _display(current.$2);
    setState(() => _voiceNotice = 'Thẻ đã đổi, hãy kiểm tra lại.');
  }

  Future<void> _sendMessage([String? overrideText]) async {
    if (_isSending || _working || _draft.saving != null) return;
    if (_listening) _cancelVoice();
    final raw = overrideText ?? _inputController.text;
    final text = raw.trim();
    if (text.isEmpty) return;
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
    if (await _routeActions(text) || !mounted) return;
    if (originalSession != null && originalSession != _session) return;
    if (overrideText == null && _inputController.text.trim() != text) return;
    final repository = widget.memoryRepository;
    ConversationSnapshot? checked;
    HealthQuestion? health;
    if (!_deskOn && !InterpreterMode.oneTurn(text) && mayAskHealth(text)) {
      setState(() => _working = true);
      try {
        final snapshot = await repository.forReply();
        if (!mounted) return;
        if (_session != null && snapshot.session != _session) {
          await _loadHistory(keepHealthQuestion: true);
          return;
        }
        if (snapshot.interpreter == null &&
            InterpreterMode.after(null, text) == null &&
            !_deskOn) {
          health = healthQuestion(text, snapshot.messages, DateTime.now());
          checked = snapshot;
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
    if (health == null && MoneyCommand.parse(text) != null) {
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
    final desk = _desk;
    if (desk != null &&
        desk.enabled &&
        parseMusicCommand(text)?.$1 != 'download') {
      // Việc cho máy tính không vào bộ nhớ chat và không gửi cho AI trên điện thoại.
      if (await desk.submit(text) &&
          overrideText == null &&
          _inputController.text.trim() == text) {
        _inputController.clear();
      }
      return;
    }

    _happyRevertTimer?.cancel();
    var saved = false;
    final draft = _draft;
    if (overrideText == null) {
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
    final brain = widget.aiBrain;
    final bridge = widget.bridge;
    try {
      final snapshot = checked ?? await repository.forReply();
      if (!mounted || requestId != _requestId) return;
      if (displayedSession != null && snapshot.session != displayedSession) {
        await _loadHistory();
        return;
      }
      _session = snapshot.session;
      _bindDraft(snapshot.session);
      if (overrideText == null) draft.savingSession = snapshot.session;
      final user = await repository.insertMessageIfSession(
        ChatMessage.now(
          role: ChatRole.user,
          content: text,
          private: health != null,
        ),
        snapshot.session,
      );
      if (user == null) {
        if (mounted) await _loadHistory();
        return;
      }
      saved = true;
      if (overrideText == null) draft.finish(raw, true);
      if (mounted) await _loadHistory();
      ConversationEvents.changed();
      if (requestId != _requestId || _session != snapshot.session) return;
      if (mounted) widget.onChatUpdated?.call();
      final mode = InterpreterMode.after(snapshot.interpreter, text);
      final stop = snapshot.interpreter != null && InterpreterMode.stops(text);
      final translation = mode ?? (InterpreterMode.oneTurn(text) ? text : null);
      Future<bool> current() async {
        if (requestId != _requestId) return false;
        final latest = await repository.readConversation(limit: 0);
        return latest.session == snapshot.session && latest.interpreter == mode;
      }

      final result = health == null
          ? null
          : await answerHealth(
              question: health,
              text: text,
              brain: brain,
              current: current,
            );
      var local = health != null
          ? null
          : stop
          ? const AiResponse(text: 'Đã dừng phiên dịch.')
          : mounted &&
                (translation == null ||
                    RegExp(
                      r'^z[\s,!:]+',
                      caseSensitive: false,
                    ).hasMatch(text.toLowerCase()))
          ? await _voiceCommand(
              text,
              snapshot.messages,
              interpreting: mode != null,
            )
          : null;
      var reply =
          result?.response ??
          local ??
          await brain.generateReply(
            prompt: text,
            actions: ChatActionContext(
              interpreter: translation,
              music: dispatchMusicCommand,
              playbackContext: musicPlaybackContext,
              current: current,
              confirm: _confirm,
            ),
            contextMemories: snapshot.contextMemories,
          );
      if (health == null &&
          local == null &&
          translation == null &&
          parseMusicCommand(text)?.$1 == 'download' &&
          reply.isError &&
          (const {
                'MISSING_API_KEY',
                'TIMEOUT',
                'NETWORK_ERROR',
                'CLAUDE_DAILY_CAP',
                'CLAUDE_TIMEOUT',
              }.contains(reply.errorCode) ||
              (reply.errorCode?.startsWith('HTTP_') ?? false) ||
              (reply.errorCode?.startsWith('CLAUDE_HTTP_') ?? false)) &&
          requestId == _requestId &&
          mounted &&
          (await repository.readConversation(limit: 0)).session ==
              snapshot.session) {
        local = await replyToMusic(text);
        if (local != null) reply = local;
      }
      final stored = await repository.insertMessageIfSession(
        ChatMessage.now(
          role: ChatRole.model,
          content: reply.text,
          private: health != null,
          sentNote: result?.sentNote,
          modelUsed: local == null ? reply.modelUsed : 'petserve.local',
          isFallback: reply.isFallbackUsed,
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
        if (stored != null && reply.isError) _voiceNotice = _noReply;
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
      if (!saved && overrideText == null) draft.finish(raw, false);
      if (mounted && requestId == _requestId) {
        setState(() => _isSending = false);
      }
    }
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
    _answer(false);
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
                Expanded(
                  child: (_plan ?? _transient) != null
                      ? _actionCard((_plan ?? _transient)!)
                      : _confirmation == null
                      ? (_deskOn
                            ? DeskJobPane(controller: _desk!)
                            : _buildMessagesList(palette, tokens, reduceMotion))
                      : ListView(
                          padding: const EdgeInsets.all(12),
                          children: [
                            Text(_proposal),
                            Wrap(
                              children: [
                                TextButton(
                                  onPressed: () =>
                                      setState(() => _answer(false)),
                                  child: const Text('Hủy'),
                                ),
                                FilledButton(
                                  onPressed: () =>
                                      setState(() => _answer(true)),
                                  child: const Text('Xác nhận'),
                                ),
                              ],
                            ),
                          ],
                        ),
                ),
                if (!_commands &&
                    widget.showQuickChips &&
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
                _buildInputBar(palette),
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
        ? 'Xử lý trên máy'
        : _deskOn
        ? 'Giao việc cho ${_desk!.deskName}'
        : _isSending
        ? 'Đang nghĩ...'
        : _isClaudeActive
        ? 'Claude'
        : (_isFallbackActive ? 'Lite' : 'Flash AI');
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
              tooltip: _deskOn
                  ? 'Tắt giao việc cho máy tính'
                  : 'Giao việc cho máy tính',
              selected: _deskOn,
              backgroundColor: _deskOn ? tokens.accent : palette.iconButtonBg,
              iconColor: _deskOn ? Colors.white : palette.textPrimary,
              onPressed: () {
                if (_commands) setState(_cancelVoice);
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

    if (_messages.isEmpty && !_isSending) {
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
                'Chào bạn! Mình là Z.\nGiao việc, lưu bộ nhớ hoặc nhắn gì cho Z nha.',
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

    final itemCount = _messages.length + (_isSending ? 1 : 0);
    return ListView.builder(
      controller: _scrollController,
      padding: EdgeInsets.fromLTRB(12, 10, 12, widget.showQuickChips ? 8 : 4),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        if (index >= _messages.length) {
          return _buildThinkingBubble(palette);
        }
        final message = _messages[index];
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
                  const SizedBox(height: 2),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Semantics(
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
                              copied ? Icons.check_rounded : Icons.copy_rounded,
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
            Text(
              'Z đang nghĩ...',
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 13.5,
                height: 1.35,
              ),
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
                    ? 'Giao việc cho máy tính...'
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
