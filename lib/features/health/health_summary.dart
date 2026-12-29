import 'health_question.dart';
import 'sleep.dart';

typedef SavedRide = ({DateTime start, double km, Duration duration});

class HealthData {
  const HealthData({
    required this.states,
    this.steps = const {},
    this.goal,
    this.sleeps = const [],
    this.rides = const [],
  });
  final Map<HealthPart, String> states;
  final Map<DateTime, int> steps;
  final int? goal;
  final List<Sleep> sleeps;
  final List<SavedRide> rides;
}

class HealthSummary {
  const HealthSummary(this.text, this.label, this.notice);
  final String text;
  final String label;
  final String notice;
}

String _duration(Duration d) {
  final minutes = (d.inSeconds / 60).round();
  return [
    if (minutes >= 60) '${minutes ~/ 60} giờ',
    if (minutes % 60 != 0 || minutes == 0) '${minutes % 60} phút',
  ].join(' ');
}

String _coverage(int count, int days, String unit) =>
    'có số $count/$days $unit${days == 7 && count < 4 ? ', chưa đủ để so' : ''}';

String _unavailable(HealthPart part, String state) {
  final name = switch (part) {
    HealthPart.steps => 'Bước chân',
    HealthPart.sleep => 'Giờ ngủ',
    HealthPart.rides => 'Đạp xe',
  };
  return switch (state) {
    'activity' => 'Mở Sức khỏe và chọn Bật đếm bước.',
    'blocked' => 'Z chưa có quyền Hoạt động thể chất nên chưa đếm được.',
    'playServices' => 'Cần cập nhật Google Play services để đếm bước.',
    'counting' => 'Đang đếm. Đi vài bước rồi mở lại.',
    'foreground' => 'Mở app Z rồi hỏi lại để mình đọc bước chân',
    'off' => 'Bạn chưa bật ghi giờ ngủ. Mở Sức khỏe → Giờ ngủ để bật.',
    'denied' =>
      part == HealthPart.steps
          ? 'Z thiếu quyền đọc bước chân trong Health Connect. Mở Health Connect → Quyền ứng dụng → Z → Bước chân.'
          : 'Z thiếu quyền Hoạt động thể chất để ghi giờ ngủ. Mở Cài đặt → Ứng dụng → Z → Quyền.',
    'unsupported' => '$name chưa được hỗ trợ trên máy này.',
    'install' => 'Cần cài hoặc cập nhật Health Connect để đọc bước chân.',
    'ok' || 'on' => '$name chưa có số liệu.',
    _ => 'Chưa đọc được phần $name.',
  };
}

/// Bước tính từ hôm qua. Đêm và chuyến tính theo ngày lịch tại nơi ghi,
/// kể cả hôm nay. Không lấy hiệu hai mốc nửa đêm vì ngày có thể dài 23/25 giờ.
HealthSummary summarizeHealth(HealthData data, DateTime now) {
  DateTime day(int ago) => DateTime(now.year, now.month, now.day - ago);
  const windows = [(0, 7), (7, 7), (0, 30)];
  final lines = <String>[], labels = <String>[], notices = <String>[];
  for (final entry in data.states.entries) {
    final part = entry.key, state = entry.value;
    final before = labels.length;
    if (part == HealthPart.steps && state == 'ok') {
      final today = data.steps[day(0)];
      final reports = <String>[];
      if (today != null) reports.add('- Hôm nay: $today bước, chưa hết ngày');
      for (final (offset, n) in windows) {
        final values = [
          for (int i = 1; i <= n; i++) ?data.steps[day(i + offset)],
        ];
        final period = offset > 0
            ? '7 ngày trước đó'
            : n == 7
            ? '7 ngày qua'
            : '30 ngày';
        final total = values.fold(0, (a, b) => a + b);
        final goal = data.goal;
        final average = values.isEmpty
            ? ''
            : '$total bước, trung bình ${(total / values.length).round()} bước, ';
        final reached = goal == null || values.isEmpty
            ? ''
            : ', đạt mục tiêu $goal bước ${values.where((v) => v >= goal).length} ngày';
        reports.add(
          '- $period: $average${_coverage(values.length, n, 'ngày')}$reached',
        );
        if (offset == 0 && n == 30 && (today != null || values.isNotEmpty)) {
          labels.add('bước chân');
          lines.addAll(['Bước chân:', ...reports]);
        }
      }
    }
    if (part == HealthPart.sleep && (state == 'on' || state == 'ok')) {
      final nights = groupNights(data.sleeps);
      final reports = <String>[];
      final last = nights[day(0)]?.main;
      if (last != null) reports.add('- Đêm qua: ${_duration(last.duration)}');
      var recent = 0;
      for (final (offset, n) in windows) {
        final values = [
          for (int i = 0; i < n; i++) ?nights[day(i + offset)]?.main,
        ];
        if (offset == 0 && n == 7) recent = values.length;
        final period = offset > 0
            ? '7 đêm trước đó'
            : n == 7
            ? '7 đêm qua'
            : '30 đêm';
        final total = values.fold(Duration.zero, (a, b) => a + b.duration);
        final average = values.isEmpty
            ? ''
            : '${_duration(total)} tổng cộng, trung bình ${_duration(total ~/ values.length)}, ';
        reports.add(
          '- $period: $average${_coverage(values.length, n, 'đêm')}, thiếu ${n - values.length} đêm, '
          '${values.where((v) => v.manual).length} đêm tự sửa, ${values.where((v) => v.partial).length} đêm máy thiếu đoạn',
        );
        if (n == 30 && values.isNotEmpty) {
          labels.add('giờ ngủ, $recent đêm có số');
          lines.addAll([
            'Giờ ngủ (điện thoại ước đoán, có thể sai):',
            ...reports,
          ]);
        }
      }
    }
    if (part == HealthPart.rides && state == 'ok') {
      final reports = <String>[];
      for (final (offset, n) in windows) {
        final values = data.rides.where((ride) {
          final d = DateTime(ride.start.year, ride.start.month, ride.start.day);
          return !d.isBefore(day(offset + n - 1)) && !d.isAfter(day(offset));
        }).toList();
        final km = values.fold(0.0, (sum, r) => sum + r.km);
        final duration = values.fold(
          Duration.zero,
          (sum, r) => sum + r.duration,
        );
        final period = offset > 0
            ? '7 ngày trước đó'
            : n == 7
            ? '7 ngày qua'
            : '30 ngày';
        reports.add(
          '- $period: ${values.isEmpty ? 'không ghi chuyến nào' : '${values.length} chuyến, ${km.toStringAsFixed(2)} km, ${_duration(duration)}, trung bình ${(km / values.length).toStringAsFixed(2)} km/chuyến'}',
        );
        if (n == 30 && values.isNotEmpty) {
          labels.add('chuyến đạp');
          lines.addAll(['Đạp xe:', ...reports]);
        }
      }
      if (before == labels.length) {
        const empty = 'Đạp xe: 30 ngày qua không ghi chuyến nào.';
        notices.add(empty);
        lines.add(empty);
        continue;
      }
    }
    if (before == labels.length) notices.add(_unavailable(part, state));
  }
  return HealthSummary(
    labels.isEmpty ? '' : ['SỐ LIỆU DO ĐIỆN THOẠI TÍNH', ...lines].join('\n'),
    labels.join(', '),
    notices.join('\n'),
  );
}
