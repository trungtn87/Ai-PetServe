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
        'seconds': {
          'type': 'INTEGER',
          'description': 'Tổng số giây dương khi bắt đầu. Ví dụ 1 phút 30 giây là 90. Hỏi lại nếu chưa có thời lượng.',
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
        final duration = durationText(seconds);
        if (!directStart && !await confirm('Bắt đầu đếm ngược $duration?')) {
          return null;
        }
        if (!await current()) return null;
        final started = await platform.invoke<Map>('startCountdown', {
          'seconds': seconds,
        });
        if (started?['id'] case final String id) onStarted?.call(id);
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
        final remaining = durationText(timer['seconds'] as int);
        if (args['action'] == 'status') {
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
        return 'Đã hủy bộ đếm ngược.';
      default:
        throw const FormatException('Thao tác đếm ngược không hợp lệ.');
    }
  }
}
