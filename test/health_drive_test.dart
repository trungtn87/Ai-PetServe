import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/core/storage/google_drive_storage.dart';
import 'package:petserve/features/health/drive/archive.dart';
import 'package:petserve/features/health/drive/backup.dart';
import 'package:petserve/features/health/drive/rows.dart';
import 'package:petserve/features/health/sleep.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'health_drive_fake.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeDrive f;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    f = FakeDrive();
  });
  test(
    'chưa đăng nhập, mở app, sửa, xóa và kết thúc đều không gọi Drive',
    () async {
      await f.storage.clear();
      await f.drive.resume();
      await f.drive.change('edit1', () async {});
      await f.drive.change('all', () async {});
      await f.drive.sync();
      expect(f.calls, 0);
    },
  );
  test('máy đã từng ghi không hạ số bước lớn hơn của máy khác', () async {
    f.steps.days[day] = 1200;
    await f.drive.sync();
    f.days[1][1] = 8000;
    f.steps.days[day] = 1500;
    await f.drive.sync();
    expect(f.drive.lastError, isEmpty);
    expect(f.days[1][1], 8000);
    expect(
      marks(await SharedPreferences.getInstance()),
      isNot(contains('s${serial(day)}')),
    );
  });

  test(
    'lịch sử chỉ ở Sheets, mất mạng hoặc đổi tài khoản chỉ còn số điện thoại',
    () async {
      final old = DateTime(2025, 2, 1);
      f.steps.days[old] = 889;
      await f.drive.sync();
      f.steps.days
        ..clear()
        ..[day] = 12;
      final writes = f.writes;
      expect((await f.drive.readSteps()).days, {old: 889, day: 1234});
      f.steps.days[day] = 1800;
      expect((await f.drive.readSteps()).days[day], 1800);
      f.offline = true;
      expect((await f.drive.readSteps()).days, {day: 1800});
      f.offline = false;
      f.email = 'other@example.invalid';
      expect((await f.drive.readSteps()).days, {day: 1800});
      await f.storage.clear();
      final calls = f.calls;
      expect((await f.drive.readSteps()).days, {day: 1800});
      expect(f.calls, calls);
      expect(f.writes, writes);
    },
  );

  test('tệp cũ hỏng không chặn lưu mới, vẫn thử lại ở lần tiếp', () async {
    f.steps.failLegacy = true;
    await f.drive.sync();
    expect(f.days[1][1], 1234);
    expect(f.drive.lastError, contains('bản cũ'));
    f.steps.failLegacy = false;
    f.steps.old[day] = 8000;
    await f.drive.sync();
    expect(f.drive.lastError, isEmpty);
    expect(f.days[1][1], 8000);
  });

  test('gửi lại lịch sử cũ sau khi lỗi, chỉ đánh dấu sau thành công', () async {
    final older = DateTime(2025, 1, 1);
    f.steps.old.addAll({older: 501, day: 8000});
    f.beforeBatch = () async => throw Exception('interrupted');
    await f.drive.sync();
    expect(f.drive.lastError, isNotEmpty);
    f.beforeBatch = null;
    await f.drive.sync();
    expect(f.drive.lastError, isEmpty);
    expect((await f.drive.readSteps()).days, {older: 501, day: 8000});
    final count = f.steps.legacyReads;
    await f.drive.sync();
    expect(f.steps.legacyReads, count);
    expect(f.steps.old[day], 8000);
  });

  test('lần đầu lưu cả đường đi, không lặp, kết thúc khi app đóng', () async {
    await f.drive.resume();
    expect(f.drive.lastError, isEmpty);
    expect(f.days[1][1], 1234);
    expect(f.trips.length, 2);
    expect(f.media.values.single.split('<trkseg>'), hasLength(3));
    expect(f.media.values.single, isNot(contains('<time>')));
    final count = f.writes, calls = f.calls;
    await f.drive.resume();
    expect(f.calls, calls);
    await Future.wait([f.drive.sync(), f.drive.sync()]);
    expect(f.writes, count);
    f.rides.data.insert(0, trip(50));
    await f.drive.resume();
    expect(f.days[1][8], 2);
    expect(f.media.length, 2);
    expect(f.trips[1][0], serial(day));
  });
  test('mất từng phản hồi khi khởi tạo, gửi GPX và ghi bảng', () async {
    await f.drive.sync();
    final total = f.calls;
    expect(total, greaterThan(10));
    for (var i = 1; i <= total; i++) {
      SharedPreferences.setMockInitialValues({});
      final server = FakeDrive()..lose = i;
      await server.drive.sync();
      await server.drive.sync();
      expect(server.drive.lastError, isEmpty, reason: 'request $i');
      expect(server.files.length, 5);
      expect(server.media.length, 1);
      expect(server.days.length, 2);
      expect(server.trips.length, 2);
    }
  });
  test(
    'máy mới 400 ngày, ít bước hơn, thiếu dữ liệu không xóa, thêm ngày mới',
    () async {
      for (var i = 1; i < 400; i++) {
        f.steps.days[day.subtract(Duration(days: i))] = i;
      }
      await f.drive.sync();
      final before = jsonEncode(f.tables);
      SharedPreferences.setMockInitialValues({});
      f.steps.days.clear();
      f.sleep.data.clear();
      f.rides.data.clear();
      await f.drive.resume();
      expect(f.drive.suggest, isTrue);
      expect(jsonEncode(f.tables), before);
      f.steps.days[day] = 1;
      await f.drive.sync();
      expect(jsonEncode(f.tables), before);
      f.steps.days[day.add(const Duration(days: 1))] = 1;
      await f.drive.sync();
      expect(f.days.length, 402);
      expect(f.days.last[8], 0);
    },
  );
  test('xóa chuyến ngoại tuyến sau đăng xuất chỉ xóa đúng tệp', () async {
    f.rides.data.add(trip(50));
    await f.drive.sync();
    final id = f.media.keys.first;
    await f.storage.clear();
    final calls = f.calls;
    final r = f.rides.data.first;
    await f.drive.change(tripKey(r.startMs), () async {
      f.rides.data.removeAt(0);
    }, day: serial(r.start));
    await f.drive.sync();
    expect(f.calls, calls);
    f.storage.account = const GoogleDriveAccount(
      email: 'second@example.invalid',
      folderId: 'parent',
    );
    await f.drive.sync();
    expect(f.calls, calls);
    f.storage.account = account;
    f.offline = true;
    await f.drive.sync();
    expect(f.trips.length, 3);
    f.offline = false;
    await f.drive.sync();
    expect(f.trips.length, 2);
    expect(f.files[id]!['trashed'], true);
    expect(f.days[1][8], 1);
    final other = f.media.keys.last;
    f.files[other]!['appProperties'] = {};
    await f.drive.change(tripKey(f.rides.data.single.startMs), () async {
      f.rides.data.clear();
    }, day: serial(day));
    await f.drive.sync();
    expect(f.files[other]!['trashed'], false);
  });
  test('xóa một đêm, xóa cục bộ và xóa cả hai khi mất mạng', () async {
    await f.drive.sync();
    await f.drive.clearLocal(() async => f.sleep.data.clear());
    await f.drive.sync();
    expect(f.days[1][2], isNotNull);
    for (final key in ['delete${serial(day)}', 'all']) {
      f.sleep.data.add(night);
      await f.drive.change('edit${serial(day)}', () async {});
      await f.drive.sync();
      f.offline = true;
      await f.drive.change(key, () async => f.sleep.data.clear());
      await f.drive.sync();
      expect(f.days[1][2], isNotNull);
      f.offline = false;
      await f.drive.sync();
      for (final i in sleepFields) {
        expect(f.days[1][i], isNull);
      }
      expect(f.days[1][1], 1234);
    }
  });
  test(
    'đổi chỗ, thêm, thiếu cột, thùng rác, đổi tên, trùng, hết quyền',
    () async {
      await f.drive.sync();
      for (final row in f.days) {
        row.insert(0, row.removeAt(1));
        row.insert(1, 'Owner');
      }
      f.steps.days[day] = 2222;
      await f.drive.sync();
      expect(f.days[1].take(2), [2222, 'Owner']);
      f.days[0][0] = 'x';
      await f.drive.sync();
      expect(f.drive.status, contains('Bước'));
      f.days[0][0] = 'Bước';
      final book = f.files['f2']!;
      book['trashed'] = true;
      await f.drive.sync();
      expect(f.drive.lastError, isNotEmpty);
      book['trashed'] = false;
      book['name'] = 'new';
      await f.drive.sync();
      expect(f.drive.lastError, isNotEmpty);
      book['name'] = 'PetServe Z sức khỏe';
      f.files['other'] = {...book, 'id': 'other'};
      await f.drive.sync();
      expect(f.drive.lastError, isNotEmpty);
      f.files.remove('other');
      f.fail = f.calls + 2;
      await f.drive.sync();
      expect(f.drive.status, contains('đăng nhập'));
      expect(f.drive.status, isNot(contains('1234')));
      expect(f.drive.status, isNot(contains('0.123')));
    },
  );
  test('thêm dòng trước khi ghi và truy vấn từng tệp sau mốc 1000', () async {
    for (var i = 1; i <= 1001; i++) {
      f.steps.days[day.subtract(Duration(days: i))] = 1;
    }
    await f.drive.sync();
    expect(f.drive.lastError, isEmpty);
    expect(f.days.length, 1003);
    for (var i = 1; i <= 1000; i++) {
      f.trips.add(tripCells(trip(-i), null));
    }
    f.capacity[1] = f.trips.length;
    f.rides.data.add(trip(52));
    await f.drive.sync();
    expect(f.drive.lastError, isEmpty);
    expect(f.trips.length, 1003);
  });

  test('mất phản hồi khi đưa GPX vào thùng rác hoặc khi bỏ dòng', () async {
    for (final after in [1, 2]) {
      SharedPreferences.setMockInitialValues({});
      final server = FakeDrive();
      await server.drive.sync();
      final start = server.calls;
      await server.drive.sync();
      final readCount = server.calls - start;
      server.lose = server.calls + readCount + 1 + after;
      final ride = server.rides.data.single;
      await server.drive.change(
        tripKey(ride.startMs),
        () async => server.rides.data.clear(),
        day: serial(day),
      );
      await server.drive.sync();
      expect(server.files[server.media.keys.single]!['trashed'], true);
      expect(server.trips.length, 1);
      expect(server.days[1][8], isNull);
    }
  });

  test('mất liên kết hay đổi tài khoản không khởi tạo lại', () async {
    await f.drive.sync();
    final before = f.writes;
    f.files.remove('f3');
    await f.drive.sync();
    expect(f.files.length, 4);
    expect(f.drive.lastError, isNotEmpty);
    f.email = 'other@example.invalid';
    await f.drive.sync();
    expect(f.drive.lastError, isNotEmpty);
    expect(f.writes, before);
  });

  test('không chạy lượt mới khi app đã xuống nền', () async {
    f.drive.foreground = false;
    await f.drive.sync();
    expect(f.calls, 0);
  });

  Sleep span(int from, int to) => Sleep(
    id: from,
    start: night.start.add(Duration(minutes: from)),
    end: night.start.add(Duration(minutes: to)),
    offset: night.offset,
    manual: false,
    partial: false,
  );

  test('gộp giấc làm trống Giấc phụ cũ', () async {
    f.sleep.data
      ..clear()
      ..addAll([span(60, 300), span(330, 540)]);
    await f.drive.sync();
    expect(f.days[1][6], isNotNull);
    f.sleep.data
      ..clear()
      ..add(span(60, 540));
    await f.drive.sync();
    expect(f.days[1][6], isNull);
    final plan = (await f.drive.preview())!;
    expect(plan.skipped, 0);
    expect(plan.sleeps, hasLength(1));
    expect(plan.steps, contains(serial(day)));
  });

  group('giấc máy đoán quá dài', () {
    // Dòng do bản cũ ghi, khi chưa có giới hạn.
    final long = span(-600, 600);
    Future<void> writtenByOldVersion() async {
      await f.drive.sync();
      f.sleep.data.clear();
      final cells = sleepCells(Night(long, []));
      for (final (i, col) in sleepFields.indexed) {
        f.days[1][col] = cells[i];
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        markKey,
        jsonEncode({...marks(prefs), 'n${serial(day)}': digest(cells)}),
      );
      f.sleep.data.add(long);
    }

    test('để trống ô Z đã ghi, giữ bước, lần sau không ghi thêm', () async {
      await writtenByOldVersion();
      await f.drive.sync();
      expect(f.drive.lastError, isEmpty);
      expect(sleepFields.every((i) => f.days[1][i] == null), isTrue);
      expect(f.days[1][1], 1234);
      final saved = jsonEncode(f.days);
      await f.drive.sync();
      expect(jsonEncode(f.days), saved);
      expect(f.drive.suggest, isFalse);
    });

    test('giấc hợp lệ cùng ngày thay vào', () async {
      await writtenByOldVersion();
      f.sleep.data.add(span(700, 760));
      await f.drive.sync();
      expect(f.days[1][2], 60);
      expect(f.days[1][6], isNull);
    });

    test('ô đã sửa tay trên bảng giữ nguyên', () async {
      await writtenByOldVersion();
      final cells = sleepCells(Night(night, []));
      for (final (i, col) in sleepFields.indexed) {
        f.days[1][col] = cells[i];
      }
      final saved = jsonEncode(f.days);
      await f.drive.sync();
      expect(jsonEncode(f.days), saved);
    });

    test('dòng của máy khác giữ nguyên và không gợi ý lấy lại', () async {
      await writtenByOldVersion();
      SharedPreferences.setMockInitialValues({});
      final saved = [for (final i in sleepFields) f.days[1][i]];
      f.sleep.data.clear();
      await f.drive.sync();
      expect([for (final i in sleepFields) f.days[1][i]], saved);
      expect(f.drive.suggest, isFalse);
    });

    test('sửa trong Z thì ghi lại', () async {
      await writtenByOldVersion();
      await f.drive.sync();
      await f.drive.change('edit${serial(day)}', () async {
        f.sleep.data
          ..clear()
          ..add(nap);
      });
      await f.drive.sync();
      expect(f.days[1][5], 'bạn đã sửa');
    });
  });

  for (final owned in [true, false]) {
    test('gộp qua nửa đêm chỉ bỏ giấc máy này đã ghi · $owned', () async {
      f.sleep.data
        ..clear()
        ..add(span(0, 110));
      final previous = day.subtract(const Duration(days: 1));
      f.steps.days[previous] = 200;
      await f.drive.sync();
      if (!owned) SharedPreferences.setMockInitialValues({});
      f.sleep.data.clear();
      await f.drive.sync();
      expect(f.days[1][2], isNotNull);
      f.sleep.data.add(night);
      await f.drive.sync();
      expect(f.days[1][1], 200);
      expect(sleepFields.every((i) => f.days[1][i] == null), owned);
      expect(f.days[2][2], isNotNull);
    });
  }

  for (final mode in ['mất mạng', 'đang lưu', 'gửi lại']) {
    test('Chỉ trên máy giữ đêm trên Drive · $mode', () async {
      f.sleep.data.removeLast();
      await f.drive.sync();
      final saved = [for (final i in sleepFields) f.days[1][i]];
      final waiting = Completer<void>(), release = Completer<void>();
      Future<void>? inFlight;
      if (mode == 'đang lưu') {
        f.steps.days[day] = 4242;
        f.beforeBatch = () async {
          f.beforeBatch = null;
          waiting.complete();
          await release.future;
        };
        inFlight = f.drive.sync();
        await waiting.future;
      }
      f.offline = mode == 'mất mạng';
      await f.drive.clearLocal(() async => f.sleep.data.clear());
      release.complete();
      await inFlight;
      await f.drive.sync();
      f.offline = false;
      if (mode == 'gửi lại') {
        f.sleep.data.add(night);
        await f.drive.sync();
      }
      f.sleep.data.add(span(840, 900));
      await f.drive.sync();
      expect(f.drive.lastError, isEmpty);
      expect([for (final i in sleepFields) f.days[1][i]], saved);
      expect(
        marks(await SharedPreferences.getInstance()),
        isNot(contains('n${serial(day)}')),
      );
      await f.drive.change('edit${serial(day)}', () async {
        f.sleep.data
          ..clear()
          ..add(nap);
      });
      await f.drive.sync();
      expect(f.days[1][5], 'bạn đã sửa');
    });
  }

  test('hai chuyến cùng phút, mất phản hồi GPX', () async {
    await f.drive.sync();
    f.rides.data.add(trip(40, second: 21));
    f.steps.days[day] = 4242;
    f.loseUpload = true;
    await f.drive.sync();
    expect(f.drive.lastError, isNotEmpty);
    await f.drive.sync();
    expect(f.drive.lastError, isEmpty);
    expect(f.media, hasLength(2));
    expect(f.trips, hasLength(3));
    expect(f.days[1][1], 4242);
    expect(f.files[f.media.keys.last]!['name'], endsWith('234021.gpx'));
    expect(
      f.queries
          .where((q) => q.contains("value='z-"))
          .every((q) => !q.contains('name =')),
      isTrue,
    );
  });

  test('báo đúng tài khoản và mục Drive bị thay đổi', () async {
    await f.drive.sync();
    final writes = f.writes;
    f.email = 'different@example.invalid';
    await f.drive.sync();
    expect(f.drive.status, contains('khác tài khoản'));
    f.email = account.email!;
    for (final id in ['parent', 'f1', 'f2', 'f3']) {
      final file = f.files[id]!, name = file['name'] as String;
      Future<void> check(String why) async {
        await f.drive.sync();
        expect(f.drive.status, contains(name));
        expect(f.drive.status, contains(why));
        expect(f.writes, writes);
      }

      file['trashed'] = true;
      await check('thùng rác');
      file['trashed'] = false;
      file['name'] = 'changed';
      await check('đổi tên');
      file['name'] = name;
      f.files['other'] = {...file, 'id': 'other'};
      await check('trùng tên');
      f.files.remove('other');
      f.files.remove(id);
      await check('không còn');
      f.files[id] = file;
    }
  });

  test('xuống nền giữ lần lưu cũ và tiếp tục khi quay lại', () async {
    await f.drive.sync();
    final saved = f.drive.status;
    f.steps.days[day] = 4242;
    f.afterRead = () => f.drive.foreground = false;
    await f.drive.sync();
    expect(f.drive.status, saved);
    expect(f.drive.lastError, isEmpty);
    expect(f.days[1][1], isNot(4242));
    f.afterRead = null;
    await f.drive.resume();
    expect(f.days[1][1], 4242);
  });

  for (final tab in [dayTitle, tripTitle]) {
    test('dòng hỏng báo vị trí không lộ ô · $tab', () async {
      await f.drive.sync();
      final rows = tab == dayTitle ? f.days : f.trips;
      rows.addAll([for (var i = 0; i < 9; i++) []]);
      rows.add(['private']);
      await f.drive.sync();
      expect(f.drive.status, 'Dòng 12 ở trang $tab không đọc được.');
      expect((await f.drive.preview())!.skipped, 1);
      expect(f.drive.status, 'Dòng 12 ở trang $tab không đọc được.');
    });
  }

  test('định dạng số khi tạo và thêm dòng theo tiêu đề', () async {
    await f.drive.sync();
    for (final (tab, col, pattern) in [
      (0, 1, '#,##0'),
      (0, 2, '0'),
      (0, 7, '0.00'),
      (0, 9, '0'),
      (1, 2, '0.00'),
      (1, 3, '0'),
    ]) {
      expect(f.formats[(tab, col, 1)], pattern);
    }
    f.capacity.fillRange(0, 2, 2);
    for (final row in f.days) {
      row.insert(0, 'owner');
    }
    f.rides.data.add(trip(49));
    f.steps.days[day.add(const Duration(days: 1))] = 14;
    await f.drive.sync();
    expect(f.formats[(0, 2, 2)], '#,##0');
    expect(f.formats[(0, 8, 2)], '0.00');
    expect(f.formats[(1, 3, 2)], '0');
    expect(f.days[1].first, 'owner');
  });
}
