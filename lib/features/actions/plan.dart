import 'dart:convert';

import 'package:moneyflow/command.dart';
import 'package:moneyflow/finance.dart';
import 'package:uuid/uuid.dart';

import '../memory/interpreter_mode.dart';
import '../music/music_commands.dart';

typedef Json = Map<String, dynamic>;

enum Kind {
  expense,
  income,
  remind,
  music,
  countdown,
  remaining,
  alarms,
  money,
  desk,
  memory,
  unknown,
}

enum Stage { draft, running, done, retry, uncertain, skipped }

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
  bool get readOnly => kind == Kind.remaining || kind == Kind.alarms;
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
    if (kind == Kind.remind) {
      return at != null && data['ambiguous'] != true && label.length <= 200;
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
  void setTime(DateTime d) {
    data['at'] = d.millisecondsSinceEpoch;
    data['zone'] = d.timeZoneOffset.inMinutes;
    data.remove('ambiguous');
  }
}

class Plan {
  Plan(this.session, this.steps, DateTime now)
    : id = const Uuid().v4(),
      created = now.millisecondsSinceEpoch;
  Plan.load(Json row)
    : session = row['session'],
      id = row['id'],
      created = row['created'],
      steps = [for (final s in row['steps']) StepDraft.load(s)],
      revision = row['revision'];
  final String id;
  final int session, created;
  final List<StepDraft> steps;
  int revision = 0;
  List<StepDraft> get chosen =>
      steps.where((s) => s.editable && s.checked).toList();
  bool get busy => steps.any((s) => s.stage == Stage.running);
  int get expires => created + 600000;
  String encode() => jsonEncode({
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
        RegExp(r'^(?:buổi )?(sáng|tối|chiều)[.!]?$').hasMatch(text);
    final money = pending.where((s) => s.financial).toList();
    final times = pending.where((s) => s.kind == Kind.remind).toList();
    if ((amount != null && money.length != 1) ||
        (hasClock && times.length != 1)) {
      return 'Chọn Sửa trên đúng mục cần đổi.';
    }
    if (hasClock) {
      final item = times.single;
      final base = item.day;
      final choice = Planner.time(
        text,
        text.contains('mai')
            ? DateTime.fromMillisecondsSinceEpoch(created)
            : base,
        edit: true,
      );
      if (choice == null) return 'Chọn giờ trên dòng nhắc việc.';
      item.setTime(choice.$1);
      item.data['ambiguous'] = choice.$2;
    }
    if (amount != null) money.single.data['amount'] = amount;
    if (!hasClock && amount == null) {
      return 'Chọn Sửa, Hủy hoặc bấm xác nhận trên thẻ.';
    }
    return null;
  }
}

class Planner {
  static final clock = RegExp(
    r'(\d{1,2})\s*(?:giờ|h|:)[ ]*(rưỡi|\d{1,2})?\s*(?:phút)?\s*(sáng|tối|chiều|trưa)?',
  );
  static final _amount = RegExp(
    r'(\d+(?:[.,]\d+)*)\s*(triệu|tr|k|nghìn|ngàn|đồng|vnd|đ|₫)(?=\s|[,!.?]|$)',
  );
  static final _duration = RegExp(r'(\d+)\s*(giờ|phút|giây)');
  static String normalize(String text) {
    var line = InterpreterMode.command(text)
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceFirst(RegExp(r'[.?!]+$'), '');
    const digits = [
      'không',
      'một',
      'hai',
      'ba',
      'bốn',
      'năm',
      'sáu',
      'bảy',
      'tám',
      'chín',
      'mười',
    ];
    for (var i = 1; i < digits.length; i++) {
      line = line
          .replaceAllMapped(
            RegExp('(^| )${digits[i]} trăm (?:nghìn|ngàn)'),
            (m) => '${m[1]}${i}00k',
          )
          .replaceAllMapped(
            RegExp('(^| )${digits[i]}(?= (?:giờ|rưỡi|phút|triệu|nghìn|ngàn))'),
            (m) => '${m[1]}$i',
          );
    }
    return line.replaceAllMapped(
      RegExp(r'(\d+) rưỡi'),
      (m) => '${m[1]} giờ rưỡi',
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
        RegExp(r'(?:^| )(sáng|chiều|trưa|tối)(?= |$)').firstMatch(text)?[1];
    if (h > 23 || min > 59 || (m == null && part == null)) return null;
    if (part != null && h <= 12) h = h % 12 + (part == 'sáng' ? 0 : 12);
    final day = DateTime(
      now.year,
      now.month,
      now.day + (RegExp(r'(^| )mai( |$)').hasMatch(text) ? 1 : 0),
      h,
      min,
    );
    return (
      day,
      part == null && h > 0 && h <= 12 && !(m?[0]?.contains(':') ?? false),
    );
  }

  static final _delimiter = RegExp(
    r'\s*(?:[;\n]|,(?!\d)|\s+(?:và|rồi|với|sau đó)\s+)\s*(?=(?:(?:còn|chỉ|hãy|giúp anh|đừng|không cần|anh|tôi|mình|ngày mai|mai|hôm nay|sáng|chiều|tối|lúc|\d{1,2}(?:\s*giờ|h|:)\s*(?:\d{1,2}|rưỡi)?)\s+)*(?:nhắc|đặt|mua |chi |thu |đổ xăng|ăn |uống |ghi |ghi nhớ|lưu |nhận |mở |phát |bật |tắt |dừng |tạm dừng|bài |chuyển |đếm |hẹn |xem |liệt kê |bộ đếm|máy tính|giao |sao lưu|khôi phục|kiểm tra|cho |trả |gửi |gọi |dịch |báo thức|z desk))',
  );
  static final _private = RegExp(
    r'\d\s*(?:k|nghìn|ngàn|triệu|đồng|₫|vnd|đ)(?=\s|[,.!?]|$)|tiền|moneyflow|tài chính|thu chi|sổ chi|số dư|lương|công nợ|trả nợ|chi tiêu|xăng|trả thẻ',
  );
  static final _negative = RegExp(
    r'^(?:anh |tôi |mình )?(?:đừng|không|chớ|thôi|khỏi) ',
  );
  static bool sensitive(String line) =>
      _private.hasMatch(line) || MoneyCommand.parse(line) != null;
  static StepDraft _manual(String text) =>
      StepDraft(Kind.unknown, text)..checked = false;
  static Plan? parse(
    String input,
    int session,
    DateTime now, {
    bool interpreter = false,
    bool desk = false,
    bool enabled = true,
  }) {
    // Dictation often omits the comma between a price and a dated reminder.
    final line = normalize(input.replaceAll('\n', '; ')).replaceAllMapped(
      RegExp(
        r'(\d\s*(?:k|triệu|nghìn|ngàn|đồng|₫|vnd|đ))\s+(?=(?:(?:ngày )?mai |lúc |\d{1,2}(?: giờ|h)|nhắc ))',
      ),
      (m) => '${m[1]}, ',
    );
    final private = sensitive(line);
    Plan stop(String why) => Plan(session, [_manual(why)], now);
    final quoted = RegExp('[“”"‘’]|^(?:dịch|translate|giải thích|ví dụ) ')
        .hasMatch(line);
    if (quoted || interpreter) {
      if (private) {
        return stop(
          'Có nội dung tài chính. Hãy tách phần cần dịch hoặc dừng phiên dịch trước khi ghi.',
        );
      }
      return null;
    }
    final segments = line.split(_delimiter);
    if (segments.length > 1 && RegExp(r'(?:^| )nếu ').hasMatch(line)) {
      return stop('Z chưa hỗ trợ việc có điều kiện. Hãy gửi từng yêu cầu.');
    }
    final reminder = RegExp(
      r'^(?:(?:hãy|chỉ|z ơi) )?(?:nhắc |đặt (?:lời )?nhắc |.{0,42} nhắc (?:anh|tôi|mình)|(?:mai|sáng|chiều|tối|ngày mai|hôm nay|lúc) .{0,24}nhắc )',
    );
    final multiple = segments.length > 1;
    final singleRemind =
        reminder.hasMatch(line) &&
        !RegExp('trả thẻ|trả nợ|moneyflow|tài chính').hasMatch(line) &&
        (!private || line.startsWith('nhắc '));
    if (private &&
        !multiple &&
        !singleRemind &&
        MoneyCommand.parse(input) == null) {
      return stop(
        'Có thể là dữ liệu tài chính. Dùng /moneyflow để mở sổ hoặc nhập rõ khoản thu, chi.',
      );
    }
    if (!multiple && !singleRemind) {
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
      return private || multiple
          ? stop('Xử lý nhiều việc đang tắt. Hãy gửi riêng từng yêu cầu.')
          : null;
    }
    if (!multiple && desk && !private) return null;
    if (segments.length > 3 ||
        RegExp(r'(^| )(nếu|khi nào .* thì|với điều kiện) ').hasMatch(line)) {
      return stop('Z nhận tối đa 3 việc độc lập. Hãy tách yêu cầu này.');
    }
    final steps = <StepDraft>[];
    for (final part in segments) {
      final s = part.replaceFirst(RegExp(r'^(?:chỉ |hãy |còn )'), '');
      if (_negative.hasMatch(s)) continue;
      if (RegExp(r'^(?:máy tính|z desk|giao .*máy tính)').hasMatch(s) &&
          sensitive(s)) {
        steps.add(
          _manual('Đã giữ mục có thông tin tài chính trên điện thoại.'),
        );
        continue;
      }
      if (reminder.hasMatch(s)) {
        if (RegExp('trả thẻ|trả nợ|moneyflow|tài chính').hasMatch(s)) {
          steps.add(StepDraft(Kind.money, s)..checked = false);
          continue;
        }
        if (RegExp(
          'hàng ngày|mỗi |hằng |thứ |tuần|ngày kia|ngày [0-9]|[0-9]/[0-9]',
        ).hasMatch(s)) {
          steps.add(_manual(s));
          continue;
        }
        final when = time(s, now);
        final title = s
            .replaceFirst(
              RegExp(r'^.*?nhắc\s*(?:cho |giúp )?(?:(?:anh|tôi|mình|em) )?'),
              '',
            )
            .replaceAll(RegExp(r'sau \d+ (?:phút|giờ|giây)'), '')
            .replaceAll(clock, '')
            .replaceAll(
              RegExp(
                r'(^| )(?:vào|lúc|ngày mai|mai|hôm nay|sáng mai|chiều mai|tối mai)(?= |$)',
              ),
              ' ',
            )
            .trim()
            .replaceFirst(RegExp(r'\s+(lúc|vào)$'), '')
            .trim();
        final tomorrow = RegExp(r'(^| )mai( |$)').hasMatch(s);
        final step = StepDraft(
          Kind.remind,
          title,
          data: {
            'day': DateTime(
              now.year,
              now.month,
              now.day + (tomorrow ? 1 : 0),
            ).millisecondsSinceEpoch,
          },
        );
        if (when != null) {
          step.setTime(when.$1);
          step.data['ambiguous'] = when.$2;
        }
        steps.add(step);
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
      final music = parseMusicCommand(s);
      if (music != null && music.$1 != 'download') {
        steps.add(
          StepDraft(
            Kind.music,
            s,
            data: {'action': music.$1, 'value': music.$2},
          ),
        );
      } else if (RegExp(r'^(?:đếm ngược|hẹn giờ|bắt đầu đếm)').hasMatch(s) &&
          _duration.hasMatch(s)) {
        final seconds = _duration
            .allMatches(s)
            .fold(
              0,
              (total, m) =>
                  total +
                  (int.tryParse(m[1]!) ?? 0) *
                      (m[2] == 'giờ'
                          ? 3600
                          : m[2] == 'phút'
                          ? 60
                          : 1),
            );
        steps.add(
          seconds > 0 && seconds <= 2147483647
              ? StepDraft(Kind.countdown, s, data: {'seconds': seconds})
              : _manual(s),
        );
      } else if (s.contains('đếm') && s.contains('còn')) {
        steps.add(StepDraft(Kind.remaining, s));
      } else if (RegExp('^(xem|liệt kê).*báo thức').hasMatch(s)) {
        steps.add(StepDraft(Kind.alarms, s));
      } else if (RegExp('^(máy tính|z desk|giao .*máy tính)').hasMatch(s)) {
        steps.add(StepDraft(Kind.desk, s)..checked = false);
      } else if (s.startsWith('ghi nhớ ')) {
        steps.add(StepDraft(Kind.memory, s)..checked = false);
      } else {
        steps.add(_manual(s));
      }
    }
    if (steps.isEmpty) return stop('Z chưa thực hiện việc nào.');
    if (!private &&
        !singleRemind &&
        steps.every((s) => s.kind == Kind.unknown)) {
      return null;
    }
    return Plan(session, steps, now);
  }
}
