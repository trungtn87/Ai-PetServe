import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:petserve/core/theme/app_theme.dart';
import 'package:petserve/features/health/drive/backup.dart';
import 'package:petserve/features/health/drive/rows.dart';
import 'package:petserve/features/health/health_screen.dart';
import 'package:petserve/features/health/rides.dart';
import 'package:petserve/features/health/sleep.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'health_chat_test.dart' show prepare, capture, output;
import 'health_drive_fake.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('petserve/health_restore');
  late FakeDrive f;
  final copied = <int>{};
  var writes = 0;
  var stop = false;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    f = FakeDrive();
    copied.clear();
    writes = 0;
    stop = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      final a = call.arguments as Map;
      writes++;
      switch (call.method) {
        case 'steps':
          fail('Chép về không được ghi lại bước vào máy.');
        case 'sleep':
          final s = Sleep.fromMap({
            'id': writes,
            'startedAt': a['start'],
            'endedAt': a['end'],
            ...a,
          });
          if (f.sleep.data.any(
            (v) => v.start.isBefore(s.end) && s.start.isBefore(v.end),
          )) {
            return false;
          }
          f.sleep.data.add(s);
        case 'ride':
          if (stop) throw PlatformException(code: 'stop');
          final hasPoints = (a['place'] as List).isNotEmpty;
          if (f.rides.data.any((r) => r.startMs == a['start'])) {
            return hasPoints && copied.add(a['start']) ? 'filled' : 'existing';
          }
          final ride = Ride.fromMap({
            'id': writes,
            'startedAt': a['start'],
            'endedAt': a['end'],
            ...a,
            'segments': a['count'],
          });
          f.rides.data.add(ride);
          if (!hasPoints) return 'inserted';
          copied.add(a['start']);
          expect(a['place'], [0.123, 0.321, 0.1, 0.32, 0.12, 0.3]);
          expect(a['segments'], [0, 0, 1]);
          return 'inserted';
      }
      return true;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'khứ hồi qua kho trống, gián đoạn rồi lặp, không ghi ngược lên bảng',
    () async {
      f.steps.days[DateTime(2026, 2, 27)] = 120;
      f.steps.days[DateTime(2026, 3, 1)] = 642;
      await f.drive.sync();
      final count = f.writes;
      if (output != null) {
        await File('$output/rows.json').writeAsString(jsonEncode(f.tables));
        await File('$output/${routeName(trip(40).start)}')
            .writeAsString(f.media.values.single);
      }
      f.steps.days.clear();
      f.rides.data.clear();
      f.sleep.data.clear();
      SharedPreferences.setMockInitialValues({});
      final preview = (await f.drive.preview())!;
      expect(preview.routes, 1);
      expect(preview.skipped, 0);
      expect(writes, 0);
      stop = true;
      expect(await f.drive.restore(preview), false);
      expect(f.sleep.data.length, 2);
      stop = false;
      for (var i = 0; i < 2; i++) {
        expect(await f.drive.restore(preview), true);
      }
      expect((await f.drive.readSteps()).days[day], 1234);
      expect(f.sleep.data.length, 2);
      expect(
        sleepCells(groupNights(f.sleep.data)[day]!),
        sleepCells(Night(night, [nap])),
      );
      expect(tripCells(f.rides.data.single, null), tripCells(trip(40), null));
      await f.drive.sync();
      expect(f.drive.lastError, isEmpty);
      expect(f.writes, count);
      expect(f.drive.suggest, isFalse);
      expect(
        marks(await SharedPreferences.getInstance()),
        contains('n${serial(day)}'),
      );
    },
  );

  test('04B thiếu GPX, bổ sung một lần, không ghi ngược', () async {
    await f.drive.sync();
    final total = f.writes;
    final id = f.media.keys.single, xml = f.media[id]!;
    f.rides.data.clear();
    f.media[id] = 'broken';
    final initial = (await f.drive.preview())!;
    expect(await f.drive.restore(initial), true);
    expect([initial.added, initial.missing], [1, 1]);
    f.media[id] = xml;
    final next = (await f.drive.preview())!;
    expect(await f.drive.restore(next), true);
    expect([next.added, next.filled, next.missing], [0, 1, 0]);
    expect(await f.drive.restore(next), true);
    expect([next.filled, next.existing], [0, 1]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$pendingPrefix${tripKey(trip(40).startMs)}',
      'delete',
    );
    expect(await f.drive.restore(next), true);
    expect(next.blocked, 1);
    expect(f.rides.data.length, 1);
    expect(f.writes, total);
  });

  test('dòng hỏng và GPX lỗi vẫn lấy được chuyến, không theo thực thể hay liên kết', () async {
    await f.drive.sync();
    final file = f.media.keys.single, xml = f.media.values.single;
    f.days.add(['bad', 1]);
    f.trips.add([serial(day)]);
    f.days.add([serial(day) - 1, -1]);
    for (final bad in [
      '<bad>',
      xml.replaceFirst('0.123', '91'),
      xml.replaceFirst('0.321', 'NaN'),
      '<!DOCTYPE test SYSTEM "https://example.invalid/test">$xml',
      xml.replaceFirst('<trk>', '<link href="https://example.invalid/"/><trk>'),
    ]) {
      f.media[file] = bad;
      final p = (await f.drive.preview())!;
      expect(p.skipped, 3);
      expect(p.rides.length, 1);
      expect(p.routes, 0);
    }
    f.files[file]!['size'] = '${gpxLimit + 1}';
    expect((await f.drive.preview())!.routes, 0);
    f.files.remove(file);
    expect((await f.drive.preview())!.rides.length, 1);
  });
  test('đứt mạng trước khi xem, không ghi. Giữ số bước cao hơn và giấc chồng giờ trên máy', () async {
    await f.drive.sync();
    f.lose = f.calls + 4;
    expect(await f.drive.preview(), isNull);
    expect(writes, 0);
    f.steps.days[day] = 13;
    f.sleep.data.removeLast();
    final preview = (await f.drive.preview())!;
    expect(await f.drive.restore(preview), true);
    expect(f.steps.days[day], 13);
    expect((await f.drive.readSteps()).days[day], 1234);
    f.steps.days[day] = 2345;
    expect(await f.drive.restore(preview), true);
    expect((await f.drive.readSteps()).days[day], 2345);
    expect(f.sleep.data.first, night);
    expect(f.sleep.data.length, 2);
  });

  for (final broken in [1, 6, 7]) {
    test('khôi phục từng phần của dòng ngày hỏng cột $broken', () async {
      await f.drive.sync();
      f.days[1][broken] = 'bad';
      f.sleep.data.clear();
      f.steps.days.clear();
      final plan = (await f.drive.preview())!;
      expect(plan.skipped, 1);
      expect(await f.drive.restore(plan), isTrue);
      expect((await f.drive.readSteps()).days.containsKey(day), broken != 1);
      expect(f.steps.days, isEmpty);
      expect(f.sleep.data.length, broken == 6 ? 0 : 2);
    });
  }

  test('bỏ giấc máy đoán quá dài, vẫn lấy phần khác của dòng', () async {
    await f.drive.sync();
    f.sleep.data.clear();
    final long = Sleep(
      id: 3,
      start: night.end.subtract(const Duration(hours: 20)),
      end: night.end,
      offset: night.offset,
      manual: false,
      partial: false,
    );
    void put(Sleep main) {
      final cells = sleepCells(Night(main, [nap]));
      for (final (i, col) in sleepFields.indexed) {
        f.days[1][col] = cells[i];
      }
    }

    put(long);
    final plan = (await f.drive.preview())!;
    expect(plan.skipped, 0);
    expect(plan.steps[serial(day)], 1234);
    expect(plan.sleeps.single.start, nap.start);
    put(
      Sleep(
        id: 3,
        start: long.start,
        end: long.end,
        offset: long.offset,
        manual: true,
        partial: false,
      ),
    );
    expect((await f.drive.preview())!.sleeps, hasLength(2));
  });

  for (final manual in [true, false]) {
    test('giấc chồng giờ ưu tiên tự sửa rồi độ dài · $manual', () async {
      f.sleep.data.removeLast();
      await f.drive.sync();
      final early = Sleep(
        id: 3,
        start: night.start,
        end: night.start.add(const Duration(hours: 1)),
        offset: night.offset,
        manual: manual,
        partial: false,
      );
      final fields = sleepCells(Night(early, []));
      final row = List<Object?>.filled(dayHeaders.length, null);
      row[0] = serial(early.day);
      for (final (i, col) in sleepFields.indexed) {
        row[col] = fields[i];
      }
      f.days.insert(manual ? 2 : 1, row);
      f.sleep.data.clear();
      final plan = (await f.drive.preview())!;
      expect(await f.drive.restore(plan), isTrue);
      expect(f.sleep.data.single.end, manual ? early.end : night.end);
    });
  }

  for (final dark in [false, true]) {
    testWidgets('375 × 667, 12 tháng và xem trước · tối chữ lớn $dark', (
      tester,
    ) async {
      await prepare(tester, scale: dark ? 1.4 : 1);
      for (var i = 0; i < 11; i++) {
        if (i == 4) continue;
        final d = DateTime(2025, 3 + i, 10);
        f.steps.days[d] = 900 + (i * 719) % 2400;
        final end = DateTime.utc(d.year, d.month, 10, 6);
        f.sleep.data.add(
          Sleep(
            id: 10 + i,
            start: end.subtract(Duration(hours: 5 + i % 4)),
            end: end,
            offset: Duration.zero,
            manual: false,
            partial: false,
          ),
        );
        f.rides.data.add(
          Ride(
            id: 10 + i,
            start: end,
            end: end.add(const Duration(minutes: 35)),
            duration: const Duration(minutes: 35),
            meters: 2000 + (i * 727) % 3000,
            segments: 2,
          ),
        );
      }
      await f.drive.sync();
      await tester.pumpWidget(
        RepaintBoundary(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: dark ? AppTheme.dark() : AppTheme.light(),
            home: HealthScreen(
              drive: f.drive,
              steps: f.steps,
              sleep: f.sleep,
              rides: f.rides,
              now: () => day,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('12 tháng'));
      await tester.pumpAndSettle();
      expect(find.textContaining('có số'), findsWidgets);
      await tester.tap(find.text('12').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('12/2025'), findsOneWidget);
      await capture(tester, dark ? 'months-dark' : 'months');
      await tester.pageBack();
      await tester.pumpAndSettle();
      final button = find.text('Lấy lại từ Drive');
      await tester.scrollUntilVisible(
        button,
        350,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await capture(tester, dark ? 'drive-dark' : 'drive');
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Chép về'), findsOneWidget);
      expect(find.textContaining('Google Sheets'), findsOneWidget);
      await capture(tester, dark ? 'restore-dark' : 'restore');
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();
      expect(writes, 0);
      f.days.add(['private']);
      final line = f.days.length;
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        find.text('Dòng $line ở trang Theo ngày không đọc được.'),
        findsOneWidget,
      );
      expect(find.textContaining('private'), findsNothing);
      await tester.tap(find.text('Để sau'));
      await tester.pumpAndSettle();
      expect(writes, 0);
    });
  }
}
