import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/health/rides.dart';
import 'package:petserve/features/health/sleep.dart';
import 'package:petserve/features/health/steps.dart';
import 'package:petserve/features/personal_insights/activity.dart';
import 'package:petserve/features/personal_insights/insight.dart';
import 'package:petserve/features/personal_insights/source.dart';
import 'package:shared_preferences/shared_preferences.dart';

DateTime _day(int day) => DateTime(2026, 4, day);
final _period = Period.weekEnding(_day(14));

Sleep _sleep(int day, int hours, {bool partial = false, bool manual = false}) {
  final end = DateTime.utc(2026, 4, day, 7);
  return Sleep(
    id: day,
    start: end.subtract(Duration(hours: hours)),
    end: end,
    offset: Duration.zero,
    manual: manual,
    partial: partial,
  );
}

Ride _ride(int day, int segments) => Ride(
  id: day,
  start: DateTime.utc(2026, 4, day, 23, 50),
  end: DateTime.utc(2026, 4, day + 1, 0, 10),
  duration: const Duration(minutes: 20),
  meters: 3600,
  segments: segments,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Mục tiêu đạt 4/5 ngày, 0 là số thật và hai ngày trống ngắt chuỗi', () {
    final data = StepsResult('ok', {
      _day(7): 10000,
      _day(8): 10000,
      _day(9): 10000,
      _day(10): 10000,
      _day(12): 10000,
      _day(13): 0,
      _day(15): 15000,
    });
    final card = stepInsight(_period, data, 10000);
    expect(card.summary, contains('4/5 ngày có dữ liệu (80%)'));
    expect(card.sample, '5/7 ngày có số liệu · 2 ngày còn thiếu');
    expect(card.value, '8.000 bước/ngày');
    expect(card.details.first, contains('3 ngày'));
    expect(card.details, contains('13/4 · 0 bước'));
    expect(card.details, contains('14/4 · Chưa có số liệu'));
    expect(
      stepInsight(_period, data, null).summary,
      contains('chưa đặt mục tiêu'),
    );
    expect(
      stepInsight(_period, const StepsResult('ok'), 1000).value,
      'Chưa có bản ghi',
    );
  });

  test('Đủ hai kỳ mới so trung bình bước và giấc chính', () {
    final steps = StepsResult('ok', {
      for (var d = 1; d <= 14; d++) _day(d): d <= 7 ? 1000 : 800,
    });
    expect(
      stepInsight(_period, steps, null).details,
      contains('Giảm 200 bước so với 7 ngày trước.'),
    );
    final sleep = SleepData('on', [
      for (var d = 1; d <= 14; d++) _sleep(d, d <= 7 ? 6 : 7),
    ]);
    final card = sleepInsight(_period, sleep);
    expect(card.summary, 'Tăng 1 giờ so với 7 ngày trước.');
    expect(card.value, '7 giờ/đêm');
  });

  test(
    'Ngày thức dậy lấy giấc dài nhất, bỏ đêm thiếu, đọc lại đêm sửa và xóa',
    () {
      final sleeps = [
        _sleep(9, 1),
        _sleep(9, 8, manual: true),
        _sleep(10, 6),
        _sleep(11, 7, partial: true),
        _sleep(11, 1),
      ];
      Insight read() => sleepInsight(_period, SleepData('on', sleeps));
      expect(read().value, '7 giờ/đêm');
      expect(
        read().sample,
        '2/7 đêm hợp lệ · 1 đêm thiếu một phần · 4 đêm chưa ghi',
      );
      expect(
        read().explanation,
        contains('1 đêm nhập hoặc chỉnh tay và 1 đêm máy ước đoán'),
      );
      sleeps.removeAt(2);
      expect(read().value, '8 giờ/đêm');
      sleeps[1] = _sleep(9, 5, manual: true);
      expect(read().value, '5 giờ/đêm');
      expect(
        sleepInsight(_period, SleepData('denied', sleeps)).details,
        isEmpty,
      );
      expect(
        sleepInsight(_period, const SleepData('off')).value,
        contains('Chưa bật'),
      );
      expect(
        sleepInsight(_period, const SleepData('error')).value,
        contains('Lỗi đọc'),
      );
    },
  );

  test(
    'Đạp xe qua nửa đêm lấy ngày bắt đầu, có GPS ngắt và nhiều chuyến một ngày',
    () {
      final card = rideInsight(_period, [
        _ride(7, 1),
        _ride(8, 1),
        _ride(8, 2),
        _ride(14, 1),
      ]);
      expect(card.value, '10,8 km · 1 giờ');
      expect(
        card.summary,
        '3 chuyến đã lưu trong 2 ngày. 1 chuyến bị ngắt GPS.',
      );
      expect(card.sample, contains('1 chuyến · 3,6 km'));
      expect(rideInsight(_period, []).value, contains('Chưa có chuyến đã lưu'));
    },
  );

  test('Chỉ gọi đọc ngày và danh sách chuyến đã lưu, không xin quyền, lưu hay gọi mạng', () async {
    SharedPreferences.setMockInitialValues({StepsStore.goalKey: 5000});
    const source = InsightsSource();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    var revoked = false;
    for (final name in ['sleep', 'steps', 'rides']) {
      final channel = MethodChannel('petserve/$name');
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add('$name/${call.method}');
        return switch (name) {
          'sleep' => {'state': 'off', 'sleeps': []},
          'steps' => {
            'state': revoked ? 'denied' : 'ok',
            'days': [
              {'day': '2026-04-14', 'steps': 7000},
            ],
          },
          // A pending short trip can only be obtained by calling status.
          _ =>
            call.method == 'list'
                ? []
                : {
                    'short': {'id': 123},
                  },
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
    final prefs = await SharedPreferences.getInstance();
    var clients = 0;
    await HttpOverrides.runZoned(
      () async {
        final step = await source.health(InsightRule.steps, _day(15));
        expect(step.summary, contains('1/1'));
        revoked = true;
        expect(
          (await source.health(InsightRule.steps, _day(15))).value,
          'Không có quyền đọc',
        );
        expect(
          (await source.health(InsightRule.sleep, _day(15))).value,
          'Chưa bật theo dõi',
        );
        expect(
          (await source.health(InsightRule.rides, _day(15))).value,
          'Chưa có chuyến đã lưu',
        );
      },
      createHttpClient: (_) {
        clients++;
        throw StateError('Offline');
      },
    );
    expect(clients, 0);
    expect(calls, ['steps/read', 'steps/read', 'sleep/read', 'rides/list']);
    expect(prefs.getKeys(), {StepsStore.goalKey});
    expect(prefs.getInt(StepsStore.goalKey), 5000);
  });
}
