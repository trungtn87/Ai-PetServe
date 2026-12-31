import 'package:flutter/services.dart';

/// Giấc máy đoán dài hơn mức này thì coi là đoán sai. Phía Android có cùng mức
/// ở SleepDatabase.MAX_GUESS.
const maxGuess = Duration(hours: 14);

/// Một giấc ngủ. Giờ lấy theo múi giờ lúc thức dậy.
class Sleep {
  const Sleep({
    required this.id,
    required this.start,
    required this.end,
    required this.offset,
    required this.manual,
    required this.partial,
  });

  factory Sleep.fromMap(Map<Object?, Object?> map) {
    final offset = map['offset']! as int;
    DateTime local(String key) => DateTime.fromMillisecondsSinceEpoch(
      (map[key]! as int) + offset,
      isUtc: true,
    );
    return Sleep(
      id: map['id']! as int,
      start: local('startedAt'),
      end: local('endedAt'),
      offset: Duration(milliseconds: offset),
      manual: map['manual']! as bool,
      partial: map['partial']! as bool,
    );
  }

  final int id;
  final DateTime start;
  final DateTime end;
  final Duration offset;

  /// Owner đã sửa hoặc tự thêm.
  final bool manual;

  /// Máy thiếu số liệu ở một đoạn, ví dụ điện thoại bị tắt.
  final bool partial;

  Duration get duration => end.difference(start);

  /// Máy đoán dài vô lý. Vẫn hiện để Owner sửa, nhưng không tính vào số nào.
  bool get wrongGuess => !manual && duration > maxGuess;

  /// Đêm tính theo ngày thức dậy.
  DateTime get day => DateTime(end.year, end.month, end.day);
}

/// Các giấc thức dậy trong cùng một ngày. Giấc dài nhất là giấc đêm,
/// nên vẫn đúng khi ngủ ngày vì làm ca đêm. Giấc máy đoán quá dài không tính.
class Night {
  const Night(this.main, this.naps);
  final Sleep main;
  final List<Sleep> naps;
}

Map<DateTime, Night> groupNights(Iterable<Sleep> sleeps) {
  final days = <DateTime, List<Sleep>>{};
  for (final sleep in sleeps) {
    if (sleep.wrongGuess) continue;
    (days[sleep.day] ??= []).add(sleep);
  }
  return days.map((day, list) {
    final main = list.reduce((a, b) => b.duration > a.duration ? b : a);
    return MapEntry(
      day,
      Night(
        main,
        [
          for (final sleep in list)
            if (sleep != main) sleep,
        ]..sort((a, b) => a.start.compareTo(b.start)),
      ),
    );
  });
}

/// Khoảng ngủ ứng với giờ Owner chọn, thức dậy trong ngày [day].
({DateTime start, DateTime end}) sleepSpan(
  DateTime day, {
  required ({int hour, int minute}) from,
  required ({int hour, int minute}) to,
}) {
  final end = DateTime.utc(day.year, day.month, day.day, to.hour, to.minute);
  final same = DateTime.utc(
    day.year,
    day.month,
    day.day,
    from.hour,
    from.minute,
  );
  return (
    start: same.isBefore(end) ? same : same.subtract(const Duration(days: 1)),
    end: end,
  );
}

class SleepData {
  const SleepData(this.state, [this.sleeps = const []]);

  /// off, on, denied (đang bật nhưng mất quyền), unsupported hoặc error.
  final String state;
  final List<Sleep> sleeps;
}

/// Giờ ngủ do Android giữ.
class SleepStore {
  const SleepStore();
  static const _channel = MethodChannel('petserve/sleep');

  Future<SleepData> read() async {
    final map = (await _channel.invokeMapMethod<Object?, Object?>('read'))!;
    return SleepData(map['state']! as String, [
      for (final row in map['sleeps']! as List<Object?>)
        Sleep.fromMap(row! as Map<Object?, Object?>),
    ]);
  }

  /// on, denied, unsupported, error hoặc busy.
  Future<String> enable() async =>
      (await _channel.invokeMethod<String>('enable'))!;
  Future<void> disable() => _channel.invokeMethod<void>('disable');

  /// Đăng ký lại với Google. False nghĩa là đêm nay có thể không ghi được.
  Future<bool> renew() async =>
      (await _channel
          .invokeMethod<bool>('renew')
          .timeout(const Duration(seconds: 10), onTimeout: () => false)) ??
      false;

  /// Trả false nếu trùng giờ với một giấc khác. [start] và [end] là giờ địa phương.
  Future<bool> save(
    DateTime start,
    DateTime end,
    Duration offset, {
    int? id,
  }) async => (await _channel.invokeMethod<bool>('save', {
    'id': id,
    'startedAt': start.subtract(offset).millisecondsSinceEpoch,
    'endedAt': end.subtract(offset).millisecondsSinceEpoch,
    'offset': offset.inMilliseconds,
  }))!;

  Future<void> delete(int id) => _channel.invokeMethod<void>('delete', id);
  Future<void> clear() => _channel.invokeMethod<void>('clear');
}
