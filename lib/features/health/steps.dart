import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StepsResult {
  const StepsResult(this.state, [this.days = const {}]);

  /// ok, denied, install, unsupported hoặc error.
  final String state;

  /// Số bước theo ngày. Ngày không có số liệu thì không có trong này.
  final Map<DateTime, int> days;
}

/// Đọc bước chân từ Health Connect. Lịch sử theo ngày do Android giữ.
class StepsStore {
  const StepsStore();
  static const _channel = MethodChannel('petserve/steps');
  static const goalKey = 'health_step_goal';
  static const maxGoal = 100000;

  Future<StepsResult> read() async {
    final map = (await _channel.invokeMapMethod<Object?, Object?>('read'))!;
    final days = <DateTime, int>{};
    for (final row in map['days'] as List<Object?>? ?? const []) {
      final item = row! as Map<Object?, Object?>;
      days[DateTime.parse(item['day']! as String)] = item['steps']! as int;
    }
    return StepsResult(map['state']! as String, days);
  }

  Future<Map<DateTime, int>> history() async {
    final days = await _channel.invokeMapMethod<String, int>('history');
    return {for (final e in days!.entries) DateTime.parse(e.key): e.value};
  }

  Future<void> request() => _channel.invokeMethod<void>('request');
  Future<bool> openSettings() async =>
      await _channel.invokeMethod<bool>('settings') ?? false;
  Future<bool> install() async =>
      await _channel.invokeMethod<bool>('install') ?? false;

  Future<int?> goal() async =>
      (await SharedPreferences.getInstance()).getInt(goalKey);

  Future<void> saveGoal(int? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value == null) {
      await prefs.remove(goalKey);
    } else {
      await prefs.setInt(goalKey, value);
    }
  }
}

String formatSteps(int value) =>
    value.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.');

/// Các ngày cần hiện, cũ nhất trước. Dựng bằng ngày lịch để không lệch giờ.
List<DateTime> lastDays(DateTime now, int count) => [
  for (var i = count - 1; i >= 0; i--)
    DateTime(now.year, now.month, now.day - i),
];
