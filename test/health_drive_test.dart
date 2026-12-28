import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/core/storage/google_drive_storage.dart';
import 'package:petserve/features/health/drive/rows.dart';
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
      f.steps.days[day] = 222;
      await f.drive.sync();
      expect(f.days[1].take(2), [222, 'Owner']);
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
}
