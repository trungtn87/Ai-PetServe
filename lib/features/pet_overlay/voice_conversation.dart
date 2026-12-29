import 'package:moneyflow/command.dart';
import 'package:moneyflow/finance.dart';

import '../actions/coordinator.dart';
import '../actions/plan.dart';
import '../memory/interpreter_mode.dart';
import '../personal_memory/personal_memory_screen.dart';
import '../remote_desktop/desk_jobs.dart';
import 'voice_agenda.dart';

/// Only a final recognition result enters this class. No chat, AI or Drive
/// fallback. A review is returned to the caller as an unsent draft.
class VoiceReply {
  const VoiceReply(
    this.text, {
    this.finish = false,
    this.stopWake = false,
    this.keepDetails = false,
    this.draft,
    this.note,
  });
  final String text;
  final String? draft, note;
  final bool finish, stopWake, keepDetails;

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
  });

  final ActionRunner runner;
  final (int, int) revision;
  final Future<bool> Function() ready;
  final void Function(Plan? plan, bool transient) show;
  final bool continuous;
  final DeskJobController? desk;
  Plan? transient;
  ActionSlot get _slot => runner.slot;
  Plan? _pending;
  VoiceAgenda? _agenda;
  String? _recipient;
  List<Json> _sources = [];
  String _last = '';
  bool _canApprove = false;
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
    if (_stop.contains(command) || _cancel.contains(command)) {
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
            .replaceFirst(RegExp(r'^z(?:\s+ơi)?[,:!\s]+'), '')
            .replaceFirst(RegExp(r'[.!]+$'), '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        if (!_yes.contains(explicit)) return _prompt(pending.steps.single);
      }
      return _review(pending, command);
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
    if (before != null &&
        !before.immediate &&
        before.steps.any((s) => s.editable || s.stage == Stage.uncertain)) {
      return const VoiceReply(
        'Đang có thẻ chưa xong. Hãy kiểm tra trên thẻ trước.',
        finish: true,
      );
    }
    if (InterpreterMode.oneTurn(words) ||
        InterpreterMode.after(null, words) != null ||
        RegExp(r'^(?:đừng|không|chớ|nếu|ví dụ|giả sử|giải thích)(?:[\s,:]|$)')
            .hasMatch(command)) {
      return _draft(words);
    }
    final now = DateTime.now();
    final previous = _agenda;
    _agenda = null;
    final day = VoiceAgenda.query.firstMatch(command)?[1];
    // Keep the original "Hôm nay còn việc gì" card, including MoneyFlow.
    if (day != null &&
        (day != 'hôm nay' || command.contains(RegExp(r' (?:mình|anh|tôi) ')))) {
      final tomorrow = day != 'hôm nay';
      try {
        final agenda = await VoiceAgenda.read(
          runner,
          DateTime(now.year, now.month, now.day + (tomorrow ? 1 : 0)),
        );
        if (!await current()) return _changed;
        if (continuous && enabled) _agenda = agenda;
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
      if (!continuous || !enabled || previous == null || !previous.movable) {
        return const VoiceReply(
          'Cần đúng một việc không lặp vừa được đọc. Hãy chọn việc trong mục Việc.',
          finish: true,
        );
      }
      return _proposeMove(previous, move[1]!, before);
    }
    final plan = _parse(input, command, now, enabled);
    if (plan == null) return _draft(words);
    if (plan.immediate) {
      if (!await current()) return _changed;
      final done = await runner.runImmediate(
        plan,
        enabled ? before : transient,
        enabled: enabled,
        lastMessageId: revision.$2,
        allowed: current,
      );
      if (done == null) return _changed;
      if (!enabled) transient = done;
      show(done, !enabled);
      return _answer(done.steps.single);
    }
    if (!enabled || plan.steps.every((s) => s.kind == Kind.unknown)) {
      return _draft(words);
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
    if (!continuous ||
        !step.editable ||
        step.repeating ||
        step.data['calendar'] == 'lunar' ||
        step.kind == Kind.taskEdit ||
        step.separate && (step.kind != Kind.desk || _recipient == null) ||
        step.financial && _sources.isEmpty ||
        step.taskChange &&
            (!step.ready || step.data['target']['rule'] != 'once')) {
      return _manual;
    }
    _pending = plan;
    return _prompt(step);
  }

  VoiceReply _draft(String words) => VoiceReply(
    'Chưa thực hiện. Hãy kiểm tra bản chép trước khi gửi.',
    draft: words,
    finish: true,
  );

  Plan? _parse(String input, String line, DateTime now, bool enabled) {
    // Only a deliberate, explicit Desktop request can be forwarded by voice.
    final pc = RegExp(
      r'^(?:giao cho máy tính|máy tính|z desk)[,: ]+(.+)$',
      caseSensitive: false,
    ).firstMatch(input);
    if (pc != null) {
      final job = pc[1]!.trim();
      if (!enabled ||
          desk?.enabled != true ||
          desk?.available != true ||
          desk?.busy == true ||
          job.isEmpty ||
          job.length > 160 ||
          Planner.sensitive(line) ||
          privateNoteCommand(job) != null ||
          InterpreterMode.oneTurn(job)) {
        return null;
      }
      _recipient = desk!.deskName;
      return Plan(revision.$1, [
        StepDraft(Kind.desk, job)..checked = false,
      ], now);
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
    if (money == null ||
        !const {'income', 'expense'}.contains(money.action) ||
        money.amount == null ||
        money.amount! <= 0 ||
        Planner.amount(line) != money.amount ||
        line.length > 160) {
      return null;
    }
    final label = line
        .replaceFirst(
          RegExp(r'\d+(?:[.,]\d+)*\s*(?:triệu|tr|k|nghìn|ngàn|đồng|vnd|đ|₫)'),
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
    _canApprove = s.ready || s.kind == Kind.desk;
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
    final d = s.data;
    final detail = switch (s.kind) {
      Kind.remind =>
        'Nhắc ${s.label} ${d['delayMs'] != null ? 'sau ${(d['delayMs'] as int) ~/ 1000} giây' : 'lúc ${stamp(s.at!)}'}${d['ring'] == true ? ', có chuông' : ''}',
      Kind.expense || Kind.income =>
        '${s.kind == Kind.expense ? 'Chi' : 'Thu'} ${dong(d['amount'])}, ${s.label}, ${d['sourceLabel']}, ngày ${d['date']}',
      Kind.taskEdit =>
        'Dời ${s.label} từ ${stamp(DateTime.fromMillisecondsSinceEpoch(d['target']['at']))} sang ${stamp(s.at!)}',
      Kind.taskStop => 'Hủy lịch nhắc ${s.label}',
      Kind.taskDone => 'Đánh dấu xong việc ${s.label}',
      Kind.taskSnooze => 'Hoãn ${s.label} ${d['minutes']} phút',
      Kind.desk => 'Gửi tới ${_recipient ?? 'máy tính'}, ${s.label}',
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
      if (step.kind == Kind.desk) return _sendToDesk(plan);
      return _execute(plan);
    }
    final correction = command.replaceFirst(
      RegExp(r'^(?:sửa thành|đổi thành|lúc) '),
      '',
    );
    final edited = plan.copy();
    final s = edited.steps.single;
    if (s.financial && correction.startsWith('nguồn ')) {
      final key = correction.substring('nguồn '.length);
      const names = ['một', 'hai', 'ba', 'bốn', 'năm'];
      final i = int.tryParse(key) ?? names.indexOf(key) + 1;
      if (i < 1 || i > _sources.length) return _prompt(step);
      s.data.addAll(_sources[i - 1]);
    } else if ((s.financial &&
            RegExp(
              r'^\d+(?:[.,]\d+)*\s*(?:triệu|tr|k|nghìn|ngàn|đồng|vnd|đ|₫)$',
            ).hasMatch(correction)) ||
        (s.kind == Kind.remind &&
            RegExp(
              r'^(?:(?:ngày )?mai )?(?:\d{1,2}\s*(?:giờ|h|:)\s*(?:rưỡi|\d{1,2})?\s*(?:phút)?\s*)?(?:sáng|trưa|chiều|tối|đêm)?$',
            ).hasMatch(correction) &&
            correction.isNotEmpty)) {
      if (edited.correct(correction) != null) return _prompt(step);
    } else {
      return _prompt(step);
    }
    if (!await current() || !await _slot.swap(plan, edited)) return _changed;
    _pending = edited;
    show(edited, false);
    return _prompt(s);
  }

  Future<VoiceReply> _sendToDesk(Plan plan) async {
    if (!await current() ||
        !await _slot.current(plan) ||
        desk?.enabled != true ||
        desk!.busy ||
        desk!.deskName != _recipient) {
      return _changed;
    }
    final claim = plan.copy();
    final step = claim.steps.single;
    step.stage = Stage.running;
    step.data['started'] = DateTime.now().millisecondsSinceEpoch;
    if (!await _slot.swap(plan, claim)) return _changed;
    final result = claim.copy();
    final output = result.steps.single;
    final send =
        await _slot.current(claim) &&
        await current() &&
        desk!.enabled &&
        desk!.deskName == _recipient;
    var ok = false;
    if (send) {
      try {
        ok = await desk!.submit(step.label);
      } catch (_) {
        // A dropped reply may still mean the PC received the request.
        // Leave a reviewable result and never repeat it on a second "yes".
      }
    }
    output.stage = ok ? Stage.done : Stage.uncertain;
    output.result = ok
        ? 'Đã gửi tới máy tính.'
        : 'Hãy kiểm tra Z Desk trước khi gửi lại.';
    if (!await _slot.swap(claim, result)) return _changed;
    show(result, false);
    return _answer(output);
  }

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

  VoiceReply _say(String text) {
    _last = text;
    return VoiceReply(text, keepDetails: _pending != null);
  }
}
