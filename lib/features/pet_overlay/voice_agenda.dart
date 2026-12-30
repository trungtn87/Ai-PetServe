import '../actions/coordinator.dart';
import '../actions/plan.dart';

/// Only the single task just read aloud may be referred to as "việc đó".
/// The Android record version remains the final write guard.
class VoiceAgenda {
  VoiceAgenda(this._rows);
  final List<Json> _rows;
  Json? get _only => _rows.length == 1 ? _rows.single : null;

  static final query = RegExp(
    r'^(hôm nay|(?:ngày )?mai) (?:mình |tôi |anh )?(?:còn |có )?(?:việc|lịch) gì(?: không)?$',
  );
  static final move = RegExp(
    r'^(?:dời|đổi|chuyển|lùi)(?: (?:việc|lịch|cuộc họp) (?:đó|ấy|này))? (?:sang|thành|đến|lúc) '
    r'(\d{1,2}\s*(?:giờ|h|:)\s*(?:rưỡi|\d{1,2})?\s*(?:phút)?\s*(?:sáng|trưa|chiều|tối|đêm)?)(?: nhé| nha)?$',
  );

  static DateTime _time(Json row) =>
      DateTime.fromMillisecondsSinceEpoch((row['next_at'] ?? row['at']) as int);
  static Future<VoiceAgenda> read(ActionRunner runner, DateTime day) async {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    final now = DateTime.now();
    final rows = (await runner.reminders()).where((row) {
      if ((row.containsKey('next_at') && row['next_at'] == null) ||
          row['one_shot_missed_at'] != null) {
        return false;
      }
      final at = _time(row);
      return at.isAfter(now) && !at.isBefore(start) && at.isBefore(end);
    }).toList()..sort((a, b) => _time(a).compareTo(_time(b)));
    return VoiceAgenda(rows);
  }

  String describe(String day) {
    if (_rows.isEmpty) return '$day chưa có lịch nhắc sắp tới.';
    final lines = _rows.take(3).map((row) {
      final at = _time(row);
      final title = row['title'] as String;
      return '${two(at.hour)}:${two(at.minute)}, ${title.length <= 90 ? title : "việc có tên dài, xem trong mục Việc"}';
    });
    return '$day có ${_rows.length} việc. ${lines.join(". ")}.'
        '${_rows.length > 3 ? " Xem các việc còn lại trong mục Việc." : ""}';
  }

  bool get movable {
    final row = _only;
    return row != null &&
        row['rule'] == 'once' &&
        row['calendar'] != 'lunar' &&
        row['version'] is int &&
        row['id'] is String &&
        row['at'] is int &&
        (row['next_at'] == null || row['next_at'] == row['at']) &&
        (row['title'] as String).trim().isNotEmpty &&
        (row['title'] as String).length <= 90;
  }

  Future<bool> unchanged(ActionRunner runner) async {
    if (!movable) return false;
    final row = _only!;
    final fresh = await read(runner, _time(row));
    return fresh.movable &&
        [
          'id',
          'version',
          'title',
          'at',
          'next_at',
          'zone',
        ].every((key) => fresh._only![key] == row[key]);
  }

  /// Returns a question instead of moving a 9:00 task to 3:00 in the night. A
  /// morning task moved within the morning needs no question; Z reads it back.
  String? ask(String clock) {
    if (!movable) return null;
    final previous = _time(_only!);
    final parsed = Planner.time(clock, previous);
    if (parsed == null || !parsed.$2) return null;
    final hour = parsed.$1.hour;
    if (hour == 12 || hour >= 7 && previous.hour < 12) return null;
    final minute = parsed.$1.minute == 0 ? '' : ' ${parsed.$1.minute}';
    final said = '$hour giờ$minute';
    return '$said sáng hay $said ${hour < 7 ? 'chiều' : 'tối'}?';
  }

  StepDraft? reschedule(ActionRunner runner, String clock) {
    if (!movable) return null;
    final row = _only!;
    final previous = _time(row);
    final parsed = Planner.time(clock, previous);
    if (parsed == null) return null;
    final at = parsed.$1;
    if (previous.day != at.day ||
        at == previous ||
        !at.isAfter(DateTime.now())) {
      return null;
    }
    final step = StepDraft(
      Kind.taskEdit,
      row['title'],
      data: {'day': previous.millisecondsSinceEpoch, 'editDate': true},
    )..setTime(at);
    runner.selectTask(step, row);
    return step.ready ? step : null;
  }
}
