import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'rides.dart';
import 'sleep.dart';
import 'steps.dart';

typedef MonthValue = ({DateTime month, int days, double? value});

List<MonthValue> months(
  DateTime now,
  Map<DateTime, num> days, {
  bool total = false,
}) {
  return List.generate(12, (i) {
    final month = DateTime(now.year, now.month - 11 + i);
    final values = days.entries
        .where((e) => e.key.year == month.year && e.key.month == month.month)
        .map((e) => e.value)
        .toList();
    final sum = values.fold<double>(0, (a, b) => a + b);
    return (
      month: month,
      days: values.length,
      value: values.isEmpty
          ? null
          : total
          ? sum
          : sum / values.length,
    );
  });
}

class MonthsScreen extends StatelessWidget {
  const MonthsScreen({
    super.key,
    required this.now,
    required this.steps,
    required this.sleep,
    required this.rides,
  });
  final DateTime now;
  final Future<StepsResult> steps;
  final SleepStore sleep;
  final RideStore rides;

  Future<Map<DateTime, num>> _cycling() async {
    final distances = <DateTime, double>{};
    for (final ride in await rides.list()) {
      final d = ride.start;
      final day = DateTime(d.year, d.month, d.day);
      distances[day] = (distances[day] ?? 0) + ride.meters;
    }
    return distances;
  }

  @override
  Widget build(BuildContext context) {
    Widget chart(
      String title,
      Future<Map<DateTime, num>> data,
      String Function(double) format, {
      bool total = false,
      bool stepChart = false,
    }) => Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (stepChart)
              FutureBuilder(
                future: steps,
                builder: (context, snapshot) =>
                    snapshot.data?.sheetAvailable == false
                    ? const Text(
                        'Chỉ hiện số từ điện thoại. Để xem lịch sử trên Google Sheets, cần mạng và đăng nhập Google.',
                      )
                    : const SizedBox.shrink(),
              ),
            const SizedBox(height: 8),
            FutureBuilder(
              future: data,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Text('Chưa đọc được lịch sử.');
                }
                if (!snapshot.hasData) return const LinearProgressIndicator();
                return _Bars(months(now, snapshot.data!, total: total), format);
              },
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('12 tháng')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            chart(
              'Bước chân · trung bình ngày',
              steps.then((data) => data.days),
              (v) => '${formatSteps(v.round())} bước',
              stepChart: true,
            ),
            chart(
              'Giờ ngủ · trung bình đêm',
              sleep.read().then(
                (d) => groupNights(d.sleeps).map(
                  (day, n) => MapEntry(day, n.main.duration.inMilliseconds),
                ),
              ),
              (v) => formatDuration(Duration(milliseconds: v.round())),
            ),
            chart(
              'Đạp xe · tổng quãng đường',
              _cycling(),
              (v) => "${(v / 1000).toStringAsFixed(2).replaceAll('.', ',')} km",
              total: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _Bars extends StatefulWidget {
  const _Bars(this.data, this.format);
  final List<MonthValue> data;
  final String Function(double) format;
  @override
  State<_Bars> createState() => _BarsState();
}

class _BarsState extends State<_Bars> {
  int? selected;
  String label(MonthValue m) {
    final month = '${m.month.month}/${m.month.year}';
    if (m.value == null) return '$month · Chưa có số liệu';
    return '$month · ${widget.format(m.value!)} · có số ${m.days} ngày';
  }

  @override
  Widget build(BuildContext context) {
    final colors = PetServeTokens.of(context);
    final data = widget.data;
    final peak = data.fold<double>(1, (p, m) => max(p, m.value ?? 0));
    final current = selected ?? data.lastIndexWhere((m) => m.value != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(current < 0 ? 'Chưa có số liệu' : label(data[current])),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final (i, m) in data.indexed)
              Expanded(
                child: Semantics(
                  label: label(m),
                  button: true,
                  selected: current == i,
                  child: InkWell(
                    onTap: () => setState(() => selected = i),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 70,
                          child: m.value == null
                              ? null
                              : Align(
                                  alignment: Alignment.bottomCenter,
                                  child: FractionallySizedBox(
                                    widthFactor: 0.62,
                                    heightFactor: max(0.04, m.value! / peak),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: colors.accent.withValues(
                                          alpha: current == i ? 1 : 0.46,
                                        ),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                        const SizedBox(height: 5),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${m.month.month}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: current == i
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
