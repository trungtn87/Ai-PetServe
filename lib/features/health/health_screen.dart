import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart' show TileProvider;
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'ride_map.dart';
import 'ride_screen.dart';
import 'rides.dart';
import 'steps.dart';

/// Màn Sức khỏe: bước chân từ Health Connect và chuyến đạp Z tự ghi.
class HealthScreen extends StatefulWidget {
  const HealthScreen({
    super.key,
    this.rides = const RideStore(),
    this.steps = const StepsStore(),
    this.now = DateTime.now,
    this.tiles,
  });

  static const routeName = 'health';
  static int _open = 0;
  static bool get isOpen => _open > 0;

  static Route<void> route() => MaterialPageRoute<void>(
    settings: const RouteSettings(name: routeName),
    builder: (_) => const HealthScreen(),
  );

  final RideStore rides;
  final StepsStore steps;
  final DateTime Function() now;
  final TileProvider? tiles;

  @override
  State<HealthScreen> createState() => _HealthScreenState();
}

class _HealthScreenState extends State<HealthScreen>
    with WidgetsBindingObserver {
  RideStatus? _status;
  List<Ride>? _rides;
  bool _ridesFailed = false;
  bool _busy = false;
  bool _askingShort = false;

  StepsResult? _steps;
  int? _goal;
  int _range = 7;
  bool _askedSteps = false;

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    HealthScreen._open++;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadGoal());
    _refresh();
  }

  @override
  void dispose() {
    HealthScreen._open--;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _refresh() {
    unawaited(_loadRides());
    unawaited(_loadSteps());
  }

  Future<void> _loadGoal() async {
    try {
      final goal = await widget.steps.goal();
      if (mounted) setState(() => _goal = goal);
    } catch (_) {
      // Không đọc được mục tiêu thì màn vẫn hiện số bước.
    }
  }

  Future<void> _loadSteps() async {
    StepsResult result;
    try {
      result = await widget.steps.read();
    } catch (_) {
      result = const StepsResult('error');
    }
    if (mounted) setState(() => _steps = result);
  }

  Future<void> _loadRides() async {
    try {
      final (status, rides) = await (
        widget.rides.status(),
        widget.rides.list(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _status = status;
        _rides = rides;
        _ridesFailed = false;
      });
      _follow(status);
    } catch (_) {
      if (mounted) setState(() => _ridesFailed = true);
    }
  }

  /// Đang ghi thì cập nhật mỗi giây. Kết thúc từ thông báo thì tải lại danh sách.
  void _follow(RideStatus status) {
    if (status.state == 'recording') {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) async {
        try {
          final next = await widget.rides.status();
          if (!mounted || _timer == null) return;
          if (next.state == 'recording') {
            setState(() => _status = next);
          } else {
            await _loadRides();
          }
        } catch (_) {
          // Lần sau thử lại.
        }
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }
    final short = status.short;
    if (short != null && !_askingShort) unawaited(_askShort(short));
  }

  Future<void> _askShort(Ride ride) async {
    _askingShort = true;
    final keep = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text('Chuyến này mới ${formatDistance(ride.meters)}'),
        content: const Text('Bạn muốn lưu hay bỏ?'),
        actions: [
          TextButton(
            key: const Key('ride-short-drop'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Bỏ'),
          ),
          FilledButton(
            key: const Key('ride-short-keep'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    // Quay lại không chọn thì lần mở sau hỏi tiếp.
    if (keep != null) {
      await _run(
        () => keep ? widget.rides.keep(ride.id) : widget.rides.delete(ride.id),
      );
    }
    _askingShort = false;
  }

  void _say(String text, {String? settings}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          action: settings == null
              ? null
              : SnackBarAction(
                  label: 'Mở cài đặt',
                  onPressed: () =>
                      unawaited(widget.rides.openSettings(settings)),
                ),
        ),
      );
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      _say('Chưa làm được, bạn thử lại nhé.');
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _loadRides();
  }

  Future<void> _start() => _run(() async {
    switch (await widget.rides.start()) {
      case 'gps':
        _say('GPS đang tắt.', settings: 'gps');
      case 'coarse':
        _say(
          'Z cần vị trí chính xác để đo km. Bật "Dùng vị trí chính xác" cho PetServe.',
          settings: 'app',
        );
      case 'denied':
        _say('Z cần quyền vị trí để ghi chuyến đạp.', settings: 'app');
      case 'recording':
        // Dịch vụ Android cần một nhịp để bắt đầu.
        await Future<void>.delayed(const Duration(milliseconds: 400));
        if ((await widget.rides.status()).state != 'recording') {
          _say('Chưa bật được GPS trên máy này.');
        }
    }
  });

  Future<void> _openRide(Ride ride) async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            RideScreen(ride: ride, store: widget.rides, tiles: widget.tiles),
      ),
    );
    if (deleted == true) await _loadRides();
  }

  Future<void> _editGoal() async {
    final result = await showDialog<({int? value})>(
      context: context,
      builder: (_) => _GoalDialog(goal: _goal),
    );
    if (result == null) return;
    try {
      await widget.steps.saveGoal(result.value);
      if (mounted) setState(() => _goal = result.value);
    } catch (_) {
      _say('Chưa lưu được mục tiêu.');
    }
  }

  Future<void> _allowSteps() async {
    try {
      await widget.steps.request();
    } catch (_) {
      // Đọc lại bên dưới sẽ hiện đúng tình trạng quyền.
    }
    _askedSteps = true;
    await _loadSteps();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Sức khỏe'),
      actions: [
        PopupMenuButton<String>(
          key: const Key('health-menu'),
          onSelected: (value) async {
            if (value == 'goal') return _editGoal();
            try {
              await MapTiles.clear();
              _say('Đã xóa ảnh bản đồ. Chuyến đạp vẫn còn.');
            } catch (_) {
              _say('Chưa xóa được ảnh bản đồ.');
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'goal', child: Text('Mục tiêu bước chân')),
            PopupMenuItem(value: 'map', child: Text('Xóa ảnh bản đồ đã tải')),
          ],
        ),
      ],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(PetServeSpace.lg),
        children: [
          _stepsCard(),
          const SizedBox(height: PetServeSpace.md),
          _rideCard(),
          const SizedBox(height: PetServeSpace.sm),
          ..._rideList(),
        ],
      ),
    ),
  );

  Widget _card(List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(PetServeSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  Text _title(String text) => Text(
    text,
    style: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      color: PetServeTokens.of(context).textSecondary,
    ),
  );

  Text _big(String text, {Key? key}) => Text(
    text,
    key: key,
    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
  );

  Text _note(String text, {Key? key}) => Text(
    text,
    key: key,
    style: TextStyle(color: PetServeTokens.of(context).textSecondary),
  );

  Widget _stepsCard() {
    final steps = _steps;
    if (steps == null) {
      return _card([_title('Bước chân'), _note('Đang đọc…')]);
    }
    Widget ask(String text, String label, Future<void> Function() action) =>
        _card([
          _title('Bước chân'),
          const SizedBox(height: PetServeSpace.sm),
          _note(text),
          const SizedBox(height: PetServeSpace.sm),
          OutlinedButton(
            key: const Key('steps-action'),
            onPressed: () => unawaited(action()),
            child: Text(label),
          ),
        ]);
    switch (steps.state) {
      case 'install':
        return ask(
          'Cần cài hoặc cập nhật Health Connect để xem bước chân.',
          'Mở Play Store',
          () async {
            if (!await widget.steps.install()) _say('Không mở được Play Store.');
          },
        );
      case 'denied' when _askedSteps:
        // Android không hỏi lại sau khi đã từ chối.
        return ask(
          'Z chưa có quyền đọc bước chân. Bật cho PetServe trong Health Connect.',
          'Mở Health Connect',
          () async {
            if (!await widget.steps.openSettings()) {
              _say('Không mở được Health Connect.');
            }
          },
        );
      case 'denied':
        return ask(
          'Cho Z đọc số bước từ Health Connect. Số liệu chỉ hiện trên máy này.',
          'Cho phép',
          _allowSteps,
        );
      case 'unsupported':
        return _card([
          _title('Bước chân'),
          _note('Máy này không dùng được Health Connect.'),
        ]);
      case 'error':
        return ask('Chưa đọc được bước chân.', 'Thử lại', _loadSteps);
    }
    final days = lastDays(widget.now(), _range);
    final today = steps.days[days.last];
    final goal = _goal;
    return _card([
      _title('Bước chân hôm nay'),
      const SizedBox(height: PetServeSpace.xs),
      if (today == null)
        _note('Chưa có số liệu hôm nay.', key: const Key('steps-today'))
      else
        _big(
          goal == null
              ? formatSteps(today)
              : '${formatSteps(today)} / ${formatSteps(goal)}',
          key: const Key('steps-today'),
        ),
      if (today != null && goal != null) ...[
        const SizedBox(height: PetServeSpace.sm),
        LinearProgressIndicator(value: min(1, today / goal)),
      ],
      const SizedBox(height: PetServeSpace.md),
      _StepsChart(days: days, steps: steps.days, goal: goal),
      const SizedBox(height: PetServeSpace.sm),
      SegmentedButton<int>(
        segments: const [
          ButtonSegment(value: 7, label: Text('7 ngày')),
          ButtonSegment(value: 30, label: Text('30 ngày')),
        ],
        selected: {_range},
        onSelectionChanged: (value) => setState(() => _range = value.first),
      ),
    ]);
  }

  Widget _rideCard() {
    final status = _status;
    if (status == null) {
      return _card([
        _title('Đạp xe'),
        const SizedBox(height: PetServeSpace.sm),
        _note(_ridesFailed ? 'Chưa mở được dữ liệu chuyến đạp.' : 'Đang đọc…'),
        if (_ridesFailed)
          OutlinedButton(
            key: const Key('rides-retry'),
            onPressed: () => unawaited(_loadRides()),
            child: const Text('Thử lại'),
          ),
      ]);
    }
    final finish = FilledButton.icon(
      key: const Key('ride-finish'),
      onPressed: _busy ? null : () => unawaited(_run(widget.rides.finish)),
      icon: const Icon(Icons.stop_rounded),
      label: const Text('Kết thúc'),
    );
    if (status.state == 'recording') {
      return _card([
        _title(status.waiting ? 'Đang chờ GPS' : 'Đang ghi chuyến đạp'),
        const SizedBox(height: PetServeSpace.xs),
        _big(
          '${formatDistance(status.meters)} · ${formatClock(status.duration)}',
          key: const Key('ride-live'),
        ),
        if (status.waiting)
          _note('Ra chỗ thoáng để bắt GPS. Đoạn này chưa tính km.'),
        const SizedBox(height: PetServeSpace.md),
        finish,
      ]);
    }
    if (status.state == 'interrupted') {
      return _card([
        _title('Chuyến đạp bị ngắt'),
        const SizedBox(height: PetServeSpace.xs),
        _big(
          '${formatDistance(status.meters)} · ${formatClock(status.duration)}',
        ),
        _note('Z bị tắt khi đang ghi. Phần đã ghi vẫn còn.'),
        const SizedBox(height: PetServeSpace.md),
        OutlinedButton.icon(
          key: const Key('ride-resume'),
          onPressed: _busy ? null : () => unawaited(_start()),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Ghi tiếp'),
        ),
        const SizedBox(height: PetServeSpace.sm),
        finish,
      ]);
    }
    final now = widget.now();
    final month = [
      for (final ride in _rides ?? const <Ride>[])
        if (ride.start.year == now.year && ride.start.month == now.month) ride,
    ];
    final meters = month.fold(0.0, (sum, ride) => sum + ride.meters);
    final time = month.fold(Duration.zero, (sum, ride) => sum + ride.duration);
    return _card([
      _title('Đạp xe tháng này'),
      const SizedBox(height: PetServeSpace.xs),
      if (month.isEmpty)
        _note('Chưa có chuyến nào.')
      else ...[
        _big(formatDistance(meters), key: const Key('ride-month')),
        _note('${month.length} chuyến · ${formatDuration(time)}'),
      ],
      const SizedBox(height: PetServeSpace.md),
      FilledButton.icon(
        key: const Key('ride-start'),
        onPressed: _busy ? null : () => unawaited(_start()),
        icon: const Icon(Icons.directions_bike_rounded),
        label: const Text('Bắt đầu chuyến đạp'),
      ),
    ]);
  }

  List<Widget> _rideList() => [
    for (final ride in _rides ?? const <Ride>[])
      Card(
        margin: const EdgeInsets.only(bottom: PetServeSpace.sm),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          key: Key('ride-${ride.id}'),
          title: Text(
            '${formatDay(ride.start)} · ${formatDistance(ride.meters)}',
          ),
          subtitle: Text(
            [
              formatTime(ride.start),
              formatDuration(ride.duration),
              if (formatSpeed(ride.meters, ride.duration) case final speed?)
                'TB $speed',
              if (ride.hasGap) 'có đoạn thiếu',
            ].join(' · '),
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => unawaited(_openRide(ride)),
        ),
      ),
  ];
}

class _StepsChart extends StatelessWidget {
  const _StepsChart({required this.days, required this.steps, this.goal});

  final List<DateTime> days;
  final Map<DateTime, int> steps;
  final int? goal;

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    final top = days.fold(goal ?? 1, (best, day) => max(best, steps[day] ?? 0));
    final week = days.length <= 7;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final day in days)
          Expanded(
            child: Semantics(
              container: true,
              label:
                  '${formatDay(day)}: ${steps[day] == null ? 'chưa có số liệu' : '${formatSteps(steps[day]!)} bước'}',
              excludeSemantics: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 72,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: max(0.03, (steps[day] ?? 0) / top),
                        widthFactor: 0.7,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: steps[day] == null
                                ? tokens.border
                                : tokens.accent,
                            borderRadius: BorderRadius.circular(week ? 5 : 2),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (week) ...[
                    const SizedBox(height: 4),
                    Text(
                      weekdays[day.weekday - 1],
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 11,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _GoalDialog extends StatefulWidget {
  const _GoalDialog({this.goal});
  final int? goal;

  @override
  State<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<_GoalDialog> {
  late final _text = TextEditingController(text: widget.goal?.toString() ?? '');
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final raw = _text.text.trim();
    final value = int.tryParse(raw);
    if (raw.isNotEmpty &&
        (value == null || value < 1 || value > StepsStore.maxGoal)) {
      setState(() => _error = 'Nhập từ 1 đến 100.000, hoặc để trống.');
      return;
    }
    Navigator.pop(context, (value: value));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Mục tiêu bước mỗi ngày'),
    content: TextField(
      key: const Key('steps-goal'),
      controller: _text,
      autofocus: true,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        hintText: 'Để trống nếu không cần',
        errorText: _error,
      ),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Thôi'),
      ),
      FilledButton(
        key: const Key('steps-goal-save'),
        onPressed: _save,
        child: const Text('Lưu'),
      ),
    ],
  );
}
