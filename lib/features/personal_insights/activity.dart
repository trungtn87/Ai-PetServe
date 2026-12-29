import '../health/rides.dart';
import '../health/sleep.dart';
import '../health/steps.dart';
import 'insight.dart';

Insight unavailable(InsightRule rule, Period period, String state) {
  final message = switch (state) {
    'off' => 'Chưa bật theo dõi',
    'denied' => 'Không có quyền đọc',
    'activity' => 'Chưa bật đếm bước',
    'blocked' => 'Thiếu quyền Hoạt động thể chất',
    'playServices' => 'Cần cập nhật Google Play services',
    'counting' => 'Đang đếm. Đi vài bước rồi mở lại.',
    'install' => 'Cần cài hoặc cập nhật Health Connect',
    'unsupported' => 'Thiết bị chưa hỗ trợ',
    _ => 'Lỗi đọc dữ liệu',
  };
  return Insight(
    rule: rule,
    period: period,
    value: message,
    summary: 'Mở Sức khỏe để kiểm tra, rồi làm mới tại đây.',
    sample: 'Chưa thể xác định số mẫu',
    explanation:
        'Nguồn ${rule.title.toLowerCase()} chưa sẵn sàng. Màn này chỉ đọc, không tự xin quyền hay bật theo dõi.',
  );
}

int _average(Iterable<int> values) =>
    (values.reduce((a, b) => a + b) / values.length).round();

String _trend(int now, int before, String Function(int) format) {
  final diff = now - before;
  if (diff == 0) return 'Không đổi so với 7 ngày trước.';
  return '${diff > 0 ? 'Tăng' : 'Giảm'} ${format(diff.abs())} so với 7 ngày trước.';
}

Insight stepInsight(Period period, StepsResult data, int? goal) {
  const rule = InsightRule.steps;
  if (data.state != 'ok') return unavailable(rule, period, data.state);
  final days = {
    for (final entry in data.days.entries) dayOnly(entry.key): entry.value,
  };
  final dates = lastDays(period.end, 7).map(dayOnly);
  final recent = [for (final d in dates) ?days[d]];
  final previous = period.previousWeek;
  final prior = days.entries
      .where((e) => previous.contains(e.key))
      .map((e) => e.value);
  final count = recent.length;
  String steps(int n) => '${formatSteps(n)} bước';
  final target = goal != null && goal > 0 ? goal : null;
  final hits = target == null ? 0 : recent.where((v) => v >= target).length;
  var longest = 0;
  var streak = 0;
  if (target != null) {
    for (final d in dates) {
      final value = days[d];
      streak = value != null && value >= target ? streak + 1 : 0;
      if (streak > longest) longest = streak;
    }
  }
  final comparable = count == 7 && prior.length == 7;
  return Insight(
    rule: rule,
    period: period,
    value: count == 0 ? 'Chưa có bản ghi' : '${steps(_average(recent))}/ngày',
    summary: count == 0
        ? (data.local || data.sheetAvailable ? 'Z chưa có số liệu trong kỳ.' : 'Health Connect chưa có số liệu trong kỳ.')
        : target == null
        ? 'Bạn chưa đặt mục tiêu bước chân.'
        : 'Đạt mục tiêu ${steps(target)} trong $hits/$count ngày có dữ liệu (${percent(hits / count * 100)}).',
    sample:
        '$count/7 ngày có số liệu${count == 7 ? '' : ' · ${7 - count} ngày còn thiếu'}',
    explanation: 'Trung bình chỉ tính ngày có số liệu${data.local || data.sheetAvailable ? '' : ' trong Health Connect'}, kể cả ngày ghi nhận 0 bước. Ngày thiếu dữ liệu ngắt chuỗi đã xác nhận. Chỉ so trung bình khi cả hai kỳ có đủ 7 ngày.',
    details: [
      if (target != null && count > 0)
        'Chuỗi đạt mục tiêu dài nhất trong kỳ là $longest ngày.',
      '${previous.label} · ${prior.length}/7 ngày${comparable ? ' · ${steps(_average(prior))}/ngày' : ''}',
      if (comparable) _trend(_average(recent), _average(prior), steps),
      for (final d in dates)
        '${shortDate(d)} · ${days[d] == null ? 'Chưa có số liệu' : steps(days[d]!)}',
    ],
  );
}

Insight sleepInsight(Period period, SleepData data) {
  const rule = InsightRule.sleep;
  if (data.state != 'on') return unavailable(rule, period, data.state);
  final nights = groupNights(data.sleeps).values.map((e) => e.main);
  final recent = nights.where((e) => period.contains(dayOnly(e.day))).toList()
    ..sort((a, b) => a.day.compareTo(b.day));
  final valid = recent.where((e) => !e.partial);
  final count = valid.length;
  final partial = recent.length - count;
  final manual = valid.where((e) => e.manual).length;
  final previous = period.previousWeek;
  final prior = nights.where(
    (e) => previous.contains(dayOnly(e.day)) && !e.partial,
  );
  int averageMinutes(Iterable<Sleep> values) =>
      (_average(values.map((e) => e.duration.inSeconds)) / 60).round();
  String minutes(int n) => formatDuration(Duration(minutes: n));
  final comparable = count == 7 && prior.length == 7;
  return Insight(
    rule: rule,
    period: period,
    value: count == 0
        ? (partial == 0 ? 'Chưa có bản ghi' : 'Thiếu dữ liệu giấc chính')
        : '${minutes(averageMinutes(valid))}/đêm',
    summary: comparable
        ? _trend(averageMinutes(valid), averageMinutes(prior), minutes)
        : 'Chưa đủ hai kỳ trọn vẹn để so sánh.',
    sample:
        '$count/7 đêm hợp lệ · $partial đêm thiếu một phần · ${7 - recent.length} đêm chưa ghi',
    explanation:
        'Theo ngày thức dậy, chỉ tính giấc dài nhất. Bỏ giấc phụ và đêm thiếu một phần. Trung bình dùng $manual đêm nhập hoặc chỉnh tay và ${count - manual} đêm máy ước đoán. Chỉ so hai kỳ đủ 7 đêm.',
    details: [
      '${previous.label} · ${prior.length}/7 đêm hợp lệ${comparable ? ' · ${minutes(averageMinutes(prior))}/đêm' : ''}',
      for (final e in recent)
        '${shortDate(e.day)} · ${e.partial ? 'Thiếu một phần' : formatDuration(e.duration)} · ${e.manual ? 'Chỉnh tay' : 'Ước đoán'}',
    ],
  );
}

Insight rideInsight(Period period, List<Ride> rides) {
  final recent = rides.where((e) => period.contains(dayOnly(e.start))).toList()
    ..sort((a, b) => a.start.compareTo(b.start));
  final previous = period.previousWeek;
  final prior = rides.where((e) => previous.contains(dayOnly(e.start)));
  double meters(Iterable<Ride> rows) =>
      rows.fold(0.0, (sum, e) => sum + e.meters);
  int days(Iterable<Ride> rows) =>
      rows.map((e) => dayOnly(e.start)).toSet().length;
  final duration = recent.fold(Duration.zero, (sum, e) => sum + e.duration);
  final gaps = recent.where((e) => e.hasGap).length;
  return Insight(
    rule: InsightRule.rides,
    period: period,
    value: recent.isEmpty
        ? 'Chưa có chuyến đã lưu'
        : '${formatDistance(meters(recent))} · ${formatDuration(duration)}',
    summary: recent.isEmpty
        ? 'Chỉ các chuyến bạn chọn lưu mới được tính.'
        : '${recent.length} chuyến đã lưu trong ${days(recent)} ngày.${gaps > 0 ? ' $gaps chuyến bị ngắt GPS.' : ''}',
    sample:
        '7 ngày trước · ${prior.isEmpty ? 'Chưa có chuyến đã lưu' : '${prior.length} chuyến · ${formatDistance(meters(prior))}'}',
    explanation: 'Tính theo ngày bắt đầu chuyến. Chỉ cộng quãng đường và thời gian đã ghi, không bù đoạn mất GPS. Ngày trống chỉ cho biết chưa có chuyến được lưu.',
    details: [
      '${previous.label} · ${days(prior)} ngày có chuyến đã lưu${prior.any((e) => e.hasGap) ? ' · Có ngắt GPS' : ''}',
      for (final e in recent)
        '${shortDate(e.start)} · ${formatDistance(e.meters)} · ${formatDuration(e.duration)}${e.hasGap ? ' · Ngắt GPS' : ''}',
    ],
  );
}
