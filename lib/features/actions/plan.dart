import 'dart:convert';

import 'package:moneyflow/command.dart';
import 'package:moneyflow/finance.dart';
import 'package:uuid/uuid.dart';

import '../chat_log/vietnamese_fold.dart';
import '../memory/interpreter_mode.dart';
import '../music/music_commands.dart';
import '../music/youtube_link.dart';
import '../tasks/task_schedule.dart';
import '../tasks/lunar.dart';
import 'guess.dart';

part 'agenda.dart';
part 'alarm_commands.dart';
part 'ideas.dart';
part 'lunar_commands.dart';
part 'offline_commands.dart';
part 'phrases.dart';
part 'reminder_days.dart';

typedef Json = Map<String, dynamic>;

enum Kind {
  expense,
  income,
  remind,
  tasksToday,
  lunarAnswer,
  taskDone,
  taskSnooze,
  taskEdit,
  taskStop,
  music,
  countdown,
  cancelCountdown,
  remaining,
  alarms,
  alarmChange,
  money,
  desk,
  memory,
  unknown,
}

enum Stage { draft, running, done, retry, uncertain, skipped, clarify, failed }

String two(int n) => n.toString().padLeft(2, '0');
String stamp(DateTime d) =>
    '${two(d.hour)}:${two(d.minute)} · ${two(d.day)}/${two(d.month)}/${d.year}';
String dong(int value) =>
    '${value.toString().replaceAllMapped(RegExp(r"(\d)(?=(\d{3})+$)"), (m) => "${m[1]}.")} ₫';

class StepDraft {
  StepDraft(this.kind, this.label, {Json? data})
    : id = const Uuid().v4(),
      data = data ?? {};
  StepDraft.load(Json row)
    : id = row['id'],
      kind = Kind.values.byName(row['kind']),
      label = row['label'],
      data = row['data'],
      checked = row['checked'],
      stage = Stage.values.byName(row['stage']),
      result = row['result'];
  final String id;
  final Kind kind;
  String label;
  final Json data;
  bool checked = true;
  Stage stage = Stage.draft;
  String result = '';
  bool get financial => kind == Kind.expense || kind == Kind.income;
  bool get editable => stage == Stage.draft || stage == Stage.retry;
  bool get separate =>
      [Kind.money, Kind.desk, Kind.memory, Kind.unknown].contains(kind);
  bool get readOnly => [
    Kind.remaining,
    Kind.alarms,
    Kind.tasksToday,
    Kind.lunarAnswer,
  ].contains(kind);
  bool get taskChange => [
    Kind.taskDone,
    Kind.taskSnooze,
    Kind.taskEdit,
    Kind.taskStop,
  ].contains(kind);
  bool get reminderTime => kind == Kind.remind || kind == Kind.taskEdit;
  bool get repeating => data['rule'] != null && data['rule'] != 'once';
  DateTime? get at => data['at'] == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(data['at']);
  DateTime get day =>
      at ?? DateTime.fromMillisecondsSinceEpoch(data['day'] as int);
  bool get ready {
    if (separate || label.trim().isEmpty) return false;
    if (financial) {
      return label.length <= 2000 &&
          data['source'] != null &&
          (data['amount'] ?? 0) > 0 &&
          data['amount'] <= maxPosting &&
          validBusinessDate(data['date']);
    }
    if (taskChange && data['target'] == null) return false;
    if (kind == Kind.alarmChange) return data['targets'] != null;
    if (reminderTime) {
      return at != null &&
          data['ambiguous'] != true &&
          label.length <= 200 &&
          (!(repeating &&
                  data['rule'] == 'yearly' &&
                  data['calendar'] != 'lunar' &&
                  data['ruleDay'] == 29 &&
                  data['ruleMonth'] == 2) ||
              data.containsKey('leapMarch'));
    }
    return true;
  }

  Json toJson() => {
    'id': id,
    'kind': kind.name,
    'label': label,
    'data': data,
    'checked': checked,
    'stage': stage.name,
    'result': result,
  };
  void setTime(DateTime? d) {
    if (d == null) {
      data.remove('at');
      data.remove('ambiguous');
      result = 'Không đổi được ngày âm.';
      return;
    }
    data['at'] = d.millisecondsSinceEpoch;
    data['zone'] = d.timeZoneOffset.inMinutes;
    data['localTime'] = '${two(d.hour)}:${two(d.minute)}';
    data.remove('ambiguous');
    data.remove('delayMs');
    data.remove('wallDate');
    data.remove('keepSchedule');
  }
}

class Plan {
  Plan(
    this.session,
    this.steps,
    DateTime now, {
    this.immediate = false,
    this.guess,
  }) : id = const Uuid().v4(),
      created = now.millisecondsSinceEpoch;
  Plan.load(Json row)
    : immediate = row['immediate'] == true,
      session = row['session'],
      id = row['id'],
      created = row['created'],
      steps = [for (final s in row['steps']) StepDraft.load(s)],
      guess = row['guess'],
      revision = row['revision'];
  final String id;
  final int session, created;
  final bool immediate;
  final List<StepDraft> steps;

  /// Thẻ "Mình hiểu là…": câu người dùng nói (`heard`), câu lệnh tương ứng
  /// (`command`) và có nên học cách nói này không (`learn`).
  final Json? guess;
  int revision = 0;

  /// Người dùng đã sửa thẻ, nên câu lệnh ban đầu không còn đúng để học.
  void touched() => guess?.remove('command');

  /// Z nghe ra phần đầu nhưng chưa hiểu trọn câu, nên có thể nhờ AI.
  bool get unclear =>
      steps.length == 1 && steps.single.data['unclear'] == true;
  List<StepDraft> get chosen =>
      steps.where((s) => s.editable && s.checked).toList();
  bool get busy => steps.any((s) => s.stage == Stage.running);
  int get expires => created + 600000;
  String encode() => jsonEncode({
    if (immediate) 'immediate': true,
    'guess': ?guess,
    'session': session,
    'id': id,
    'created': created,
    'revision': revision,
    'steps': steps,
  });
  static Plan decode(String value) => Plan.load(jsonDecode(value));
  Plan copy() => decode(encode());

  String? correct(String input) {
    final text = Planner.normalize(input);
    final pending = steps.where((s) => s.editable && !s.separate).toList();
    if (pending.any((s) => s.reminderTime) &&
        Planner._multipleWeekdays.hasMatch(text)) {
      return Planner._singleWeekdayNotice;
    }
    if (RegExp('chỉ nhắc|không (?:cần )?ghi|bỏ (?:ghi|khoản)').hasMatch(text) &&
        pending.any((s) => s.kind == Kind.remind)) {
      for (final s in pending) {
        s.checked = s.kind == Kind.remind;
      }
      return null;
    }
    if (RegExp('chỉ ghi|bỏ nhắc|không (?:cần )?nhắc').hasMatch(text) &&
        pending.any((s) => s.financial)) {
      for (final s in pending) {
        s.checked = s.financial;
      }
      return null;
    }
    final amount = Planner.amount(text);
    final hasClock =
        Planner.clock.hasMatch(text) ||
        RegExp(r'^(?:buổi )?(sáng|trưa|chiều|tối|đêm)$').hasMatch(text);
    final money = pending.where((s) => s.financial).toList();
    final times = pending.where((s) => s.reminderTime).toList();
    if ((amount != null && money.length != 1) ||
        (hasClock && times.length != 1)) {
      return 'Chọn Sửa trên đúng mục cần đổi.';
    }
    if (hasClock) {
      final item = times.single;
      final createdAt = DateTime.fromMillisecondsSinceEpoch(created);
      final choice = Planner.time(
        text,
        text.contains('mai') ? createdAt : item.day,
        edit: true,
        midnightReference: item.data['implicitDate'] == true ? createdAt : null,
      );
      if (choice == null) return 'Chọn giờ trên dòng nhắc việc.';
      item.setTime(
        item.repeating
            ? nextTaskPreview(createdAt, choice.$1, item.data)
            : choice.$1,
      );
      item.data['ambiguous'] = choice.$2;
      if (!choice.$2 && !item.repeating) {
        final next = Planner.upcoming(choice.$1, createdAt, item.data);
        if (next != choice.$1) item.setTime(next);
      }
    }
    if (amount != null) money.single.data['amount'] = amount;
    if (!hasClock && amount == null) {
      return 'Chọn Sửa, Hủy hoặc bấm xác nhận trên thẻ.';
    }
    return null;
  }
}

class Planner {
  /// Lời nhắc không nói ngày mà giờ đó hôm nay đã qua thì là ngày mai. Áp dụng
  /// lúc đặt thẻ và lúc chọn hoặc sửa giờ, [parse] chỉ đọc đúng giờ đã nói.
  static DateTime upcoming(DateTime at, DateTime now, Json data) =>
      data['implicitDate'] == true && !at.isAfter(now)
      ? DateTime(at.year, at.month, at.day + 1, at.hour, at.minute)
      : at;

  static final clock = RegExp(
    r'(?<![\p{L}\p{N}_])(\d{1,2})\s*(?:giờ|h(?![\p{L}])|:)[ ]*'
    r'(rưỡi|\d{1,2})?\s*(?:phút)?\s*(sáng|tối|chiều|trưa|đêm)?',
    unicode: true,
  );
  static final _amount = RegExp(
    r'(\d+(?:[.,]\d+)*)\s*(triệu|tr|k|nghìn|ngàn|đồng|vnd|đ|₫)(?=\s|[,!.?]|$)',
  );
  static const _digits = {
    'một': 1,
    'hai': 2,
    'ba': 3,
    'bốn': 4,
    'năm': 5,
    'sáu': 6,
    'bảy': 7,
    'tám': 8,
    'chín': 9,
  };
  static final _digit = '(?:${_digits.keys.join('|')})';
  static final _tens = '(?:mười|(?:${_digits.keys.skip(1).join('|')}) mươi)';
  static final _twoDigits = '$_tens(?: (?:$_digit|mốt|tư|lăm))?';
  static final _number =
      '(?:$_digit trăm(?: $_twoDigits)?|$_twoDigits|$_digit)';
  static final _spokenNumber = RegExp(
    r'(?<!\S)'
    '$_number'
    r'(?= (?:giờ|rưỡi|phút|giây|triệu|nghìn|ngàn)(?![\p{L}\p{N}_]))',
    unicode: true,
  );

  static String _numberValue(Match match) {
    var total = 0;
    var digit = 0;
    for (final word in match[0]!.split(' ')) {
      switch (word) {
        case 'trăm':
          total += digit * 100;
          digit = 0;
        case 'mười':
          total += 10;
        case 'mươi':
          total += digit * 10;
          digit = 0;
        default:
          digit = switch (word) {
            'mốt' => 1,
            'tư' => 4,
            'lăm' => 5,
            _ => _digits[word]!,
          };
      }
    }
    return (total + digit).toString();
  }

  // "Tiếng" is an hour only inside a delay. Elsewhere it may be a language or
  // a sound in the name of a task.
  static final _delayHours = RegExp(
    '(?<=(?:^| )(?:\\d+|nửa|$_number) )tiếng'
    '(?=(?: rưỡi| (?:\\d+|$_number) phút)? nữa(?: |,|\$))|'
    '(?<=(?:^| )sau (?:\\d+|nửa|$_number) )tiếng(?= |,|\$)',
  );
  static final _delay = RegExp(
    r'(?<!\S)(?<!thêm )(sau )?(?:(nửa) giờ|(\d+) giờ(?: (?:(rưỡi)|(\d+) phút))?|'
    r'(\d+) (phút|giây)(?: (rưỡi))?)( nữa)?(?= |,|$)',
  );

  /// Write "30 phút nữa" and "sau 1 giờ rưỡi" as one "sau N đơn vị".
  static String _delays(String line) {
    for (final m in _delay.allMatches(line)) {
      if (m[1] == null && m[9] == null) continue;
      // "Nhắc lúc 8 giờ học thêm 30 phút nữa" already has its own time.
      if (m[1] == null &&
          clock.hasMatch(line.replaceRange(m.start, m.end, ' '))) {
        return line;
      }
      int read(int group) => int.tryParse(m[group] ?? '') ?? 0;
      final minutes = m[2] != null
          ? 30
          : m[3] != null
          ? read(3) * 60 + (m[4] != null ? 30 : read(5))
          : read(6);
      final delay = m[3] != null && m[4] == null && m[5] == null
          ? '${read(3)} giờ'
          : m[7] == 'giây'
          ? '$minutes giây'
          : m[8] != null
          ? '${minutes * 60 + 30} giây'
          : '$minutes phút';
      return line.replaceRange(m.start, m.end, 'sau $delay');
    }
    return line;
  }

  // Hai cách đặt dấu của cùng một chữ, và vài cách viết tắt của giờ phút.
  static final _spelling = RegExp(
    r'(?<!\p{L})(?:huỷ|xoá)(?!\p{L})',
    unicode: true,
  );
  static final _shortHours = RegExp(r'(?<=^| )(\d{1,2}) ?h ?(\d{1,2})?(?= nữa)');
  static final _shortMinutes = RegExp(
    r"(?<=(?:^| )\d{1,4}) ?(?:p|ph|')(?= nữa(?: |,|$))|"
    r"(?<=(?:^| )sau \d{1,4}) ?(?:p|ph|')(?= |,|$)",
  );
  // "Tuần sau 9 giờ" là 9 giờ của tuần sau, "sau 9 giờ sáng" là một giờ trong
  // ngày. Cả hai đều không phải 9 giờ nữa.
  static final _notDelay = RegExp(
    r'(?<=(?:^| )(?:tuần|tháng) sau )(?=\d{1,2}(?: ?giờ| ?h| rưỡi|:\d))|'
    r'(?<=^| )(?<!(?:tuần|tháng) )sau (?=\d{1,2} ?(?:giờ|h)(?: ?\d{1,2}(?: phút)?| rưỡi)? '
    r'(?:sáng|trưa|chiều|tối|đêm)(?= |,|$))',
  );
  static final _before = RegExp(
    r'(?<=^| |,)(\d{1,2}) ?(?:giờ|h) kém '
    '(\\d{1,2}|$_twoDigits|$_digit)(?: phút)?(?= |,|\$)',
  );

  // "7 giờ kém 15" là 6 giờ 45.
  static String _beforeHour(Match m) {
    final hour = int.parse(m[1]!);
    final minutes =
        int.tryParse(m[2]!) ??
        int.parse(
          m[2]!.replaceAllMapped(
            RegExp('^$_twoDigits\$|^$_digit\$'),
            _numberValue,
          ),
        );
    if (hour > 24 || minutes < 1 || minutes > 59) return m[0]!;
    final earlier = switch (hour) {
      0 => 23,
      1 => 12,
      _ => hour - 1,
    };
    return '$earlier giờ ${60 - minutes}';
  }

  static String normalize(String text) {
    final line = _delays(
      InterpreterMode.command(text)
          .toLowerCase()
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim()
          .replaceFirst(RegExp(r'[.?!]+$'), '')
          .replaceAllMapped(
            _spelling,
            (m) => m[0] == 'huỷ' ? 'hủy' : 'xóa',
          )
          .replaceAllMapped(
            _shortHours,
            (m) => '${m[1]} giờ${m[2] == null ? '' : ' ${m[2]} phút'}',
          )
          .replaceAll(_shortMinutes, ' phút')
          .replaceAll(_delayHours, 'giờ')
          .replaceAllMapped(_spokenNumber, _numberValue)
          .replaceAllMapped(_before, _beforeHour)
          .replaceAll(_notDelay, 'lúc '),
    );
    return Phrases.reminder(
      line.replaceAllMapped(
        RegExp(r'(\d+) rưỡi'),
        (m) => '${m[1]} giờ rưỡi',
      ),
    );
  }

  static int? amount(String text) {
    final found = _amount.allMatches(normalize(text)).toList();
    if (found.length != 1) return null;
    final m = found.single;
    return MoneyCommand.parse('chi ${m[1]} ${m[2]}')?.amount;
  }

  static (DateTime, bool)? time(
    String input,
    DateTime now, {
    bool edit = false,
    bool civil = false,
    DateTime? midnightReference,
  }) {
    final text = normalize(input);
    final after = RegExp(r'sau (\d+) (phút|giờ|giây)').firstMatch(text);
    if (after != null) {
      final n = int.tryParse(after[1]!) ?? 0;
      if (n < 1 || n > 100000) return null;
      return (
        now.add(
          Duration(
            seconds:
                n *
                (after[2] == 'giờ'
                    ? 3600
                    : after[2] == 'phút'
                    ? 60
                    : 1),
          ),
        ),
        false,
      );
    }
    final m = clock.firstMatch(text);
    if (m == null && !edit) return null;
    var h = m == null ? now.hour : int.parse(m[1]!);
    final min = m == null
        ? now.minute
        : m[2] == 'rưỡi'
        ? 30
        : int.tryParse(m[2] ?? '') ?? 0;
    final part =
        m?[3] ??
        RegExp(r'(?:^| )(sáng|chiều|trưa|tối|đêm)(?= |$)').firstMatch(text)?[1];
    if (h > 23 || min > 59 || (m == null && part == null)) return null;
    // A period-only correction reuses the draft's 12-hour clock face.
    if (m == null) h = (h - 1) % 12 + 1;
    final midnight = h == 12 && min == 0 && (part == 'tối' || part == 'đêm');
    if (part != null && h >= 1 && h <= 12) {
      h = switch (part) {
        'sáng' => h % 12,
        'trưa' when h >= 10 => h,
        'đêm' when h <= 5 => h,
        'đêm' || 'tối' when h == 12 => 0,
        _ => h % 12 + 12,
      };
    }
    final date = civil ? DateTime.utc : DateTime.new;
    final tomorrow = RegExp(r'(^| )mai( |$)').hasMatch(text);
    final reference = edit ? midnightReference : now;
    final nextMidnight =
        midnight &&
        reference != null &&
        !text.contains('hôm nay') &&
        DateTime(now.year, now.month, now.day).isBefore(reference);
    final day = date(
      now.year,
      now.month,
      now.day + (tomorrow || nextMidnight ? 1 : 0),
      h,
      min,
    );
    return (
      day,
      part == null && h > 0 && h <= 12 && !(m?[0]?.contains(':') ?? false),
    );
  }

  static const _command =
      r'(?:nhắc|xong việc|hoãn |sửa (?:việc |nhắc )|hủy (?:việc |nhắc )|'
      r'hôm nay còn việc|đặt|mua |chi |thu |đổ xăng|ăn |uống |ghi |ghi nhớ|'
      r'lưu |nhận |mở |phát |bật |tắt |dừng |tạm dừng|bài |chuyển |đếm |hẹn |'
      r'xem |liệt kê |bộ đếm|máy tính|giao |sao lưu|khôi phục|kiểm tra|cho |'
      r'phân tích |rút gọn |tóm tắt |viết |dịch |translate |giải thích |tải |trả |gửi |gọi |báo thức|z desk|hủy bộ đếm|tiếp tục nhạc|'
      r'xóa (?:báo thức|việc |nhắc )|dem nguoc|hen gio|(?:mo|phat|bat|tat|tam dung|dung) nhac|xem bao thuc|bai (?:sau|truoc))';
  static const _negation = r'(?:đừng|không|chớ|thôi|khỏi) (?:cần )?';
  static const _prefixedNegation =
      r'(?:(?:anh|tôi|mình|em|hãy|làm ơn|vui lòng|xin|giúp|'
      r'hôm nay|ngày mai|mai|nay|buổi|sáng|trưa|chiều|tối|đêm|lúc|vào|'
      r'ngày \d{1,2}(?:/\d{1,2}(?:/\d{4})?)?|'
      r'\d{1,2}\s*(?:giờ|h|:)\s*(?:\d{1,2}|rưỡi)?) )*'
      '$_negation(?=$_command)';
  static final _delimiter = RegExp(
    r'\s*(?:[;\n]|,(?!\d)|\s+(?:và|rồi|với|sau đó|va|roi)\s+)\s*'
    '(?=$_prefixedNegation|'
    r'(?:(?:còn|chỉ|hãy|giúp anh|đừng|không cần|anh|tôi|mình|ngày mai|mai|'
    r'hôm nay|sáng|chiều|tối|lúc|\d{1,2}(?:\s*giờ|h|:)\s*(?:\d{1,2}|rưỡi)?)\s+)*'
    '$_command)',
    caseSensitive: false,
  );
  static final _private = RegExp(
    r'\d\s*(?:k|nghìn|ngàn|triệu|đồng|₫|vnd|đ)(?=\s|[,.!?]|$)|tiền|moneyflow|tài chính|thu chi|sổ chi|số dư|lương|công nợ|trả nợ|chi tiêu|xăng|trả thẻ',
  );
  // Only skip introductory words. Once a command starts, negation can be
  // part of its content, e.g. "nhắc anh không quên mang chìa khóa".
  static final _negative = RegExp(
    '^(?:$_prefixedNegation|(?:anh |tôi |mình )?$_negation)',
  );
  static bool sensitive(String line) =>
      !MoneyCommand.general(line) &&
      (_private.hasMatch(line) || MoneyCommand.parse(line) != null);

  static final _writing = RegExp(
    r'^(?:(?:hay|giup minh|giup toi|giup|nho|vui long) )*'
    r'(?:dich|translate|rut gon|tom tat|giai thich|viet|soan|phan tich (?:chuyen )?sau)(?:[ :]|$)',
  );

  /// Câu chỉ nhờ AI đọc hoặc viết chữ. Nội dung đi kèm không phải lệnh, nên
  /// không đưa qua phần xử lý tại máy.
  static bool forAi(String input) {
    if (InterpreterMode.after(null, input) != null ||
        InterpreterMode.service(input)) {
      return false;
    }
    if (_writing.hasMatch(foldVietnamese(normalize(input)))) return true;
    final lines = input.trim().split('\n');
    return lines.length > 1 &&
        !_pasted(input) &&
        !isLocalTask(lines.first) &&
        OfflineCommands.read(lines.first) == null;
  }

  /// Thu chi và ghi chú riêng ở lại điện thoại, kể cả khi nằm giữa câu dài.
  static bool keepsLocal(String input) =>
      foldVietnamese(input).contains(RegExp(r'ghi chu (?:rieng|bi mat)')) ||
      input.split('\n').map(normalize).any((line) => line.isNotEmpty && _money(line));

  // "Mình còn nợ ai" không có số tiền nên phần nhận lệnh thu chi bỏ qua, nhưng
  // vẫn là chuyện tiền bạc của người dùng.
  static bool _money(String line) =>
      sensitive(line) ||
      _owing.hasMatch(line) && !MoneyCommand.general(line);
  static final _owing = RegExp(
    r'(?:còn|đang|mắc) nợ|nợ ai|thẻ tín dụng|chuyển khoản|(?:^| )(?:cho|đi|khoản) vay ',
  );

  // Phần nào Z tự làm được thì cả câu vẫn do Z xử lý tại máy.
  static bool _acts(String part) =>
      _reminder.hasMatch(part) ||
      AgendaSpan.read(part) != null ||
      _change.hasMatch(part) ||
      AlarmCommands._change.hasMatch(part) ||
      _lunarIntent(part) ||
      RegExp('^(?:ghi nhớ |máy tính|z desk|giao .*máy tính)').hasMatch(part) ||
      OfflineCommands.protected(part) ||
      OfflineCommands.read(part) != null;

  /// Thẻ chờ bấm Làm cho một câu lệnh AI hoặc gợi ý viết ra.
  static Plan? proposal(
    String command,
    int session,
    DateTime now, {
    required String heard,
    bool learn = true,
  }) {
    final plan = Guess.usable(command) == null
        ? null
        : parse(command, session, now);
    return plan == null
        ? null
        : Plan(
            session,
            plan.steps,
            now,
            guess: {'heard': heard, 'command': command, 'learn': learn},
          );
  }

  /// Z vừa hỏi lại "bao lâu" hoặc "mấy lượt" thì ghép câu trả lời vào câu trước.
  static Plan? resume(Plan? previous, String text, int session, DateTime now) {
    if (previous == null ||
        !previous.immediate ||
        previous.steps.length != 1 ||
        previous.expires <= now.millisecondsSinceEpoch ||
        text.length > 40) {
      return null;
    }
    final step = previous.steps.single;
    final open = step.stage == Stage.clarify ? step.data['heard'] : null;
    if (open is! String) return null;
    for (final tail in [text, '$text lượt']) {
      final plan = parse('$open $tail', session, now);
      if (plan != null && plan.steps.single.kind == Kind.countdown) {
        return plan;
      }
    }
    return null;
  }

  static StepDraft _manual(String text) =>
      StepDraft(Kind.unknown, text)..checked = false;
  static final _reminder = RegExp(
    r'^(?:(?:hãy|chỉ|z ơi) )?(?:nhắc |đặt (?:lời )?nhắc |.{0,55} nhắc (?:anh|tôi|mình)|(?:mai|sáng|trưa|chiều|tối|đêm|ngày mai|hôm nay|lúc|vào|đến|cứ|mỗi|hàng|hằng|thứ (?:hai|ba|tư|năm|sáu|bảy|[2-7])|chủ nhật|cuối tuần|tuần (?:sau|tới)|ngày (?:kia|mốt|\d\S*)|\d+ (?:ngày|tuần) nữa|mùng|rằm|giỗ|sau \d+ (?:giờ|phút|giây|ngày|tuần)|\d{1,2} ?(?:giờ|h|:)\S*|\d+ (?:tiếng|phút|giờ) (?:một|1) lần) .{0,45}nhắc |\d+ (?:tiếng|phút|giờ) (?:một|1) lần nhắc )',
  );

  // "Hàng ngày 23 giờ nhắc nhập thu chi": trước chữ nhắc chỉ có thời điểm, nên
  // phần sau là tên việc, không phải một khoản tiền.
  static final _timedReminder = RegExp(
    r'^(?:(?:nhắc|mỗi|hàng|hằng|ngày|tuần|tháng|năm|thứ (?:hai|ba|tư|năm|sáu|bảy|[2-7])|chủ nhật|sáng|trưa|chiều|tối|đêm|mai|hôm|nay|lúc|vào|đến|cứ|sau|thì|là|giờ|phút|giây|rưỡi|h|\d{1,2}(?:[:/]\d{1,2}|h\d{0,2})?),? )*nhắc ',
  );
  static final _change = RegExp(
    r'^(xong việc|hoãn(?: việc| nhắc)?|sửa (?:việc|nhắc)|hủy (?:việc|nhắc)|dừng (?:việc|nhắc|chuỗi))(?: |$)(.*)$',
  );
  static final _repeat = RegExp(
    r'(?:mỗi|hằng|hàng) (?:(?:sáng|trưa|chiều|tối|đêm) )?(?:(?:tuần (?:vào )?)?(?:thứ (?:hai|ba|tư|năm|sáu|bảy|[2-7])|chủ nhật)|ngày|tuần|tháng(?: (?:vào )?ngày \d{1,2})?|năm(?: (?:vào )?(?:ngày )?\d{1,2}/\d{1,2})?|sáng|trưa|chiều|tối|đêm)',
  );
  static const _singleWeekdayNotice =
      'Bản này chỉ nhắc một thứ trong tuần. Hãy tạo nhắc riêng cho từng thứ.';
  static const _weekdayNumber = r'(?:hai|ba|tư|năm|sáu|bảy|[2-7])';
  static final _multipleWeekdays = RegExp(
    r'(?:^| )(?:ngày thường|(?:các )?ngày làm việc|các ngày trong tuần)(?= |$)|'
    '(?:thứ $_weekdayNumber|chủ nhật)'
    r'\s*(?:,|và |đến |tới |qua |[-–—])\s*'
    '(?:thứ $_weekdayNumber|chủ nhật|$_weekdayNumber)'
    r'(?=\s|[,.;!?]|$)|'
    // "Thứ 2 4 6", "thứ 246". Số đứng trước chữ giờ không phải là thứ.
    r'thứ [2-7](?:[2-7]{1,5}|(?: [2-7](?! ?(?:giờ|h|:)))+)(?=\s|[,.;!?]|$)',
  );
  static final _bareWeekdays = RegExp(
    r'^(?:(?:mỗi|hằng|hàng|từ|vào) )?(?:thứ |chủ nhật|ngày thường|(?:các )?ngày làm việc|các ngày trong tuần)',
  );
  static final _relative = RegExp(r'sau (\d+) (phút|giờ|giây)');

  static bool isToday(String line) => AgendaSpan.read(line) == AgendaSpan.today;

  static bool isLocalTask(String input) {
    final text = normalize(input);
    final positive = text
        .replaceFirst(_negative, '')
        .replaceFirst(RegExp(r'^cần '), '');
    if (_lunarIntent(positive)) return true;
    if (AgendaSpan.read(positive) != null ||
        _change.hasMatch(positive) ||
        AlarmCommands.read(positive, DateTime.now()) != null) {
      return true;
    }
    if (RegExp('trả thẻ|trả nợ|moneyflow|tài chính').hasMatch(positive)) {
      return false;
    }
    return _reminder.hasMatch(positive) ||
        _bareWeekdays.hasMatch(positive) &&
            _multipleWeekdays.hasMatch(positive) ||
        positive.startsWith('mỗi ') && clock.hasMatch(positive) ||
        positive != text &&
            (positive.startsWith('đặt báo thức') ||
                RegExp(r'(?:^| )nhắc(?: |$)').hasMatch(positive));
  }

  static Json? _repeatFields(String text) {
    final rule = _repeat.firstMatch(text)?[0];
    if (rule == null) return null;
    final weekday = RegExp(r'thứ (hai|ba|tư|năm|sáu|bảy|[2-7])')
        .firstMatch(rule)?[1];
    if (weekday != null || rule.contains('chủ nhật')) {
      const names = ['hai', 'ba', 'tư', 'năm', 'sáu', 'bảy'];
      return {
        'rule': 'weekly',
        'ruleDay': weekday == null
            ? 7
            : int.tryParse(weekday) != null
            ? int.parse(weekday) - 1
            : names.indexOf(weekday) + 1,
      };
    }
    if (rule.contains('tháng')) {
      final day = int.tryParse(RegExp(r'\d+').firstMatch(rule)?[0] ?? '');
      return day != null && day >= 1 && day <= 31
          ? {'rule': 'monthly', 'ruleDay': day}
          : {};
    }
    if (rule.contains('năm')) {
      final date = RegExp(r'(\d{1,2})/(\d{1,2})').firstMatch(rule);
      if (date == null) return {};
      final day = int.parse(date[1]!), month = int.parse(date[2]!);
      final value = DateTime(2000, month, day);
      return value.month == month && value.day == day
          ? {'rule': 'yearly', 'ruleDay': day, 'ruleMonth': month}
          : {};
    }
    return rule.contains('tuần') ? {} : {'rule': 'daily'};
  }

  static String _originalCase(String label, String original) {
    if (label.isEmpty) return label;
    final words = original.split(RegExp(r'\s+'));
    var offset = 0;
    return label
        .split(' ')
        .map((word) {
          final next = words.indexWhere((w) => w.toLowerCase() == word, offset);
          if (next < 0) return word;
          offset = next + 1;
          return words[next];
        })
        .join(' ');
  }

  static StepDraft _remind(String said, String original, DateTime now) {
    final text = Days.hideNames(Days.written(said));
    if (_multipleWeekdays.hasMatch(text)) return _manual(_singleWeekdayNotice);
    if (Phrases.interval.hasMatch(text)) {
      return _manual(
        'Z chưa nhắc lặp theo khoảng giờ. Hãy chọn giờ cố định mỗi ngày, hoặc dùng “Đếm ngược 2 giờ 6 lượt”.',
      );
    }
    final clocks = clock.allMatches(text).toList();
    if (clocks.length > 1 &&
        RegExp(r'^\s*(?:và|,)\s*(?:lúc |vào )?$')
            .hasMatch(text.substring(clocks[0].end, clocks[1].start))) {
      return _manual('Mỗi lời nhắc chỉ có một giờ. Hãy tạo riêng từng giờ.');
    }
    if (RegExp(r'(?:^| )hôm nay(?: và|,) (?:ngày )?mai(?= |$)').hasMatch(text)) {
      return _manual('Mỗi lời nhắc chỉ có một ngày. Hãy tạo riêng từng ngày.');
    }
    final repeat = _repeatFields(text);
    if (repeat != null && repeat.isEmpty) {
      return _manual(
        'Ghi rõ thứ trong tuần, ngày trong tháng hoặc ngày/tháng lặp.',
      );
    }
    final relative = _relative.firstMatch(text);
    if (repeat != null && relative != null) {
      return _manual('Chọn giờ địa phương cho nhắc lặp.');
    }
    final explicit = RegExp(r'(?:ngày )?(\d{1,2})/(\d{1,2})(?:/(\d{4}))?')
        .firstMatch(text);
    final dayOfMonth = RegExp(r'(?:^| )ngày (\d{1,2})(?= |$)').firstMatch(text);
    final tomorrow = RegExp(r'(^| )mai( |$)').hasMatch(text);
    var date = DateTime(now.year, now.month, now.day + (tomorrow ? 1 : 0));
    if (repeat == null && (explicit != null || dayOfMonth != null)) {
      final day = int.parse(explicit?[1] ?? dayOfMonth![1]!);
      final month = explicit == null ? now.month : int.parse(explicit[2]!);
      final past = month < now.month || (month == now.month && day < now.day);
      final year = int.tryParse(explicit?[3] ?? '') ?? now.year;
      // "Ngày 5" đã qua là ngày 5 tháng sau, "5/1" đã qua là năm sau.
      date = explicit == null
          ? DateTime(year, month + (past ? 1 : 0), day)
          : DateTime(year + (explicit[3] == null && past ? 1 : 0), month, day);
      if (date.day != day || explicit != null && date.month != month) {
        return _manual('Ngày nhắc không hợp lệ.');
      }
    }
    final dated =
        repeat != null ||
        explicit != null ||
        dayOfMonth != null && Days._monthDay.firstMatch(text) == null ||
        tomorrow ||
        relative != null ||
        text.contains('hôm nay');
    final chosen = dated ? null : Days.read(text, now);
    if (chosen?.issue case final issue?) return _manual(issue);
    if (chosen?.day case final day?) date = day;
    final timeText = text.replaceAll(
      RegExp(r'(?:^| )(?:ngày )?\d{1,2}/\d{1,2}(?:/\d{4})?(?= |$)'),
      ' ',
    );
    final implicitDate =
        explicit == null &&
        dayOfMonth == null &&
        !tomorrow &&
        chosen?.day == null &&
        !text.contains('hôm nay');
    final when = time(timeText, now, civil: repeat != null);
    var title = text
        .replaceFirst(
          RegExp(r'^.*?nhắc\s*(?:cho |giúp )?(?:(?:anh|tôi|mình|em) )?'),
          '',
        )
        .replaceAll(chosen?.said ?? _never, ' ')
        .replaceAll(_repeat, '')
        .replaceAll(_relative, '')
        .replaceAll(clock, '')
        .replaceAll(
          RegExp(
            r'(?:^| )(?:vào|lúc|(?<! ăn )(?:sáng|trưa|chiều|tối|đêm) (?:hôm nay|ngày mai|mai)|ngày mai|mai|hôm nay|ngày \d{1,2}|(?:ngày )?\d{1,2}/\d{1,2}(?:/\d{4})?)(?= |$)',
          ),
          ' ',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    title = title
        .replaceFirst(RegExp(r' (?:nhé|nha|nhá|ạ)$'), '')
        .replaceFirst(RegExp(r'^(?:là|rằng|thì) '), '')
        .replaceFirst(RegExp(r'(?: (?:vào|lúc|đến|cứ|đúng|khoảng|tầm))+$'), '');
    if (repeat != null) {
      title = title
          .replaceAll(
            RegExp(
              r'^(?:sáng|chiều|tối|trưa) |(?<!(?:^| )ăn) (?:sáng|chiều|tối|trưa)$',
            ),
            '',
          )
          .trim();
    }
    title = Days.showNames(title).replaceAll(RegExp(r'\s+'), ' ').trim();
    // "Nhắc mình sau 10 phút" không nói việc gì, Z vẫn hẹn được đúng lúc.
    if (title.isEmpty && relative != null) title = 'đến giờ';
    final step = StepDraft(
      Kind.remind,
      _originalCase(title, original),
      data: {
        'day': date.millisecondsSinceEpoch,
        if (implicitDate) 'implicitDate': true,
        ...?repeat,
      },
    );
    if (when != null) {
      final (at, ambiguous) = when;
      var once = relative != null || implicitDate
          ? at
          : DateTime(date.year, date.month, date.day, at.hour, at.minute);
      if (chosen?.rolls == true && !once.isAfter(now)) {
        once = DateTime(at.year, at.month, date.day + 7, at.hour, at.minute);
      }
      step.setTime(repeat == null ? once : nextTaskPreview(now, at, repeat));
      step.data['localTime'] = '${two(at.hour)}:${two(at.minute)}';
      step.data['ambiguous'] = ambiguous;
      if (relative != null) {
        step.data['delayMs'] = at.difference(now).inMilliseconds;
      }
    }
    return step;
  }

  static final _never = RegExp(r'(?!)');

  /// Ngày mới trong câu sửa: "8/1", "thứ 7", "ngày kia".
  static DateTime? _editDay(String text, DateTime now) {
    final written = RegExp(r'(?<=^| )(\d{1,2})/(\d{1,2})(?:/(\d{4}))?(?= |$)')
        .firstMatch(text);
    if (written == null) return Days.read(text, now).day;
    final day = int.parse(written[1]!), month = int.parse(written[2]!);
    final past = month < now.month || month == now.month && day < now.day;
    final date = DateTime(
      int.tryParse(written[3] ?? '') ?? now.year + (past ? 1 : 0),
      month,
      day,
    );
    return date.day == day && date.month == month ? date : null;
  }

  static final _snooze = RegExp(
    r' (?:(?:sau|thêm|lại|khoảng) )*(?:(\d+) ?(?:phút|ph|p)|'
    '(\\d+|$_number) ?(?:tiếng|giờ|h)(?: ?(rưỡi|\\d{1,2})(?: phút)?)?|'
    r'(nửa) (?:tiếng|giờ))(?: nữa)?$',
  );
  static final _until = RegExp(r'^(.*) (?:đến|tới|sang|qua) (.+)$');

  // Phần sau "đến", "sang" chỉ gồm ngày và giờ, nên là lúc nhắc mới.
  static bool _onlyWhen(String text, DateTime now) {
    final day = Days.read(text, now);
    return day.issue == null &&
        text
            .replaceAll(day.said ?? _never, ' ')
            .replaceAll(clock, ' ')
            .replaceAll(
              RegExp(
                r'(?<=^| )(?:lúc|vào|ngày|mai|hôm nay|nay|sáng|trưa|chiều|tối|đêm|(?:ngày )?\d{1,2}/\d{1,2}(?:/\d{4})?)(?= |$)',
              ),
              ' ',
            )
            .trim()
            .isEmpty;
  }

  static StepDraft _taskChange(
    RegExpMatch match,
    String original,
    DateTime now,
  ) {
    var name = match[2]!.trim();
    final verb = match[1]!;
    var kind = verb.startsWith('xong')
        ? Kind.taskDone
        : verb.startsWith('hoãn')
        ? Kind.taskSnooze
        : verb.startsWith('sửa')
        ? Kind.taskEdit
        : Kind.taskStop;
    final data = <String, dynamic>{'day': now.millisecondsSinceEpoch};
    (DateTime, bool)? when;
    if (kind == Kind.taskSnooze) {
      // "Hoãn gọi mẹ đến 8 giờ tối" là đổi giờ, không phải hoãn 15 phút.
      final until = _until.firstMatch(' $name');
      if (until != null && _onlyWhen(until[2]!, now)) {
        if (!clock.hasMatch(until[2]!)) {
          return _manual(
            'Hoãn tới mấy giờ? Ví dụ “Hoãn việc gọi mẹ sang 8 giờ tối”.',
          );
        }
        kind = Kind.taskEdit;
        name = '${until[1]} sang ${until[2]}'.trim();
      } else {
        final duration = _snooze.firstMatch(' $name');
        if (duration != null) {
          name = ' $name'.substring(0, duration.start).trim();
        }
        final hours = duration?[2];
        final minutes = duration == null
            ? 15
            : duration[4] != null
            ? 30
            : hours != null
            ? Days._number(hours) * 60 +
                  (duration[3] == 'rưỡi'
                      ? 30
                      : int.tryParse(duration[3] ?? '') ?? 0)
            : int.tryParse(duration[1]!) ?? 0;
        if (minutes < 1 || minutes > 2147483647) {
          return _manual('Nhập số phút hoãn hợp lệ.');
        }
        data['minutes'] = minutes;
      }
    }
    if (kind == Kind.taskEdit) {
      final separator =
          RegExp(r' (?:thành|sang) ').firstMatch(name) ??
          RegExp(r' lúc ').firstMatch(name);
      if (separator != null) {
        final changes = Days.written(name.substring(separator.end));
        if (_lunarIntent(changes)) {
          // Never let a partial solar match overwrite a lunar date.
          return _manual('Mở Sửa trong Việc để chọn ngày và tháng âm.');
        }
        if (_multipleWeekdays.hasMatch(changes)) {
          return _manual(_singleWeekdayNotice);
        }
        when = time(changes, now);
        data['editDate'] = RegExp(r'(?:^| )(?:mai|hôm nay)(?= |$)')
            .hasMatch(changes);
        final rule = _repeatFields(changes);
        if (rule != null && rule.isEmpty) return _manual('Ghi rõ ngày lặp.');
        if (rule != null) data.addAll(rule);
        if (rule == null &&
            data['editDate'] != true &&
            _onlyWhen(changes, now)) {
          final day = _editDay(changes, now);
          if (day != null && when == null) {
            return _manual(
              'Nói cả ngày và giờ mới, ví dụ “Sửa nhắc gọi mẹ sang 9 giờ sáng thứ 7”.',
            );
          }
          if (day != null) {
            final at = when!.$1;
            when = (
              DateTime(day.year, day.month, day.day, at.hour, at.minute),
              when.$2,
            );
            data['editDate'] = true;
          }
        }
        // "Dời gọi mẹ sang mai" không được đổi tên việc thành "mai".
        if (when == null && rule == null && _onlyWhen(changes, now)) {
          return _manual(
            'Nói cả ngày và giờ mới, ví dụ “Sửa nhắc gọi mẹ sang 9 giờ sáng mai”.',
          );
        }
        if (when == null && rule == null) {
          data['newTitle'] = _originalCase(changes, original);
        }
        if (_relative.hasMatch(changes) && when != null) {
          data['editDelay'] = when.$1.difference(now).inMilliseconds;
        }
        // "Sửa nhắc gọi mẹ lúc 9 giờ sang 10 giờ": giờ cũ không thuộc tên việc.
        name = name
            .substring(0, separator.start)
            .replaceFirst(RegExp('(?: lúc)? ${clock.pattern}\$'), '')
            .trim();
      }
    }
    if (name.isEmpty) return _manual('Ghi tên việc cần thay đổi.');
    final step = StepDraft(kind, _originalCase(name, original), data: data);
    if (when != null) {
      step.setTime(when.$1);
      step.data['ambiguous'] = when.$2;
      if (data['editDelay'] != null) step.data['delayMs'] = data['editDelay'];
    }
    return step;
  }

  // A pasted source or a request about text is not permission to execute
  // instructions found later in that text. Check before editing an open card too.
  static String? localNotice(String input) {
    final line = foldVietnamese(normalize(input));
    if (InterpreterMode.after(null, input) != null ||
        InterpreterMode.oneTurn(input) ||
        !InterpreterMode.service(input) && RegExp(
          r'^(?:hay |giup (?:minh|toi) )?(?:dich|translate|phien dich|'
          r'(?:bat|tat|dung|thoat|ngung) (?:che do )?phien dich)(?:[ :]|$)',
        ).hasMatch(line)) {
      return 'Phiên dịch liên tục đang tạm tắt. Gửi từng câu, ví dụ “Dịch sang tiếng Anh: …”.';
    }
    final firstLine = input.split('\n').first;
    if (_pasted(input) ||
        RegExp(
          r'^(?:(?:hay|giup minh|giup toi|vui long) )?'
          r'(?:rut gon|tom tat|phan tich (?:chuyen sau|sau)|giai thich)(?:[ :]|$)',
        ).hasMatch(line) ||
        input.contains('\n') &&
            !isLocalTask(firstLine) &&
            OfflineCommands.read(firstLine) == null) {
      return 'Z chưa thực hiện nội dung này. Hãy nhập riêng lệnh cần làm.';
    }
    if (RegExp(r'^(?:nhac|dat (?:loi )?nhac)$').hasMatch(line)) {
      return 'Bạn muốn nhắc việc gì và lúc mấy giờ?';
    }
    if (RegExp(r'^(?:mo|phat) bai$').hasMatch(line)) {
      return 'Bạn muốn phát bài nào?';
    }
    if (asksMusicWithoutLink(input)) {
      return 'Dán link YouTube của bài cần tải vào đây, Z sẽ giao PC tải.';
    }
    return null;
  }

  // Chữ dán từ nơi khác, kể cả câu trả lời của một AI. Không bao giờ là lệnh.
  static bool _pasted(String input) {
    final line = foldVietnamese(normalize(input));
    // "Ai gọi mình" asks about a person. "AI trả lời" introduces pasted text.
    final pastedAi =
        RegExp(r'^(?:(?:hay|giup minh|giup toi|vui long) )?ai(?:[ :]|$)')
            .hasMatch(line) &&
        (InterpreterMode.command(input).startsWith('AI') ||
            RegExp(r'^ai *(?::|$)').hasMatch(line) ||
            isLocalTask(input));
    // A one-line reminder may name a document. Its label is never executed.
    final reminder =
        RegExp(r'^(?:nhac|dat (?:loi )?nhac) ').hasMatch(line) &&
        !RegExp(r'[\n\x60“”"]').hasMatch(input);
    return pastedAi ||
        !reminder &&
            RegExp(r'\b(?:tai lieu|vi du|van ban|trich dan)\s*[:\n]')
                .hasMatch(foldVietnamese(input)) ||
        RegExp(
          r'^(?:(?:hay|giup minh|giup toi|vui long) )?'
          r'(?:giao @|(?:vi du|tai lieu|trich dan|noi dung|ket qua (?:tu )?ai|'
          r'(?:cau )?tra loi cua|chatgpt|gemini|claude)(?:[ :]|$))',
        ).hasMatch(line) ||
        RegExp(
          r'\x60|\b(?:ket qua ai|tra loi cua ai|'
          r'assistant|chatgpt|gemini|claude|ai)\s*[:\n]',
          caseSensitive: false,
        ).hasMatch(foldVietnamese(input));
  }

  static bool createAlarm(String input) {
    final line = foldVietnamese(normalize(input));
    return RegExp(
          r'^(?:hay )?(?:dat|tao|them|hen|cai|len|lap)(?: (?:cho|giup) (?:minh|toi|anh|em))?'
          r'(?: (?:mot|1|cai|lich))* bao thuc(?: |$)|^bao thuc (?:luc )?\d',
        ).hasMatch(line) &&
        !_delimiter.hasMatch(input) &&
        !sensitive(input) &&
        !OfflineCommands.protected(input);
  }

  /// Giờ đã nói khi nhờ đặt báo thức, để mở sẵn trên màn chọn giờ.
  static String? alarmTime(String input) {
    final when = time(input, DateTime.now());
    return when == null || !clock.hasMatch(normalize(input))
        ? null
        : '${two(when.$1.hour)}:${two(when.$1.minute)}';
  }

  static bool _outside(String part) => RegExp(
    r'^(?:dịch(?! vụ )|translate|rút gọn|tóm tắt|phân tích chuyên sâu|giải thích|viết|tải)(?: |$)',
  ).hasMatch(part);

  static Plan? parse(
    String input,
    int session,
    DateTime now, {
    bool interpreter = false,
    bool desk = false,
    bool enabled = true,
  }) {
    // Dictation often omits the comma between a price and a dated reminder.
    final original = OfflineCommands.stripGreeting(input);
    final line = normalize(original.replaceAll('\n', '; ')).replaceAllMapped(
      RegExp(
        r'(\d\s*(?:k|triệu|nghìn|ngàn|đồng|₫|vnd|đ))\s+(?=(?:(?:ngày )?mai |lúc |\d{1,2}(?: giờ|h)|nhắc ))',
      ),
      (m) => '${m[1]}, ',
    );
    final private = sensitive(line);
    Plan stop(String why, {bool unclear = false}) => Plan(session, [
      _manual(why)..data.addAll({if (unclear) 'unclear': true}),
    ], now);
    Plan direct(StepDraft step) => Plan(session, [step], now, immediate: true);
    final translating =
        interpreter ||
        InterpreterMode.oneTurn(input) ||
        InterpreterMode.after(null, input) != null;
    final quoted =
        RegExp('[“”"‘’]|^(?:translate|giải thích|ví dụ) ').hasMatch(line) ||
        line.startsWith('dịch ') && !InterpreterMode.service(original);
    if (quoted || translating) {
      if (isLocalTask(line)) {
        return stop('Gửi lệnh việc trực tiếp, ngoài chế độ phiên dịch.');
      }
      if (private) {
        return stop(
          'Có nội dung tài chính. Hãy tách phần cần dịch hoặc dừng phiên dịch trước khi ghi.',
        );
      }
      if (!translating && OfflineCommands.protected(original)) {
        return direct(
          OfflineCommands.ask(
            'Z chưa thực hiện lệnh trong ví dụ hoặc trích dẫn.',
          ),
        );
      }
      return null;
    }
    if (!private) {
      final series = OfflineCommands.series(original);
      if (series != null) return direct(series);
    }
    final segments = line.split(_delimiter);
    if (segments.length > 1 &&
        !private &&
        !isLocalTask(line) &&
        !segments.any((s) => _acts(s.trim()))) {
      return null;
    }
    if (segments.length > 1 && RegExp(r'(?:^| )nếu ').hasMatch(line)) {
      return stop('Z chưa hỗ trợ việc có điều kiện. Hãy gửi từng yêu cầu.');
    }
    final multiple = segments.length > 1;
    final localTask = isLocalTask(line);
    final singleRemind =
        _reminder.hasMatch(line) &&
        !RegExp('trả thẻ|trả nợ|moneyflow|tài chính').hasMatch(line) &&
        (!private || _timedReminder.hasMatch(line));
    if (private &&
        !multiple &&
        !singleRemind &&
        !localTask &&
        MoneyCommand.parse(input) == null) {
      return stop(
        'Có thể là dữ liệu tài chính. Dùng /moneyflow để mở sổ hoặc nhập rõ khoản thu, chi.',
        unclear: true,
      );
    }
    if (!private && !singleRemind && !localTask) {
      if (!multiple) {
        final step = OfflineCommands.read(original);
        if (step != null) return direct(step);
      } else if (!segments.any(_outside) &&
          OfflineCommands.protected(original) &&
          !segments.any(_negative.hasMatch)) {
        return direct(
          OfflineCommands.ask(
            'Z chưa thực hiện. Hãy gửi lệnh trực tiếp, không kèm điều kiện.',
          ),
        );
      }
    }
    if (!multiple && !singleRemind && !localTask) {
      if (private &&
          (_negative.hasMatch(line) ||
              line.contains(' nhắc ') &&
                  !line.contains('trả thẻ') &&
                  !line.contains('trả nợ'))) {
        return stop('Hãy tách khoản tiền và lời nhắc để Z hiểu đúng.');
      }
      return null;
    }
    if (!enabled) {
      return private || multiple || localTask
          ? stop('Xử lý nhiều việc đang tắt. Hãy gửi riêng từng yêu cầu.')
          : null;
    }
    if (!multiple && desk && !private && !localTask) return null;
    if (segments.length > 3 ||
        RegExp(r'(^| )(nếu|khi nào .* thì|với điều kiện) ').hasMatch(line)) {
      return stop('Z nhận tối đa 3 việc độc lập. Hãy tách yêu cầu này.');
    }
    final steps = <StepDraft>[];
    final originals = original.split(_delimiter);
    for (final (index, part) in segments.indexed) {
      final s = part.replaceFirst(RegExp(r'^(?:chỉ |hãy |còn )'), '');
      if (_negative.hasMatch(s)) continue;
      if (_outside(s)) {
        steps.add(_manual('Phần yêu cầu ngoài phạm vi xử lý trên máy.'));
        continue;
      }
      if (RegExp(r'^(?:máy tính|z desk|giao .*máy tính)').hasMatch(s) &&
          sensitive(s)) {
        steps.add(
          _manual('Đã giữ mục có thông tin tài chính trên điện thoại.'),
        );
        continue;
      }
      if (_reminder.hasMatch(s)) {
        if (RegExp('trả thẻ|trả nợ|moneyflow|tài chính').hasMatch(s)) {
          steps.add(StepDraft(Kind.money, s)..checked = false);
          continue;
        }
        final suffix = RegExp(r'(?:,\s*|\s+)(?:có|kèm|reo|đổ) chuông$');
        final ring = index == segments.length - 1 && suffix.hasMatch(s);
        final text = ring ? s.replaceFirst(suffix, '').trim() : s;
        final drafts = _lunarIntent(text)
            ? _lunarReminders(text, input, now)
            : [_remind(text, input, now)];
        for (final draft in drafts) {
          if (ring && draft.kind == Kind.remind) draft.data['ring'] = true;
          steps.add(draft);
        }
        continue;
      }
      if (AgendaSpan.read(s) case final span?) {
        steps.add(
          StepDraft(
            Kind.tasksToday,
            span.label,
            data: {if (span != AgendaSpan.today) 'span': span.name},
          ),
        );
        continue;
      }
      if (AlarmCommands.read(s, now) case final alarm?) {
        steps.add(alarm);
        continue;
      }
      final change = _change.firstMatch(s);
      if (change != null) {
        steps.add(_taskChange(change, input, now));
        continue;
      }
      if (_lunarIntent(s)) {
        steps.add(
          StepDraft(
            Kind.lunarAnswer,
            'Lịch âm',
            data: {'answer': _lunarAnswer(s, now)},
          ),
        );
        continue;
      }
      if (_bareWeekdays.hasMatch(s) && _multipleWeekdays.hasMatch(s)) {
        steps.add(_manual(_singleWeekdayNotice));
        continue;
      }
      if (s.startsWith('mỗi ') && clock.hasMatch(s)) {
        steps.add(
          _manual('Thêm tên việc, ví dụ “Nhắc Mẫu A mỗi sáng thứ Hai 8 giờ”.'),
        );
        continue;
      }
      final cmd = MoneyCommand.parse(s);
      if (s.startsWith('ghi nhớ ') && sensitive(s)) {
        steps.add(_manual('Hãy lưu dữ liệu tài chính trong MoneyFlow.'));
        continue;
      }
      if (cmd != null || _private.hasMatch(s)) {
        final income = cmd?.action == 'income' || s.startsWith('ghi thu ');
        final expense =
            cmd?.action == 'expense' ||
            RegExp('^(?:ghi |tiền xăng)').hasMatch(s);
        if ((income || expense) &&
            !s.startsWith('ghi nhớ ') &&
            !RegExp(
              'chuyển khoản|cho vay|mượn |khoản vay|trả nợ|trả thẻ|sao lưu|khôi phục|bao nhiêu|báo cáo|số dư',
            ).hasMatch(s)) {
          final label = s
              .replaceAll(_amount, '')
              .replaceFirst(
                RegExp(r'^(?:anh |tôi |mình )?(?:ghi |chi |thu )?'),
                '',
              )
              .trim();
          steps.add(
            StepDraft(
              income ? Kind.income : Kind.expense,
              label.isEmpty ? (income ? 'Thu nhập' : 'Chi tiêu') : label,
              data: {
                'amount': _amount.allMatches(s).length > 1
                    ? null
                    : amount(s) ?? cmd?.amount,
                'category': s.contains('xăng')
                    ? 'Xăng xe'
                    : cmd?.category ?? 'Khác',
                'date': businessDate(
                  now.subtract(Duration(days: s.contains('hôm qua') ? 1 : 0)),
                ),
              },
            ),
          );
        } else {
          steps.add(StepDraft(Kind.money, s)..checked = false);
        }
        continue;
      }
      final raw = originals.length == segments.length
          ? originals[index].trim().replaceFirst(
              RegExp(r'^(?:chỉ |hãy |còn )', caseSensitive: false),
              '',
            )
          : s;
      final phone = OfflineCommands.read(raw);
      if (phone != null) {
        if (phone.kind == Kind.cancelCountdown ||
            phone.data['followUp'] == true) {
          steps.add(_manual('Hãy gửi riêng lệnh này cho bộ đếm.'));
        } else {
          steps.add(phone);
        }
      } else if (RegExp('^(máy tính|z desk|giao .*máy tính)').hasMatch(s)) {
        steps.add(StepDraft(Kind.desk, s)..checked = false);
      } else if (s.startsWith('ghi nhớ ')) {
        steps.add(StepDraft(Kind.memory, s)..checked = false);
      } else {
        steps.add(_manual('Z chưa nhận diện được phần này.'));
      }
    }
    if (steps.length > 3) {
      return stop('Z nhận tối đa 3 việc độc lập. Hãy tách yêu cầu này.');
    }
    if (steps.isEmpty) return stop('Z chưa thực hiện việc nào.');
    if (!private &&
        !singleRemind &&
        !localTask &&
        steps.every((s) => s.kind == Kind.unknown)) {
      return null;
    }
    return Plan(session, steps, now);
  }
}
