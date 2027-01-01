import '../data/alarm_platform.dart';

class CountdownTool {
  static const inactive = 'Hiện không có bộ đếm ngược đang chạy.';
  static const name = 'manage_countdown';
  static const declaration = {
    'name': name,
    'description': 'Bộ đếm ngược theo khoảng thời gian trên Android. Mỗi lần một bộ đếm. Dùng cho cả “hẹn giờ sau 15 phút”.',
    'parameters': {
      'type': 'OBJECT',
      'properties': {
        'action': {
          'type': 'STRING',
          'enum': ['start', 'status', 'cancel'],
        },
        'rounds': {
          'type': 'INTEGER',
          'description':
              'Tổng số lượt, từ 1 đến 99. Lặp lại 6 lần là tổng cộng 6 lượt.',
        },
        'rest_seconds': {
          'type': 'INTEGER',
          'description': 'Nghỉ giữa lượt, 0 hoặc 5 đến 3600 giây.',
        },
        'seconds': {
          'type': 'INTEGER',
          'description': 'Số giây mỗi lượt khi bắt đầu. Ví dụ 1 phút 30 giây là 90. Hỏi lại nếu chưa có thời lượng.',
        },
      },
      'required': ['action'],
    },
  };

  static String durationText(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = seconds ~/ 60 % 60;
    return [
      if (hours > 0) '$hours giờ',
      if (minutes > 0) '$minutes phút',
      if (seconds % 60 > 0) '${seconds % 60} giây',
    ].join(' ');
  }

  static String finishTime(int ms) {
    final end = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${end.hour.toString().padLeft(2, "0")}:${end.minute.toString().padLeft(2, "0")}';
  }

  /// Null means the user declined or the originating conversation changed.
  static Future<String?> execute(
    AlarmPlatform platform,
    Map<String, dynamic> args, {
    required Future<bool> Function() current,
    required Future<bool> Function(String) confirm,
    required bool directStart,
    bool directCancel = false,
    void Function(String)? onStarted,
  }) async {
    switch (args['action']) {
      case 'start':
        final seconds = args['seconds'];
        if (seconds is! int || seconds < 1 || seconds > 0x7fffffff) {
          return 'Bạn muốn đếm ngược bao lâu? Ví dụ: 1 phút 30 giây.';
        }
        final rounds = args['rounds'] ?? 1;
        final rest = rounds == 1 ? 0 : args['rest_seconds'] ?? 0;
        if (rounds is! int || rounds < 1 || rounds > 99) {
          return 'Bạn muốn đếm mấy lượt? Chọn từ 1 đến 99.';
        }
        if (rest is! int ||
            (rest != 0 && (rest < 5 || rest > 3600)) ||
            (rounds > 1 && seconds < 10) ||
            seconds * rounds + rest * (rounds - 1) > 0x7fffffff) {
          return 'Hãy kiểm tra thời lượng mỗi lượt và quãng nghỉ.';
        }
        final duration = durationText(seconds);
        final summary = rounds == 1
            ? duration
            : '$rounds lượt, mỗi lượt $duration${rest == 0 ? "" : ", nghỉ ${durationText(rest)} giữa lượt"}';
        if (!directStart && !await confirm('Bắt đầu đếm ngược $summary?')) {
          return null;
        }
        if (!await current()) return null;
        final started = await platform.invoke<Map>('startCountdown', {
          'seconds': seconds,
          if (rounds > 1) ...{'rounds': rounds, 'restSeconds': rest},
        });
        if (started?['id'] case final String id) onStarted?.call(id);
        if (rounds > 1) {
          final end =
              started?['allEndsAt'] ??
              DateTime.now().millisecondsSinceEpoch +
                  (seconds * rounds + rest * (rounds - 1)) * 1000;
          return 'Đã bắt đầu $summary. Xong hết lúc ${finishTime(end)}.';
        }
        return 'Đã bắt đầu đếm ngược $duration.';
      case 'status':
      case 'cancel':
        final timer = await platform.invoke<Map>('getCountdown');
        if (timer == null) return inactive;
        if (timer['state'] == 'ringing') {
          if (args['action'] == 'status') return 'Đã hết giờ, chuông đang reo.';
          if (!await current()) return null;
          await platform.invoke<void>('cancelCountdown', {'id': timer['id']});
          return 'Đã tắt chuông đếm ngược.';
        }
        if (args['silence'] == true) {
          if (timer['chiming'] != true) return 'Chuông đếm ngược không reo.';
          if (!await current()) return null;
          await platform.invoke<void>('silenceCountdown', {'id': timer['id']});
          return 'Đã tắt chuông đếm ngược.';
        }
        if (args['control'] case final String control) {
          final paused = timer['state'] == 'paused';
          final left = durationText(timer['seconds'] as int);
          if (paused == (control == 'pause')) {
            return paused
                ? 'Bộ đếm đang tạm dừng sẵn, còn $left.'
                : 'Bộ đếm đang chạy, còn $left.';
          }
          if (!await current()) return null;
          await platform.invoke<void>('${control}Countdown', {
            'id': timer['id'],
          });
          return paused
              ? 'Bộ đếm chạy tiếp, còn $left.'
              : 'Đã tạm dừng bộ đếm, còn $left.';
        }
        final count = timer['rounds'] ?? 1;
        final round = timer['round'] ?? 1;
        final remaining = durationText(timer['seconds'] as int);
        if (args['action'] == 'status') {
          if (count > 1) {
            final paused = timer['state'] == 'paused';
            if (timer['phase'] == 'rest') {
              return 'Đang nghỉ, còn $remaining là vào lượt ${round + 1}/$count${paused ? ", đang tạm dừng" : ""}.';
            }
            return 'Lượt $round/$count còn $remaining${paused ? ", đang tạm dừng." : ". Xong hết lúc ${finishTime(timer['allEndsAt'])}."}';
          }
          return timer['state'] == 'paused'
              ? 'Bộ đếm còn $remaining, đang tạm dừng.'
              : 'Bộ đếm còn $remaining.';
        }
        final id = timer['id'];
        if (id is! String || id.isEmpty) {
          throw const FormatException('Thiếu mã bộ đếm.');
        }
        if (!await current() ||
            (!directCancel && !await confirm('Hủy bộ đếm còn $remaining?')) ||
            !await current()) {
          return null;
        }
        await platform.invoke<void>('cancelCountdown', {'id': id});
        if (count > 1) return 'Đã hủy bộ đếm khi đang ở lượt $round/$count.';
        return 'Đã hủy bộ đếm ngược.';
      default:
        throw const FormatException('Thao tác đếm ngược không hợp lệ.');
    }
  }
}
