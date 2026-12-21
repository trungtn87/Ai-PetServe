import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneyflow/device.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final now = DateTime.utc(2040, 1, 1, 1);
  late MoneyStore store;
  late String book;
  late Map<int, Map> pending;
  late int writes;
  late bool exact, revoked;
  Future<void> scan() => updateDeviceSurfaces(store, instant: now);
  List<String> dates() =>
      [for (final row in pending.values) row['scheduledDateTime'] as String]
        ..sort();

  setUp(() async {
    store = MoneyStore.memory();
    addTearDown(store.close);
    await store.addBook('Sổ mẫu');
    book = (await store.books()).single['id'] as String;
    await store.setSetting('notifications', 'yes');
    pending = {};
    writes = 0;
    exact = true;
    revoked = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'initialize':
          return true;
        case 'canScheduleExactNotifications':
          return exact;
        case 'pendingNotificationRequests':
          return pending.values.toList();
        case 'zonedSchedule':
          final row = call.arguments as Map;
          if (revoked &&
              row['platformSpecifics']['scheduleMode'] ==
                  'exactAllowWhileIdle') {
            throw PlatformException(code: 'exact_alarms_not_permitted');
          }
          pending[row['id'] as int] = row;
          writes++;
        case 'cancel':
          pending.remove(call.arguments['id']);
        case 'cancelAllPendingNotifications':
          pending.clear();
        default:
          fail('Unexpected call: ${call.method}');
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  });

  Future<String> monthly({
    String? reminder,
    int? noticeDays,
    bool enabled = true,
    String? id,
  }) => store.saveItem('recurring', book, {
    'name': 'Mẫu A',
    'start': '2040-02-20',
    'frequency': 'month',
    'enabled': enabled,
    'notice_days': ?noticeDays,
    'reminder': ?reminder,
  }, id: id);

  test(
    'legacy monthly rule, local time, privacy, idempotence and cancellation',
    () async {
      await monthly(noticeDays: 1);
      await scan();
      await scan();
      expect(writes, 2);
      expect(dates(), ['2040-02-19T09:00:00', '2040-02-20T09:00:00']);
      for (final row in pending.values) {
        expect(row['timeZoneName'], 'Asia/Ho_Chi_Minh');
        expect(row['body'], isNot(contains('Mẫu A')));
        expect(row['platformSpecifics']['channelName'], 'Nhắc lịch tài chính');
        expect(row['platformSpecifics']['scheduleMode'], 'exactAllowWhileIdle');
      }
      await store.setSetting('notify_show', 'yes');
      await scan();
      expect(pending, hasLength(2));
      expect(pending.values.first['body'], 'Mẫu A · 2040-02-20');
      await store.setSetting('notifications', 'no');
      await scan();
      expect(pending, isEmpty);
    },
  );

  for (final (days, advance) in [
    (null, 1),
    (0, 0),
    (1, 1),
    (2, 1),
    (3, 3),
    (9, 3),
  ]) {
    test('monthly reminder inferred from legacy notice_days=$days', () async {
      await monthly(noticeDays: days);
      await scan();
      expect(dates(), [
        if (advance > 0) '2040-02-${20 - advance}T09:00:00',
        '2040-02-20T09:00:00',
      ]);
    });
  }

  for (final reminder in ['oneDay', 'threeDays', 'sameDay', 'none', null]) {
    test(
      'daily rule with reminder=$reminder never schedules an advance notice',
      () async {
        await store.saveItem('recurring', book, {
          'name': 'Lịch ngày mẫu',
          'start': '2040-01-05',
          'frequency': 'day',
          'reminder': ?reminder,
          'notice_days': 3,
        });
        await scan();
        await scan();
        final expected = [
          if (reminder != 'none')
            for (var i = 0; i < 50; i++)
              '${businessDate(DateTime.utc(2040, 1, 5 + i))}T09:00:00',
        ];
        expect(dates(), expected);
        expect(writes, expected.length);
      },
    );
  }

  test('same day, three days, disabled rule and no reminder', () async {
    final id = await monthly(reminder: 'sameDay', noticeDays: 9);
    await scan();
    expect(dates(), ['2040-02-20T09:00:00']);
    await monthly(id: id, reminder: 'threeDays');
    await scan();
    expect(dates(), ['2040-02-17T09:00:00', '2040-02-20T09:00:00']);
    await monthly(id: id, reminder: 'none');
    await monthly(enabled: false);
    await scan();
    expect(pending, isEmpty);
  });

  test(
    'nearest 50 across manual, debt and recurring, including today before 9',
    () async {
      await store.addAccount(
        book,
        'Mẫu B',
        AccountKind.payable,
        initial: 100,
        initialDate: '2039-12-01',
        details: {'due': '2040-01-31'},
      );
      await store.setSetting('manual_due', '2040-01-02');
      await store.saveItem('recurring', book, {
        'name': 'Mẫu A',
        'start': '2040-01-01',
        'frequency': 'day',
        'reminder': 'sameDay',
      });
      await scan();
      final expected = [
        for (var i = 1; i <= 45; i++) businessDate(DateTime.utc(2040, 1, i)),
        '2040-01-02',
        '2040-01-01',
        '2040-01-16',
        '2040-01-24',
        '2040-02-01',
      ]..sort();
      expect(dates(), [for (final date in expected) '${date}T09:00:00']);
      await scan();
      expect(writes, 50);
    },
  );

  test(
    'fallback without permission, upgrade and revocation during scheduling',
    () async {
      await monthly();
      exact = false;
      await scan();
      void checkMode(String mode) {
        expect(pending, hasLength(2));
        for (final row in pending.values) {
          expect(row['platformSpecifics']['scheduleMode'], mode);
        }
      }

      checkMode('inexactAllowWhileIdle');
      exact = true;
      await scan();
      checkMode('exactAllowWhileIdle');
      revoked = true;
      await store.setSetting('notify_show', 'yes');
      await scan();
      checkMode('inexactAllowWhileIdle');
    },
  );
}
