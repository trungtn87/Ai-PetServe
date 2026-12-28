import '../data/alarm_platform.dart';

class ManageAlarmTool {
  ManageAlarmTool(this.platform, {DateTime Function()? now})
    : now = now ?? DateTime.now;
  final AlarmPlatform platform;
  final DateTime Function() now;
  static const declaration = <String, dynamic>{
    'name': 'manage_alarm',
    'description': 'Tạo, liệt kê, bật/tắt hoặc xóa báo thức trên điện thoại. Không dùng để tắt phiên đang đổ chuông.',
    'parameters': {
      'type': 'OBJECT',
      'properties': {
        'action': {
          'type': 'STRING',
          'enum': ['create', 'list', 'toggle', 'delete'],
        },
        'time_hhmm': {
          'type': 'STRING',
          'description': 'Giờ địa phương 24h HH:mm',
        },
        'repeat_days': {
          'type': 'ARRAY',
          'items': {'type': 'INTEGER'},
          'description': '1=Thứ 2 ... 7=Chủ nhật; rỗng là một lần',
        },
        'label': {'type': 'STRING'},
        'alarm_id': {'type': 'STRING'},
        'enabled': {'type': 'BOOLEAN'},
        'englishMission': {
          'type': 'BOOLEAN',
          'description': 'Chỉ dùng khi tạo. Mặc định bật. Đặt false nếu người dùng yêu cầu chỉ đổ chuông hoặc không làm nhiệm vụ tiếng Anh.',
        },
      },
      'required': ['action'],
    },
  };
  static DateTime nextTrigger(String time, List<int> days, DateTime now) {
    if (!RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(time) ||
        days.any((d) => d < 1 || d > 7)) {
      throw const FormatException(
        'Giờ phải có dạng HH:mm, ngày lặp từ 1 đến 7.',
      );
    }
    final parts = time.split(':').map(int.parse).toList();
    for (var offset = 0; offset <= 7; offset++) {
      final candidate = DateTime(
        now.year,
        now.month,
        now.day + offset,
        parts[0],
        parts[1],
      );
      if (candidate.isAfter(now) &&
          (days.isEmpty || days.contains(candidate.weekday))) {
        return candidate;
      }
    }
    throw StateError('Không tính được lần báo thức tiếp theo.');
  }

  Future<String> execute(
    Map<String, dynamic> args, {
    Future<bool> Function()? current,
  }) async {
    if (!platform.supported) return 'Báo thức Z hiện chỉ hỗ trợ Android.';
    switch (args['action']) {
      case 'list':
        final alarms = await platform.list();
        return alarms.isEmpty
            ? 'Chưa có báo thức.'
            : alarms
                  .map(
                    (a) =>
                        '${a['id']}: ${a['time_hhmm']} • ${a['label']} • ${a['enabled'] == true ? "bật" : "tắt"} • ${a['englishMission'] == false ? "chỉ đổ chuông" : "có nhiệm vụ tiếng Anh"} • ngày lặp ${a['repeat_days'] ?? []}',
                  )
                  .join('\n');
      case 'create':
        final time = args['time_hhmm'] as String? ?? '';
        final days =
            (args['repeat_days'] as List? ?? []).cast<int>().toSet().toList()
              ..sort();
        final date = nextTrigger(time, days, now());
        final englishMission = args['englishMission'] != false;
        final id = 'z_${now().microsecondsSinceEpoch}';
        await platform.invoke<void>('scheduleAlarm', {
          'id': id,
          'triggerAtMillis': date.millisecondsSinceEpoch,
          'time_hhmm': time,
          'repeat_days': days,
          'label': (args['label'] as String? ?? 'Bắt đầu ngày mới').trim(),
          'englishMission': englishMission,
          'volumePercent': 80,
        });
        return 'Đã đặt báo thức $time ${date.day}/${date.month}, ${days.isEmpty ? "một lần" : "lặp ngày ${days.join(", ")}"}, ${englishMission ? "có nhiệm vụ tiếng Anh" : "chỉ đổ chuông"}. Mã: $id.';
      case 'toggle':
      case 'delete':
        final id = args['alarm_id'] as String?;
        final alarms = await platform.list();
        final matches = alarms.where((a) => a['id'] == id);
        if (id == null || matches.isEmpty) {
          throw const FormatException(
            'Cần alarm_id hợp lệ; hãy liệt kê báo thức trước.',
          );
        }
        if (current != null && !await current()) {
          throw StateError('Phiên đã đổi.');
        }
        final revision =
            args['expectedRevision'] ?? matches.first['revision'] ?? 0;
        if (args['action'] == 'delete' || args['enabled'] == false) {
          await platform.invoke<void>('cancelAlarm', {
            'id': id,
            'delete': args['action'] == 'delete',
            'expectedRevision': revision,
          });
        } else {
          if (args['enabled'] != true) {
            throw const FormatException('Cần enabled true hoặc false.');
          }
          final alarm = matches.first;
          final next = nextTrigger(
            alarm['time_hhmm'] as String,
            (alarm['repeat_days'] as List? ?? []).cast<int>(),
            now(),
          );
          await platform.invoke<void>('scheduleAlarm', {
            ...alarm,
            'expectedRevision': revision,
            'triggerAtMillis': next.millisecondsSinceEpoch,
          });
        }
        return '${args['action'] == 'delete'
            ? "Đã xóa"
            : args['enabled'] == true
            ? "Đã bật"
            : "Đã tắt lịch"} báo thức $id.';
      default:
        throw const FormatException('Thao tác báo thức không hợp lệ.');
    }
  }
}
