import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moneyflow/finance.dart';
import 'package:moneyflow/store.dart';
import 'package:petserve/main.dart' show moneyReminderMain;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  test(
    'headless scan schedules but does not post an automatic occurrence',
    () async {
      final ledger = MoneyStore.memory();
      addTearDown(ledger.close);
      await ledger.addBook('Sổ mẫu');
      final book = (await ledger.books()).single['id'] as String;
      final source = await ledger.addAccount(
        book,
        'Ví mẫu',
        AccountKind.cash,
        initial: 1000,
        initialDate: '2040-01-01',
      );
      await ledger.saveItem('recurring', book, {
        'name': 'Mẫu tự động',
        'start': '2040-01-20',
        'frequency': 'year',
        'automatic': true,
        'operation': 'expense',
        'amount': 100,
        'source': source,
      });
      await ledger.setSetting('notifications', 'yes');
      const notifications = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      const job = MethodChannel('petserve/money-reminder-job');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final scheduled = <String>[];
      final finished = <Object?>[];
      messenger.setMockMethodCallHandler(notifications, (call) async {
        switch (call.method) {
          case 'initialize':
          case 'canScheduleExactNotifications':
            return true;
          case 'pendingNotificationRequests':
            return [];
          case 'zonedSchedule':
            scheduled.add(call.arguments['scheduledDateTime'] as String);
            return null;
          default:
            fail(call.method);
        }
      });
      messenger.setMockMethodCallHandler(job, (call) async {
        expect(call.method, 'done');
        finished.add(call.arguments);
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(job, null);
        messenger.setMockMethodCallHandler(notifications, null);
      });
      Future<int> count() async =>
          (await ledger.rows('SELECT COUNT(*) AS n FROM transactions'))
                  .single['n']
              as int;
      final before = await count();
      await moneyReminderMain(
        ledger: ledger,
        instant: DateTime.utc(2040, 1, 20, 1),
      );
      expect(await count(), before);
      expect(scheduled, ['2040-01-20T09:00:00']);
      expect(finished, [false]);
    },
  );
}
