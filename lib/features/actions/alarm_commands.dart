part of 'plan.dart';

/// Bật, tắt hoặc xóa báo thức đã có. Z đặt thẻ nói rõ báo thức nào rồi chờ người
/// dùng xác nhận, không đụng tới chuông đang reo.
abstract final class AlarmCommands {
  static const _me = r'(?:mình|tôi|anh|em)';
  static final _change = RegExp(
    '^(?:hãy |(?:giúp|cho) $_me )?(bật|mở|tắt|hủy|dừng|ngừng|ngưng|bỏ|xóa)'
    r'(?: (?:lại|luôn|đi|hết|tất cả|toàn bộ|mọi|các|những|cái|lịch|chế độ|giúp mình|giúp tôi))*'
    r' báo thức(?: (.+))?$',
  );
  static final _every = RegExp(
    r'(?<= )(?:hết|tất cả|toàn bộ|mọi)(?= )|(?<= )(?:hết|tất cả)$',
  );
  static final _ringing = RegExp(r'đang (?:reo|kêu|rung|đổ chuông)');
  static final _extra = RegExp(
    r'(?<= |^)(?:lúc|của|cho|vào|hồi|sáng|trưa|chiều|tối|đêm|mai|hôm nay|ngày|nay|'
    r'đi(?=$)|nhé|nha|ạ|với|hết|tất cả|luôn|lại|giúp (?:mình|tôi|anh|em)|đó|này|đang (?:bật|tắt))(?= |$)',
  );

  static StepDraft? read(String line, DateTime now) {
    final m = _change.firstMatch(line);
    if (m == null) return null;
    final rest = m[2] ?? '';
    final every = _every.hasMatch(line);
    // "Mở báo thức" là mở danh sách, không phải bật một lịch.
    if (m[1] == 'mở' && rest.isEmpty && !every) return null;
    if (_ringing.hasMatch(rest)) {
      return Planner._manual(
        'Chuông đang reo thì tắt ngay trên màn hình báo thức.',
      );
    }
    final action = switch (m[1]) {
      'bật' || 'mở' => 'on',
      'xóa' => 'delete',
      _ => 'off',
    };
    final time = Planner.time(rest, now);
    if (time == null && Planner.clock.hasMatch(rest)) return null;
    final name = rest
        .replaceAll(Planner.clock, ' ')
        .replaceAll(_extra, ' ')
        .replaceAll(_extra, ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final clock = time == null
        ? null
        : '${two(time.$1.hour)}:${two(time.$1.minute)}';
    return StepDraft(
      Kind.alarmChange,
      verb(action),
      data: {
        'action': action,
        'time': ?clock,
        if (time?.$2 == true) 'half': true,
        if (name.isNotEmpty) 'name': name,
        if (every) 'every': true,
      },
    );
  }

  static String verb(String action) => switch (action) {
    'on' => 'Bật báo thức',
    'delete' => 'Xóa báo thức',
    _ => 'Tắt báo thức',
  };

  static String describe(Json alarm) {
    final days = (alarm['repeat_days'] as List? ?? const []).cast<int>();
    return [
      '${alarm['time_hhmm']}',
      if ('${alarm['label'] ?? ''}'.trim().isNotEmpty) '${alarm['label']}',
      days.length == 7
          ? 'Hằng ngày'
          : days.isEmpty
          ? 'Một lần'
          : days.map((d) => d == 7 ? 'CN' : 'T${d + 1}').join(' '),
    ].join(' · ');
  }

  /// Điền báo thức khớp câu nói vào thẻ, hoặc ghi rõ vì sao không có.
  static void match(StepDraft step, List<Json> alarms) {
    final d = step.data;
    void none(String why) {
      step
        ..checked = false
        ..stage = Stage.skipped
        ..result = why;
    }

    if (alarms.isEmpty) return none('Chưa có báo thức nào.');
    final time = d['time'] as String?;
    final name = d['name'] as String?;
    final other = time == null || d['half'] != true
        ? null
        : '${two((int.parse(time.substring(0, 2)) + 12) % 24)}${time.substring(2)}';
    final found = [
      for (final alarm in alarms)
        if ((time == null ||
                alarm['time_hhmm'] == time ||
                alarm['time_hhmm'] == other) &&
            (name == null ||
                foldVietnamese(Planner.normalize('${alarm['label'] ?? ''}'))
                    .contains(foldVietnamese(name))))
          alarm,
    ];
    if (found.isEmpty) {
      return none(
        'Không có báo thức ${[?time, ?name].join(' ')}. Nói “Xem báo thức” để xem các lịch đã đặt.',
      );
    }
    final action = d['action'];
    final open = action == 'delete'
        ? found
        : found
              .where((a) => (a['enabled'] == true) != (action == 'on'))
              .toList();
    if (open.isEmpty) {
      return none(
        found.length == 1
            ? 'Báo thức ${found.single['time_hhmm']} đang ${action == 'on' ? 'bật' : 'tắt'} sẵn.'
            : 'Các báo thức này đang ${action == 'on' ? 'bật' : 'tắt'} sẵn.',
      );
    }
    // Xóa không lấy lại được nên luôn chọn từng cái.
    if (open.length == 1 || d['every'] == true && action != 'delete') {
      d['targets'] = open;
    } else {
      d['matches'] = open;
    }
  }
}
