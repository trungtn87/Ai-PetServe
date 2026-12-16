import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'backup.dart';
import 'device.dart';
import 'finance.dart';
import 'main.dart';

// No names, notes, exact amounts, book identifiers or dates cross this boundary.
enum CashTrend {
  deficit('Chi cao hơn thu'),
  balanced('Chi bằng thu'),
  surplus('Chi thấp hơn thu');

  const CashTrend(this.label);
  final String label;
  static CashTrend fromNet(int net) => net < 0
      ? deficit
      : net > 0
      ? surplus
      : balanced;
}

typedef Advice = Future<String> Function(CashTrend trend);
final adviceProvider = Provider<Advice?>((_) => null);

class AdviceButton extends StatefulWidget {
  const AdviceButton({super.key, required this.trend, required this.ask});
  final CashTrend trend;
  final Advice ask;
  @override
  State<AdviceButton> createState() => _AdviceButtonState();
}

class _AdviceButtonState extends State<AdviceButton> {
  bool busy = false;
  String result = '';
  Future<void> request() async {
    final trend = widget.trend;
    final yes = await confirm(
      context,
      'Hỏi Gemini một lần?',
      'Chỉ gửi nhận xét “${trend.label}” để xin gợi ý tiết kiệm. Có thể tính phí theo khóa API của bạn.',
    );
    if (!mounted || !yes || trend != widget.trend) return;
    setState(() => busy = true);
    try {
      final advice = await widget.ask(trend);
      if (mounted) setState(() => result = advice);
    } catch (_) {
      if (mounted) {
        setState(
          () => result = 'Không nhận được gợi ý. Kiểm tra mạng và khóa Gemini.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      OutlinedButton(
        onPressed: busy ? null : request,
        child: Text(busy ? 'Đang hỏi…' : 'Gợi ý từ Gemini'),
      ),
      if (result.isNotEmpty) Text(result),
    ],
  );
}

class MoneySummary extends ConsumerWidget {
  const MoneySummary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(storeProvider);
    final book = ref.watch(activeBookProvider);
    final month = today.substring(0, 7);
    final ask = ref.watch(adviceProvider);
    final hidden = ref.watch(privacyProvider);
    ref.watch(refreshProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Z · Phân tích trên thiết bị')),
      body: FutureBuilder(
        future: store.totals(
          book: book,
          from: monthStart(month),
          until: nextMonth(month),
        ),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Chưa đọc được sổ.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = FinancialSummary(snapshot.data!);
          final net = data.income - data.expense;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('$month · ${book == null ? "Tất cả sổ" : "Sổ đang chọn"}'),
              if (hidden)
                const Text('Số tiền đang ẩn.')
              else ...[
                ListTile(
                  title: const Text('Thu'),
                  trailing: Text(money(data.income)),
                ),
                ListTile(
                  title: const Text('Chi'),
                  trailing: Text(money(data.expense)),
                ),
                ListTile(
                  title: const Text('Chênh lệch'),
                  trailing: Text(money(net)),
                ),
                Text(
                  net < 0
                      ? 'Chi vượt thu. Xem các khoản chi lớn trong báo cáo trước khi điều chỉnh ngân sách.'
                      : net > 0
                      ? 'Thu đang cao hơn chi. Bạn có thể dành một phần cho mục tiêu tiết kiệm.'
                      : 'Thu và chi đang cân bằng.',
                ),
                if (ask != null)
                  AdviceButton(
                    key: ValueKey((book, net)),
                    trend: CashTrend.fromNet(net),
                    ask: ask,
                  ),
              ],
              TextButton(
                onPressed: () => context.go('/reports'),
                child: const Text('Xem báo cáo'),
              ),
              TextButton(
                onPressed: () => context.push('/planning/budget'),
                child: const Text('Ngân sách'),
              ),
            ],
          );
        },
      ),
    );
  }
}

DateTime nextDue(DateTime now, int day) {
  for (var i = 0; i <= 12; i++) {
    final date = DateTime.utc(now.year, now.month + i, day, 9);
    if (date.day == day &&
        date.isAfter(
          DateTime.utc(now.year, now.month, now.day, now.hour, now.minute),
        )) {
      return date;
    }
  }
  throw ArgumentError.value(day);
}

class ReminderPage extends ConsumerStatefulWidget {
  const ReminderPage({super.key, required this.day});
  final int day;
  @override
  ConsumerState<ReminderPage> createState() => _ReminderState();
}

class _ReminderState extends ConsumerState<ReminderPage> {
  late final due = nextDue(
    DateTime.now().toUtc().add(const Duration(hours: 7)),
    widget.day,
  ).toIso8601String().substring(0, 10);
  bool busy = false;
  String message = '';

  Future<void> save() async {
    setState(() => busy = true);
    try {
      final store = ref.read(storeProvider);
      if (!await requestNotificationPermission()) {
        if (mounted) setState(() => message = 'Chưa có quyền thông báo.');
        return;
      }
      if (!mounted) return;
      await store.change(() async {
        await store.writeSetting('manual_due', due);
        await store.writeSetting('notifications', 'yes');
      });
      await updateDeviceSurfaces(store);
      if (mounted) context.pop();
    } catch (_) {
      if (mounted) {
        setState(
          () => message =
              'Chưa xác nhận được lịch. Kiểm tra quyền thông báo và thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Xác nhận nhắc trả nợ')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Nhắc một lần lúc 9 giờ Việt Nam ngày $due. Thao tác này bật nhắc hạn công nợ và thay thế lịch nhắc thủ công trước đó.',
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: const Text('Đặt lời nhắc'),
        ),
        Text(message),
      ],
    ),
  );
}
