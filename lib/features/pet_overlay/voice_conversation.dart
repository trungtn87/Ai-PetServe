import 'package:moneyflow/command.dart';
import 'package:moneyflow/finance.dart';

import '../actions/coordinator.dart';
import '../actions/guess.dart';
import '../actions/phrase_book.dart';
import '../actions/plan.dart';
import '../alarm/domain/countdown_tool.dart';
import '../memory/interpreter_mode.dart';
import '../music/youtube_link.dart';
import '../personal_memory/personal_memory_screen.dart';
import '../remote_desktop/desk_jobs.dart';
import '../shared_memory/chat_card.dart';
import '../shared_memory/commands.dart';
import '../shared_memory/controller.dart';
import '../shared_memory/model.dart';
import '../tasks/task_schedule.dart';
import 'voice_agenda.dart';

/// Only a final recognition result enters this class. Commands stay local. A
/// question goes to AI only through [VoiceConversation.ask], and a review is
/// returned to the caller as an unsent draft.
class VoiceReply {
  const VoiceReply(
    this.text, {
    this.finish = false,
    this.stopWake = false,
    this.keepDetails = false,
    this.explained = false,
    this.draft,
    this.note,
    this.guess,
    this.plan,
  });
  final String text;
  final String? draft, note;
  final bool finish, stopWake, keepDetails;

  /// Việc AI hiểu từ câu vừa nói, và thẻ đã đặt cho việc đó.
  final Guess? guess;
  final Plan? plan;

  /// [text] đã nói rõ vì sao câu còn ở dạng nháp.
  final bool explained;

  // A shortened confirmation must never hide the amount, source, date
  // or destination. Keep the entire question in that case.
  String get concise {
    if (keepDetails || text.length <= 70) return text;
    final first = text.split(RegExp(r'\n|(?<=[.!?])\s+')).first.trim();
    if (first.length <= 110) return first;
    final boundary = first.lastIndexOf(' ', 90);
    if (boundary < 1) return 'Câu trả lời dài. Hãy xem chi tiết trên thẻ.';
    return '${first.substring(0, boundary)}…';
  }

  VoiceReply get handsFree {
    if (draft != null) {
      if (explained) return VoiceReply(text, finish: true);
      return const VoiceReply(
        'Z chưa hiểu lệnh này. Chưa thực hiện.',
        finish: true,
      );
    }
    if (note != null) {
      return const VoiceReply(
        'Hãy dùng Chat để soạn ghi chú riêng.',
        finish: true,
      );
    }
    return this;
  }
}

class VoiceConversation {
  VoiceConversation({
    required this.runner,
    required this.revision,
    required this.ready,
    required this.show,
    required this.continuous,
    this.desk,
    this.transient,
    this.ask,
  });

  final ActionRunner runner;
  (int, int) revision;

  /// Hỏi AI một câu Z không tự làm được, kèm câu AI vừa hỏi lại nếu có. Null khi
  /// câu phải ở lại máy.
  final Future<VoiceReply?> Function(String words, String? answering)? ask;
  final Future<bool> Function() ready;
  final void Function(Plan? plan, bool transient) show;
  final bool continuous;
  final DeskJobController? desk;
  Plan? transient;
  ActionSlot get _slot => runner.slot;
  Plan? _pending;
  VoiceAgenda? _agenda;
  List<Json> _sources = [];
  String _last = '';
  // A time still missing "sáng" or "chiều", for the single task in [_agenda].
  String? _clock;
  bool _canApprove = false;

  // AI vừa hỏi lại câu [_heard], kèm vài câu lệnh để chọn.
  GuessAsk? _asked;
  static final _wrong = RegExp(
    r'^(?:(?:không phải|không đúng|sai rồi|nhầm rồi|không)(?: (?:vậy|thế|đâu))?(?:[\s,.!]+|$))+',
    caseSensitive: false,
  );
  String _heard = '';
  static final _choose = RegExp(
    r'^(?:(?:chọn|cái|câu|số|thứ) )*(một|1|nhất|đầu|đầu tiên|hai|2|ba|3)(?: đi| nhé)?$',
  );
  static const _changed = VoiceReply(
    'Phiên hoặc thẻ đã đổi. Hãy kiểm tra lại.',
    finish: true,
  );
  static const _manual = VoiceReply(
    'Hãy xem và xác nhận trên thẻ.',
    finish: true,
  );
  static const _yes = {'đồng ý', 'đúng rồi', 'xác nhận'};
  static const _cancel = {
    'hủy',
    'huỷ',
    'hủy bỏ',
    'bỏ qua',
    'không',
    'không đồng ý',
  };
  static const _stop = {
    'dừng',
    'dừng nghe',
    'kết thúc',
    'thôi',
    'thôi nghe',
    'tạm biệt',
  };
  static const _discard = {
    'hủy thẻ',
    'huỷ thẻ',
    'bỏ thẻ',
    'xóa thẻ',
    'xoá thẻ',
    'hủy thẻ đó',
    'bỏ thẻ đó',
  };
  static final _part = RegExp(
    r'^(?:là |lúc )?(?:(\d{1,2} giờ(?: \d{1,2}| rưỡi)?) )?(?:buổi )?'
    r'(sáng|trưa|chiều|tối|đêm)(?: nhé| nha)?$',
  );
  static final _smallAmount = RegExp(
    r'(?:^chi (?:.* )?|(?:^| )hết )\d{1,3}$',
  );
  static const _repeat = {'nói lại', 'đọc lại', 'nhắc lại'};

  Future<bool> current() async =>
      await _slot.repo.revision() == revision && await ready();

  Future<VoiceReply> hear(String words) async {
    if (!await current()) return _changed;
    final (enabled, before) = await _slot.read();
    final pending = _pending;
    if (before?.busy == true ||
        pending != null && before?.encode() != pending.encode()) {
      return _changed;
    }
    final input = OfflineCommands.stripGreeting(words);
    final command = Planner.normalize(input);
    if (pending == null && _discard.contains(command)) {
      return _discardCard(before);
    }
    if (_stop.contains(command) ||
        _cancel.contains(command) ||
        _discard.contains(command)) {
      if (pending != null &&
          (!await current() || !await _slot.swap(pending, null))) {
        return _changed;
      }
      if (pending != null) show(null, false);
      _pending = null;
      return VoiceReply(
        pending == null ? 'Đã dừng nghe.' : 'Đã hủy yêu cầu.',
        stopWake: _stop.contains(command),
        finish: true,
      );
    }
    if (_repeat.contains(command)) {
      return VoiceReply(
        _last.isEmpty ? 'Chưa có câu trả lời.' : _last,
        keepDetails: pending != null,
      );
    }
    if (command == 'nói ngắn thôi' || command == 'nói ngắn gọn') {
      final reply = VoiceReply(
        _last.isEmpty ? 'Chưa có câu trả lời.' : _last,
        keepDetails: pending != null,
      );
      return VoiceReply(reply.concise, keepDetails: pending != null);
    }
    if (pending != null) {
      // The normalizer also strips question marks and the pronoun "bạn".
      // A question about consent must not become an affirmative response.
      if (_yes.contains(command)) {
        final explicit = words
            .toLowerCase()
            .trim()
            .replaceFirst(InterpreterMode.greeting, '')
            .replaceFirst(RegExp(r'[.!]+$'), '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        if (!_yes.contains(explicit)) return _prompt(pending.steps.single);
      }
      if (pending.guess == null ||
          _yes.contains(command) ||
          _fixes(pending.steps.single, _correction(command))) {
        return _review(pending, command);
      }
      // Nói câu khác thay cho "đồng ý" nghĩa là Z hiểu sai, nên hiểu lại.
      if (!await _slot.swap(pending, null)) return _changed;
      show(null, false);
      _pending = null;
      _canApprove = false;
      final again = words.trim().replaceFirst(_wrong, '');
      return again.isEmpty ? _say('Vậy bạn muốn Z làm gì?') : hear(again);
    }
    final asked = _asked;
    _asked = null;
    if (asked != null) {
      final pick = switch (_choose.firstMatch(command)?[1]) {
        null => 0,
        'hai' || '2' => 2,
        'ba' || '3' => 3,
        _ => 1,
      };
      if (pick > 0 && pick <= asked.choices.length) {
        final plan = await runner.propose(
          asked.choices[pick - 1],
          heard: _heard,
        );
        if (plan != null) return _proposed(plan);
        return before == null ? _changed : _waitingCard(before);
      }
    }
    final clock = _clock;
    if (clock != null) {
      _clock = null;
      final agenda = _agenda;
      final part = _part.firstMatch(command);
      if (agenda != null && part != null && !_blocks(before)) {
        return _proposeMove(agenda, '${part[1] ?? clock} ${part[2]}', before);
      }
      if (agenda != null && _yes.contains(command)) {
        _clock = clock;
        return VoiceReply(_last);
      }
    }
    if (_yes.contains(command) || command.startsWith('sửa thành ')) {
      return const VoiceReply(
        'Không có yêu cầu đang chờ trong phiên nói này.',
        finish: true,
      );
    }
    if (privateNoteCommand(words) != null) {
      return VoiceReply('', note: words, finish: true);
    }
    final memory = MemoryCommand.parse(words);
    // Quên thì chọn trên thẻ trong Chat, không đoán bằng giọng nói.
    if (memory is ForgetMemory) return _draft(words);
    if (memory != null) return _remember(memory);
    // Báo thức mới còn phải chọn ngày lặp và kiểu chuông trên màn hình.
    if (Planner.createAlarm(words)) {
      return VoiceReply(
        'Báo thức mới cần chọn trên màn hình. Mở Chat gửi câu này, hoặc nói Nhắc thức dậy kèm giờ và có chuông.',
        draft: words,
        explained: true,
        finish: true,
      );
    }
    // Link thì xem lại chữ rồi gửi trong Chat.
    if (youtubeLinks(words).isNotEmpty) return _draft(words);
    // A card left in Chat keeps its place. Timers, music and questions about
    // the day still work, and nothing below may replace or edit that card.
    final waiting = _blocks(before) ? before : null;
    if (Planner.forAi(words)) return _question(words);
    if (Planner.localNotice(words) != null ||
        InterpreterMode.oneTurn(words) ||
        InterpreterMode.after(null, words) != null ||
        RegExp(r'^(?:đừng|không|chớ|nếu|ví dụ|giả sử|giải thích)(?:[\s,:]|$)')
            .hasMatch(command)) {
      return _draft(words);
    }
    final now = DateTime.now();
    final previous = _agenda;
    _agenda = null;
    final day =
        VoiceAgenda.query.firstMatch(command)?[1] ??
        (waiting != null && Planner.isToday(command) ? 'hôm nay' : null);
    // Keep the original "Hôm nay còn việc gì" card, including MoneyFlow.
    if (day != null &&
        (waiting != null ||
            day != 'hôm nay' ||
            command.contains(RegExp(r' (?:mình|anh|tôi) ')))) {
      final tomorrow = day != 'hôm nay';
      try {
        final agenda = await VoiceAgenda.read(
          runner,
          DateTime(now.year, now.month, now.day + (tomorrow ? 1 : 0)),
        );
        if (!await current()) return _changed;
        if (continuous && enabled && waiting == null) _agenda = agenda;
        return _say(agenda.describe(tomorrow ? 'Ngày mai' : 'Hôm nay'));
      } catch (_) {
        return const VoiceReply(
          'Z chưa đọc được lịch. Hãy mở mục Việc.',
          finish: true,
        );
      }
    }
    final move = VoiceAgenda.move.firstMatch(command);
    if (move != null) {
      if (waiting != null) return _waitingCard(waiting);
      if (!continuous || !enabled || previous == null || !previous.movable) {
        return const VoiceReply(
          'Cần đúng một việc không lặp vừa được đọc. Hãy chọn việc trong mục Việc.',
          finish: true,
        );
      }
      return _proposeMove(previous, move[1]!, before);
    }
    var plan = _parse(input, command, now, enabled);
    if (plan == null || plan.unclear) {
      final known = await PhraseBook.find(words);
      plan =
          Planner.resume(
            waiting == null && enabled ? before : transient,
            words,
            revision.$1,
            now,
          ) ??
          (known == null ? null : _parse(known, Planner.normalize(known), now, enabled)) ??
          plan;
    }
    if (plan != null &&
        ask != null &&
        !Planner.keepsLocal(words) &&
        (plan.unclear ||
            asked != null && plan.steps.any((s) => s.kind == Kind.unknown))) {
      plan = null;
    }
    if (plan == null) {
      if (_smallAmount.hasMatch(command)) {
        return _say('Hãy nói lại cả câu, ví dụ chi ăn sáng 35 nghìn.');
      }
      return _question(words, asked == null ? null : _heard);
    }
    if (plan.immediate) {
      if (!await current()) return _changed;
      final temporary = !enabled || waiting != null;
      // The card hides which answer came last, so ask the timer directly.
      if (waiting != null) plan.steps.single.data.remove('followUp');
      final done = await runner.runImmediate(
        plan,
        temporary ? transient : before,
        enabled: enabled,
        keep: waiting,
        lastMessageId: revision.$2,
        allowed: current,
      );
      if (done == null) return _changed;
      if (temporary) transient = done;
      show(done, temporary);
      return _answer(done.steps.single);
    }
    if (!enabled || plan.steps.every((s) => s.kind == Kind.unknown)) {
      if (Planner.keepsLocal(words)) return _localOnly(words);
      // Z đã biết câu thiếu gì, ví dụ chưa rõ ngày nhắc, thì nói đúng điều đó.
      final why = plan.steps.length == 1 ? plan.steps.single.label : '';
      return !enabled || plan.unclear || why.isEmpty
          ? _draft(words)
          : VoiceReply(why, draft: words, explained: true, finish: true);
    }
    if (waiting != null) {
      final step = plan.steps.length == 1 ? plan.steps.single : null;
      return step?.kind == Kind.lunarAnswer
          ? _say(step!.data['answer'] as String)
          : _waitingCard(waiting);
    }
    await runner.prepareTasks(plan);
    final step = plan.steps.length == 1 ? plan.steps.single : null;
    if (step != null && step.financial) {
      try {
        _sources = await runner.sources(step);
        if (_sources.length == 1) step.data.addAll(_sources.single);
      } catch (_) {
        return const VoiceReply(
          'Chưa đọc được nguồn tiền. Hãy kiểm tra MoneyFlow.',
          finish: true,
        );
      }
    }
    if (!await current() || !await _slot.swap(before, plan)) return _changed;
    show(plan, false);
    if (step == null) return _manual;
    if (step.readOnly) return _execute(plan);
    // Không có việc hay báo thức nào khớp thì nói luôn, trên thẻ không còn gì
    // để xác nhận.
    if (step.stage == Stage.skipped && step.result.isNotEmpty) {
      return _say(step.result);
    }
    if (!continuous ||
        !step.editable ||
        step.repeating ||
        step.data['calendar'] == 'lunar' ||
        step.kind == Kind.taskEdit ||
        step.separate ||
        step.kind == Kind.desk ||
        step.financial && _sources.isEmpty ||
        step.taskChange &&
            (!step.ready || step.data['target']['rule'] != 'once')) {
      return _manual;
    }
    _pending = plan;
    return _prompt(step);
  }

  static bool _blocks(Plan? plan) =>
      plan != null &&
      !plan.immediate &&
      plan.steps.any((s) => s.editable || s.stage == Stage.uncertain);

  static String _name(Plan plan) {
    final step = plan.steps.firstWhere(
      (s) => s.editable,
      orElse: () => plan.steps.first,
    );
    final label = step.label.length <= 60
        ? step.label
        : '${step.label.substring(0, 60).trimRight()}…';
    return switch (step.kind) {
      Kind.remind => 'nhắc $label',
      Kind.expense => 'chi $label',
      Kind.income => 'thu $label',
      _ => label,
    };
  }

  VoiceReply _waitingCard(Plan plan) {
    show(plan, false);
    if (plan.steps.any((s) => s.stage == Stage.uncertain)) return _unsure;
    return _say(
      'Đang chờ thẻ ${_name(plan)}. Nói Hủy thẻ hoặc mở Chat để xem.',
    );
  }

  static const _unsure = VoiceReply(
    'Có thẻ chưa rõ kết quả. Hãy kiểm tra trong Chat.',
    finish: true,
  );

  Future<VoiceReply> _discardCard(Plan? plan) async {
    if (!_blocks(plan)) {
      return const VoiceReply('Không có thẻ nào đang chờ.', finish: true);
    }
    // An interrupted write may have happened. Only the card can settle it.
    if (plan!.steps.any((s) => s.stage == Stage.uncertain)) return _unsure;
    if (!await current() || !await _slot.swap(plan, null)) return _changed;
    show(null, false);
    return VoiceReply('Đã bỏ thẻ ${_name(plan)}.', finish: true);
  }

  Future<VoiceReply> _question(String words, [String? answering]) async {
    if (Planner.keepsLocal(words)) return _localOnly(words);
    final session = revision.$1;
    final reply = await ask?.call(words, answering);
    if (reply == null) return _draft(words);
    // Câu hỏi và câu trả lời vừa vào Chat, nên mốc tin mới nhất đã đổi.
    final latest = await _slot.repo.revision();
    if (latest.$1 != session) return _changed;
    revision = latest;
    final plan = reply.plan;
    if (plan != null) return _proposed(plan);
    if (reply.guess case final GuessAsk asked) {
      _asked = asked;
      _heard = answering == null ? words : '$answering · $words';
      const names = ['Một', 'Hai', 'Ba'];
      return _say(
        [
          asked.question,
          for (final (i, choice) in asked.choices.indexed)
            '${names[i]}, $choice.',
        ].join(' '),
      );
    }
    if (reply.draft == null) _last = reply.text;
    return reply;
  }

  /// Thẻ "Mình hiểu là…" vừa đặt. Hỏi bằng giọng khi chỉ có một việc và đã đủ
  /// thông tin, còn lại thì bấm trên thẻ.
  VoiceReply _proposed(Plan plan) {
    show(plan, false);
    final command = plan.guess?['command'];
    final step = plan.steps.length == 1 ? plan.steps.single : null;
    if (!continuous ||
        step == null ||
        step.kind == Kind.taskEdit ||
        step.taskChange && !step.ready) {
      return VoiceReply(
        'Mình hiểu là $command. Hãy bấm Làm trên thẻ.',
        finish: true,
      );
    }
    _pending = plan;
    return _prompt(step);
  }

  VoiceReply _localOnly(String words) => VoiceReply(
    'Câu này có chuyện riêng nên Z chỉ xử lý trên máy. Mở Chat gửi câu này, thu chi sẽ vào MoneyFlow.',
    draft: words,
    explained: true,
    finish: true,
  );

  VoiceReply _draft(String words) => VoiceReply(
    'Chưa thực hiện. Hãy kiểm tra bản chép trước khi gửi.',
    draft: words,
    finish: true,
  );

  Plan? _parse(String input, String line, DateTime now, bool enabled) {
    if (RegExp(
      r'^(?:giao cho máy tính|máy tính|z desk)[,: ]',
      caseSensitive: false,
    ).hasMatch(input)) {
      return null;
    }
    // MoneyFlow expects digits. Use the same spoken-number normalization as
    // the check below before the planner decides whether to return a card.
    final normalizedMoney =
        Planner.amount(line) != null && MoneyCommand.parse(line) != null;
    final parsed = Planner.parse(
      normalizedMoney ? line : input,
      revision.$1,
      now,
      enabled: enabled,
    );
    if (parsed != null) return parsed;
    if (!enabled ||
        RegExp(
          r'[,;!?] | và | rồi | nếu | chuyển khoản|vay|mượn|trả nợ|trả thẻ|bao nhiêu|báo cáo|^ghi nhớ',
        ).hasMatch(line)) {
      return null;
    }
    // The typed single-expense route opens MoneyFlow. Spoken expenses need
    // a reviewable action card with an explicit amount and funding source.
    final money = MoneyCommand.parse(line);
    final said = Planner.amount(line);
    if (money == null ||
        !const {'income', 'expense'}.contains(money.action) ||
        money.amount == null ||
        money.amount! <= 0 ||
        (said == null
            ? !MoneyCommand.bareAmount(line)
            : said != money.amount) ||
        line.length > 160) {
      return null;
    }
    final label = line
        .replaceFirst(
          said == null
              ? RegExp(r'\d+(?:\.\d+)*')
              : RegExp(
                  r'\d+(?:[.,]\d+)*\s*(?:triệu|tr|k|nghìn|ngàn|đồng|vnd|đ|₫)',
                ),
          '',
        )
        .replaceAll(RegExp(r'(?:^|\s)hôm (?:qua|nay)(?=\s|$)'), ' ')
        .trim()
        .replaceFirst(RegExp(r'^(?:vừa |đã |ghi )?(?:chi |thu )?'), '')
        .replaceFirst(RegExp(r'\s+hết$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final income = money.action == 'income';
    return Plan(revision.$1, [
      StepDraft(
        income ? Kind.income : Kind.expense,
        label.isEmpty ? (income ? 'Thu nhập' : 'Chi tiêu') : label,
        data: {
          'amount': money.amount,
          'category': line.contains('xăng')
              ? 'Xăng xe'
              : money.category ?? 'Khác',
          'date': businessDate(
            now.subtract(Duration(days: line.contains('hôm qua') ? 1 : 0)),
          ),
        },
      ),
    ], now);
  }

  Future<VoiceReply> _proposeMove(
    VoiceAgenda agenda,
    String clock,
    Plan? before,
  ) async {
    final correcting = _pending != null;
    if (!await _sameAgenda(agenda)) return _discardMove();
    final question = agenda.ask(clock.trim());
    if (question != null) {
      if (correcting && !await _clearMove()) return _changed;
      _agenda = agenda;
      _clock = clock.trim();
      return _say(question);
    }
    final step = agenda.reschedule(runner, clock.trim());
    if (step == null) {
      // A rejected correction also revokes the previous time. A later
      // confirmation must never apply the time the user just rejected.
      if (correcting && !await _clearMove()) return _changed;
      _agenda = agenda;
      return _say('Hãy chọn giờ khác trong ngày đó. Ví dụ, dời sang 16 giờ.');
    }
    final edit = Plan(revision.$1, [step], DateTime.now());
    if (!await current() || !await _slot.swap(before, edit)) return _changed;
    _agenda = agenda;
    _pending = edit;
    show(edit, false);
    return _prompt(step);
  }

  Future<bool> _clearMove() async {
    final plan = _pending;
    _canApprove = false;
    _pending = null;
    _agenda = null;
    if (plan == null) return true;
    if (!await _slot.swap(plan, null)) return false;
    show(null, false);
    return true;
  }

  Future<VoiceReply> _discardMove() async {
    await _clearMove();
    return _changed;
  }

  Future<bool> _sameAgenda(VoiceAgenda agenda) async {
    try {
      return await current() &&
          await agenda.unchanged(runner) &&
          await current();
    } catch (_) {
      return false;
    }
  }

  VoiceReply _prompt(StepDraft s) {
    _canApprove = s.ready;
    if (s.financial && s.data['source'] == null) {
      if (_sources.length > 5) return _manual;
      final options = [
        for (final (i, row) in _sources.indexed)
          '${i + 1}, ${row['sourceLabel']}',
      ];
      return _say('Chọn nguồn tiền. ${options.join('. ')}. Ví dụ, nguồn một.');
    }
    if (s.reminderTime && (s.at == null || s.data['ambiguous'] == true)) {
      return _say(
        'Nhắc ${s.label} lúc nào? Hãy nói rõ giờ, ví dụ 3 giờ chiều.',
      );
    }
    if (!_canApprove) return _manual;
    if (_pending?.guess?['command'] case final String command) {
      return _say('Mình hiểu là $command. Bạn đồng ý hay hủy?');
    }
    final d = s.data;
    final detail = switch (s.kind) {
      Kind.remind =>
        'Nhắc ${s.label} ${d['delayMs'] != null ? 'sau ${CountdownTool.durationText((d['delayMs'] as int) ~/ 1000)}' : 'lúc ${stamp(s.at!)}'}${s.repeating ? ', ${repeatLabel(d)}' : ''}${d['ring'] == true ? ', có chuông' : ''}',
      Kind.expense || Kind.income =>
        '${s.kind == Kind.expense ? 'Chi' : 'Thu'} ${dong(d['amount'])}, ${s.label}, ${d['sourceLabel']}, ngày ${d['date']}',
      Kind.taskEdit =>
        'Dời ${s.label} từ ${stamp(DateTime.fromMillisecondsSinceEpoch(d['target']['at']))} sang ${stamp(s.at!)}',
      Kind.taskStop => 'Hủy lịch nhắc ${s.label}',
      Kind.taskDone => 'Đánh dấu xong việc ${s.label}',
      Kind.taskSnooze =>
        'Hoãn ${s.label} ${CountdownTool.durationText((d['minutes'] as int) * 60)}',
      Kind.alarmChange =>
        '${s.label} ${(d['targets'] as List).map((a) => AlarmCommands.describe(Map<String, dynamic>.from(a as Map))).join(', ')}',
      Kind.desk => 'Giao việc AI cho Z Desk đang tạm tắt.',
      _ => '',
    };
    if (detail.isEmpty || detail.length > 260) return _manual;
    return _say('$detail. Bạn đồng ý hay hủy?');
  }

  Future<VoiceReply> _review(Plan plan, String command) async {
    final step = plan.steps.single;
    if (step.kind == Kind.taskEdit) {
      final agenda = _agenda;
      if (agenda == null) return _discardMove();
      final move = VoiceAgenda.move.firstMatch(command);
      if (move != null) return _proposeMove(agenda, move[1]!, plan);
      if (!_yes.contains(command) || !_canApprove) return _prompt(step);
      if (!await _sameAgenda(agenda)) return _discardMove();
      _agenda = null;
    }
    if (_yes.contains(command) && _canApprove) {
      _pending = null;
      _canApprove = false;
      _last = '';
      if (step.kind == Kind.desk) return _manual;
      return _execute(plan);
    }
    final correction = _correction(command);
    final edited = plan.copy()..touched();
    final s = edited.steps.single;
    if (s.financial && correction.startsWith('nguồn ')) {
      final key = correction.substring('nguồn '.length);
      const names = ['một', 'hai', 'ba', 'bốn', 'năm'];
      final i = int.tryParse(key) ?? names.indexOf(key) + 1;
      if (i < 1 || i > _sources.length) return _prompt(step);
      s.data.addAll(_sources[i - 1]);
    } else if (_fixes(s, correction)) {
      if (edited.correct(correction) != null) return _prompt(step);
    } else {
      return _prompt(step);
    }
    if (!await current() || !await _slot.swap(plan, edited)) return _changed;
    _pending = edited;
    show(edited, false);
    return _prompt(s);
  }

  static String _correction(String command) => command.replaceFirst(
    RegExp(r'^(?:sửa thành|đổi thành|lúc) '),
    '',
  );

  /// Câu sửa giờ của lời nhắc hoặc số tiền của khoản đang chờ.
  static bool _fixes(StepDraft s, String correction) =>
      s.financial &&
          RegExp(
            r'^\d+(?:[.,]\d+)*\s*(?:triệu|tr|k|nghìn|ngàn|đồng|vnd|đ|₫)$',
          ).hasMatch(correction) ||
      s.kind == Kind.remind &&
          correction.isNotEmpty &&
          RegExp(
            r'^(?:(?:ngày )?mai )?(?:\d{1,2}\s*(?:giờ|h|:)\s*(?:rưỡi|\d{1,2})?\s*(?:phút)?\s*)?(?:sáng|trưa|chiều|tối|đêm)?$',
          ).hasMatch(correction);

  Future<VoiceReply> _execute(Plan plan) async {
    if (!await current()) return _changed;
    Plan? latest;
    await runner.run(plan, (p) {
      latest = p;
      show(p, false);
    }, allowed: current);
    final step = latest?.steps.single;
    if (step == null || step.stage == Stage.running) return _changed;
    return _answer(step);
  }

  VoiceReply _answer(StepDraft s) {
    // Z hỏi lại phần còn thiếu, câu trả lời tiếp theo được ghép vào câu này.
    if (s.stage == Stage.clarify && s.kind == Kind.unknown) {
      return _say(s.label);
    }
    final text = s.result.trim();
    if (s.kind == Kind.tasksToday && text.isEmpty) {
      return _say('Hãy xem các hạn trên thẻ Hôm nay.');
    }
    if (text.isEmpty) return _manual;
    return _say(
      text.length > 300
          ? '${text.split('\n').length} mục. Hãy xem chi tiết trên thẻ.'
          : text,
    );
  }

  Future<VoiceReply> _remember(MemoryCommand command) async {
    try {
      final reply = await MemoryReply.run(SharedMemory.instance, command);
      final saved = reply.saved;
      if (saved != null) return _say('Đã nhớ: ${saved.text}');
      return _say(
        [reply.title, for (final i in reply.items.take(3)) i.text].join('. '),
      );
    } on SharedMemoryIssue catch (e) {
      return _say(e.message);
    } catch (_) {
      return _say('Chưa mở được Điều Z nhớ. Hãy thử lại.');
    }
  }

  VoiceReply _say(String text) {
    _last = text;
    return VoiceReply(text, keepDetails: _pending != null);
  }
}
