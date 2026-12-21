import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import 'backup.dart';
import 'command.dart';

import 'categories.dart';
import 'dashboard_layout.dart';
import 'debt.dart';
import 'deadlines.dart';
import 'finance.dart';
import 'main.dart';
import 'planning.dart';
import 'store.dart';

List<int> secureBytes(int length) {
  final random = Random.secure();
  return List<int>.generate(length, (_) => random.nextInt(256));
}

Future<SecretKey> deriveKey(String passphrase, List<int> salt) => Pbkdf2(
  macAlgorithm: Hmac.sha256(),
  iterations: 600000,
  bits: 256,
).deriveKey(secretKey: SecretKey(utf8.encode(passphrase)), nonce: salt);

class DeviceHost extends ConsumerStatefulWidget {
  const DeviceHost({
    super.key,
    required this.child,
    required this.onPage,
    required this.onCommand,
  });
  final Widget child;
  final ValueChanged<MoneyCommand> onCommand;
  final ValueChanged<MoneyPage> onPage;
  @override
  ConsumerState<DeviceHost> createState() => _DeviceHostState();
}

class _DeviceHostState extends ConsumerState<DeviceHost>
    with WidgetsBindingObserver {
  static const channel = MethodChannel('petserve/money');

  Future<void> takeCommand() async {
    if (!mounted || !ready || background || error.isNotEmpty) return;
    try {
      final raw = await channel.invokeMethod<String>('take');
      if (raw == null || !mounted || background) return;
      final page = MoneyPage.values.where((p) => p.path == raw).firstOrNull;
      final command = page == null ? MoneyCommand.parse(raw) : null;
      if (page != null || command != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || background) return;
          if (page != null) {
            widget.onPage(page);
          } else {
            widget.onCommand(command!);
          }
        });
        WidgetsBinding.instance.scheduleFrame();
      }
    } on MissingPluginException {
      // Standalone widget tests have no Android host.
    }
  }

  late final MoneyStore store = ref.read(storeProvider);
  bool ready = false, background = false, refreshing = false;
  Timer? refresh;
  StreamSubscription<void>? databaseSubscription;
  String error = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    channel.setMethodCallHandler((call) async {
      if (call.method == 'ready') await takeCommand();
    });
    unawaited(load());
  }

  Future<void> load() async {
    try {
      final storedMode = await store.setting('theme');
      if (!mounted) return;
      final theme = ThemeMode.values
          .where((v) => v.name == storedMode)
          .firstOrNull;
      if (theme != null) ref.read(themeProvider.notifier).select(theme);
      setState(() => ready = true);
      databaseSubscription = store.changes.stream.listen((_) {
        scheduleRefresh();
        unawaited(scheduleBackup());
      });
      unawaited(scheduleBackup());
      scheduleRefresh();
      unawaited(takeCommand());
    } catch (_) {
      if (mounted) {
        setState(() {
          ready = true;
          error = 'Không thể mở dữ liệu trên thiết bị.';
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) background = true;
    if (state == AppLifecycleState.resumed) {
      background = false;
      unawaited(takeCommand());
      scheduleRefresh();
    }
  }

  Future<void> scheduleBackup() async {
    try {
      final enabled = await store.setting('z_auto') != 'off';
      await channel.invokeMethod<void>(enabled ? 'schedule' : 'cancel');
    } on MissingPluginException {
      // No Android scheduler in widget tests.
    } on PlatformException {
      // Re-check the ledger on the next launch.
    }
  }

  void scheduleRefresh() {
    if (background) return;
    refresh?.cancel();
    refresh = Timer(
      const Duration(milliseconds: 550),
      () => unawaited(refreshDevice()),
    );
  }

  Future<void> refreshDevice() async {
    if (refreshing || !mounted) return;
    refreshing = true;
    try {
      await generateDue(store, through: today);
    } catch (_) {
      // Failure in one recurring plan must not suppress existing debt alarms.
    }
    await refreshReminders(store);
    refreshing = false;
  }

  @override
  void dispose() {
    channel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    refresh?.cancel();
    unawaited(databaseSubscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (error.isNotEmpty) return Scaffold(body: Center(child: Text(error)));
    return widget.child;
  }
}

final _notifications = FlutterLocalNotificationsPlugin();
bool _initialized = false;
Future<void> _initializeNotifications() async {
  if (_initialized) return;
  zones.initializeTimeZones();
  await _notifications.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestSoundPermission: false,
        requestBadgePermission: false,
      ),
    ),
  );
  _initialized = true;
}

Future<bool> requestNotificationPermission() async {
  await _initializeNotifications();
  final android = _notifications
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  if (android != null) {
    return await android.requestNotificationsPermission() ?? false;
  }
  final ios = _notifications
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();
  return await ios?.requestPermissions(
        alert: true,
        badge: false,
        sound: true,
      ) ??
      false;
}

// A switch change must run after any foreground scan already scheduling alarms.
final _lastRefresh = Expando<Future<void>>();

Future<void> refreshReminders(MoneyStore store) => _lastRefresh[store] =
    (_lastRefresh[store] ?? Future<void>.value()).then((_) async {
      try {
        await updateDeviceSurfaces(store);
      } catch (_) {
        // The save already committed. Retry on the next refresh or daily scan.
      }
    });

Future<AndroidScheduleMode> _scheduleMode() async {
  final android = _notifications
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  try {
    if (await android?.canScheduleExactNotifications() == true) {
      return AndroidScheduleMode.exactAllowWhileIdle;
    }
  } on PlatformException {
    // A device that cannot confirm exact access can still deliver reminders.
  }
  return AndroidScheduleMode.inexactAllowWhileIdle;
}

Future<void> updateDeviceSurfaces(MoneyStore store, {DateTime? instant}) async {
  if (await store.setting('notifications') != 'yes') {
    await _initializeNotifications();
    await _notifications.cancelAllPendingNotifications();
    return;
  }
  await _initializeNotifications();
  final private = await store.setting('notify_show') != 'yes';
  final hcm = tz.getLocation('Asia/Ho_Chi_Minh');
  final now = tz.TZDateTime.from(instant ?? DateTime.now(), hcm);
  final today = businessDate(now);
  final until = shiftDate(today, 61);
  var mode = await _scheduleMode();
  final scheduled = <int>{};
  final pending = await _notifications.pendingNotificationRequests();
  final records =
      <
        ({DataRowMap row, String due, String target, bool overdue, bool isDebt})
      >[];
  await for (final loan in activeLoans(store, today)) {
    final detail = loan.detail;
    final reminders = loanReminders(
      periods: loan.periods
          .where((period) => period.due.compareTo(until) <= 0)
          .toList(),
      maturity: detail['due'] as String? ?? '',
      today: today,
      interestDays:
          (detail['interest_notices'] as List?)?.cast<int>() ?? [1, 3, 7],
      maturityDays:
          (detail['maturity_notices'] as List?)?.cast<int>() ?? [7, 15, 30],
    );
    for (final reminder in reminders) {
      records.add((
        row: detail,
        due: reminder.due,
        target: reminder.target,
        overdue: reminder.overdue,
        isDebt: true,
      ));
    }
  }
  final manual = await manualDue(store, today);
  if (manual != null) {
    records.add((
      row: {'id': 'd3032b32-7e15-48d6-9786-07c1abcbf838', 'name': 'Trả nợ'},
      due: manual,
      target: manual,
      overdue: false,
      isDebt: true,
    ));
  }
  for (final rule in await store.items('recurring')) {
    if (rule['enabled'] == false) continue;
    final offsets = RecurringNotice.of(rule).offsets;
    if (offsets.isEmpty) continue;
    for (final due in occurrenceDates(rule, today, until)) {
      for (final offset in offsets) {
        if (rule['frequency'] == 'day' && offset != 0) continue;
        records.add((
          row: rule,
          due: due,
          target: shiftDate(due, -offset),
          overdue: false,
          isDebt: false,
        ));
      }
    }
  }
  records.sort((a, b) {
    final target = a.target.compareTo(b.target);
    if (target != 0) return target;
    final due = a.due.compareTo(b.due);
    return due != 0 ? due : rowId(a.row).compareTo(rowId(b.row));
  });
  const genericDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'finance_reminders',
      'Nhắc lịch tài chính',
      visibility: NotificationVisibility.private,
    ),
    iOS: DarwinNotificationDetails(),
  );
  for (final budget in await store.items('budget')) {
    if (budget['monthly'] != true &&
        ((budget['start'] as String).compareTo(today) > 0 ||
            (budget['end'] as String).compareTo(today) < 0)) {
      continue;
    }
    final period = today.substring(0, 7);
    final (spent, _) = await budgetData(store, budget, period);
    final target = budget['target'] as int;
    if (target <= 0 || spent * 5 < target * 4) continue;
    final threshold = spent >= target ? 100 : 80;
    final cycle = budget['monthly'] == true ? period : budget['start'];
    final id = int.parse(
      ids.v5(rowId(budget), 'budget|$cycle').substring(0, 7),
      radix: 16,
    );
    final key = 'budget_notice_$id';
    if ((int.tryParse(await store.setting(key) ?? '') ?? 0) >= threshold) {
      continue;
    }
    await _notifications.show(
      id: id,
      title: 'MoneyFlow',
      body: 'Đã dùng ít nhất $threshold% một ngân sách.',
      notificationDetails: genericDetails,
    );
    await store.writeSetting(key, '$threshold');
  }
  for (final record in records) {
    final target = loanDay(record.target);
    final at = tz.TZDateTime(hcm, target.year, target.month, target.day, 9);
    final fingerprint = ids.v5(
      rowId(record.row),
      '${record.due}|${record.target}|${record.overdue}|${record.isDebt || private}',
    );
    final id = int.parse(fingerprint.substring(0, 7), radix: 16);
    final body = record.overdue
        ? 'Bạn có một khoản đã quá hạn.'
        : record.isDebt || private
        ? 'Bạn có một khoản sắp đến hạn.'
        : '${rowName(record.row)} · ${record.due}';
    if (!at.isAfter(now)) {
      if (record.isDebt &&
          record.overdue &&
          !pending.any((item) => item.id == id) &&
          await store.setting('debt_notice_$id') != 'sent') {
        // Schedulers can deliver past alarms after a device powers on. Use the same ID.
        await _notifications.show(
          id: id,
          title: 'Nhắc lịch MoneyFlow',
          body: body,
          notificationDetails: genericDetails,
        );
        await store.write('INSERT OR IGNORE INTO settings VALUES (?,?)', [
          'debt_notice_$id',
          'sent',
        ]);
      } else if (record.overdue && pending.any((item) => item.id == id)) {
        scheduled.add(id);
      }
      continue;
    }
    if (scheduled.length >= 50 || !scheduled.add(id)) continue;
    // Replace the same Android alarm when access or the displayed name changes.
    if (pending.any(
      (item) => item.id == id && item.payload == mode.name && item.body == body,
    )) {
      continue;
    }
    Future<void> schedule() => _notifications.zonedSchedule(
      id: id,
      title: 'Nhắc lịch MoneyFlow',
      body: body,
      scheduledDate: at,
      androidScheduleMode: mode,
      payload: mode.name,
      notificationDetails: genericDetails,
    );
    try {
      await schedule();
    } on PlatformException catch (error) {
      // Access may have been revoked since the check.
      if (error.code != 'exact_alarms_not_permitted' ||
          mode != AndroidScheduleMode.exactAllowWhileIdle) {
        rethrow;
      }
      mode = AndroidScheduleMode.inexactAllowWhileIdle;
      await schedule();
    }
    if (record.overdue) {
      await store.write('INSERT OR IGNORE INTO settings VALUES (?,?)', [
        'debt_notice_$id',
        'sent',
      ]);
    }
  }
  for (final item in pending.where((item) => !scheduled.contains(item.id))) {
    await _notifications.cancel(id: item.id);
  }
}

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key, this.reminders = false});
  final bool reminders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(storeProvider);
    ref.watch(refreshProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: ReadingPane(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          children: [
            ExpansionTile(
              title: const Text('Kế hoạch và phân tích'),
              children: [
                for (final area in areaNames.entries)
                  ListTile(
                    title: Text(area.value),
                    onTap: () => context.push('/planning/${area.key}'),
                  ),
                ListTile(
                  title: const Text('Phân tích tháng này'),
                  onTap: () => context.push('/summary'),
                ),
              ],
            ),
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const LedgerIcon(Icons.category_outlined),
                title: const Text('Quản lý danh mục'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CategoriesPage(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                leading: const LedgerIcon(Icons.palette_outlined),
                title: const Text('Giao diện'),
                children: [
                  SelectField<ThemeMode>(
                    label: 'Chế độ hiển thị',
                    value: ref.watch(themeProvider),
                    options: const [
                      (ThemeMode.system, 'Theo hệ thống'),
                      (ThemeMode.light, 'Sáng'),
                      (ThemeMode.dark, 'Tối'),
                    ],
                    onChanged: (mode) {
                      if (mode == null) return;
                      ref.read(themeProvider.notifier).select(mode);
                      unawaited(store.setSetting('theme', mode.name));
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.space_dashboard_outlined),
                    title: const Text('Tùy chỉnh tổng quan'),
                    onTap: () => configureDashboard(context, ref),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                initiallyExpanded: reminders,
                leading: const LedgerIcon(Icons.notifications_outlined),
                title: const Text('Nhắc hạn công nợ'),
                children: [
                  _ToggleSetting(
                    store: store,
                    label: 'Nhắc trước hạn và cảnh báo ngân sách',
                    keyName: 'notifications',
                    beforeEnable: () async {
                      final allowed = await requestNotificationPermission();
                      if (!allowed && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Chưa có quyền thông báo. Cho phép trong cài đặt thiết bị để nhận nhắc lịch.',
                            ),
                          ),
                        );
                      }
                      return allowed;
                    },
                  ),
                  FutureBuilder(
                    future: store.setting('manual_due'),
                    builder: (context, snapshot) {
                      final date = snapshot.data;
                      if (date == null ||
                          !validDate(date) ||
                          date.compareTo(today) < 0) {
                        return const SizedBox.shrink();
                      }
                      return ListTile(
                        title: Text('Nhắc trả nợ · $date'),
                        trailing: TextButton(
                          onPressed: () async {
                            if (await confirm(
                              context,
                              'Hủy nhắc trả nợ?',
                              'Chỉ bỏ lời nhắc thủ công ngày $date.',
                            )) {
                              await store.setSetting('manual_due', '');
                            }
                          },
                          child: const Text('Hủy nhắc'),
                        ),
                      );
                    },
                  ),
                  _ToggleSetting(
                    store: store,
                    label: 'Hiện chi tiết trong thông báo',
                    keyName: 'notify_show',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToggleSetting extends StatelessWidget {
  const _ToggleSetting({
    required this.store,
    required this.label,
    required this.keyName,
    this.beforeEnable,
  });
  final MoneyStore store;
  final String label, keyName;
  final Future<bool> Function()? beforeEnable;
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: store.setting(keyName),
    builder: (context, snap) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      value: snap.data == 'yes',
      onChanged: (value) async {
        if (!value || beforeEnable == null || await beforeEnable!()) {
          await store.setSetting(keyName, value ? 'yes' : 'no');
          await refreshReminders(store);
        }
      },
    ),
  );
}
