import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart' show TileProvider;
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'health_chat_widgets.dart';
import 'drive/health_drive.dart';
import 'drive/drive_footer.dart';
import 'months.dart';
import 'ride_map.dart';
import 'ride_screen.dart';
import 'rides.dart';
import 'sleep.dart';
import 'sleep_screen.dart';
import 'steps.dart';

/// Màn Sức khỏe: bước chân, giờ ngủ máy đoán và chuyến đạp Z tự ghi.
class HealthScreen extends StatefulWidget {
  const HealthScreen({
    super.key,
    this.rides = const RideStore(),
    this.steps = const StepsStore(),
    this.sleep = const SleepStore(),
    this.now = DateTime.now,
    this.tiles,
    this.signIn,
    this.drive,
  });

  static const routeName = 'health';

  final VoidCallback? signIn;
  final HealthDrive? drive;

  static Route<void> route([VoidCallback? signIn]) => MaterialPageRoute<void>(
    settings: const RouteSettings(name: routeName),
    builder: (_) => HealthScreen(signIn: signIn),
  );

  final RideStore rides;
  final StepsStore steps;
  final SleepStore sleep;
  final DateTime Function() now;
  final TileProvider? tiles;

  @override
  State<HealthScreen> createState() => _HealthScreenState();
}

class _HealthScreenState extends State<HealthScreen>
    with WidgetsBindingObserver {
  HealthDrive get drive => widget.drive ?? HealthDrive.shared;
  RideStatus? _status;
  List<Ride>? _rides;
  bool _ridesFailed = false;
  bool _busy = false;
  bool _askingShort = false;

  StepsResult? _steps;
  int? _goal;
  int _range = 7;
  bool _askedSteps = false;

  SleepData? _sleep;
  bool _sleepLost = false;
  bool _sleepBusy = false;

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadGoal());
    _refresh();
  }

  @override
  void dispose() {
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
    unawaited(_loadSleep());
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
      result = await drive.readSteps(phone: widget.steps.read());
    } catch (_) {
      result = const StepsResult('error');
    }
    if (mounted) setState(() => _steps = result);
  }

  Future<void> _loadSleep() async {
    SleepData data;
    var lost = false;
    try {
      data = await widget.sleep.read();
      if (mounted) setState(() => _sleep = data);
      if (data.state != 'on') return;
      lost = !await widget.sleep.renew();
    } catch (_) {
      _sleep ??= const SleepData('error');
      lost = true;
    }
    if (mounted) setState(() => _sleepLost = lost);
  }

  Future<void> _sleepRun(Future<void> Function() action) async {
    if (_sleepBusy) return;
    setState(() => _sleepBusy = true);
    try {
      await action();
    } catch (_) {
      _say('Chưa làm được, bạn thử lại nhé.');
    }
    if (!mounted) return;
    setState(() => _sleepBusy = false);
    await _loadSleep();
  }

  Future<void> _enableSleep() => _sleepRun(() async {
    switch (await widget.sleep.enable()) {
      case 'on':
        _say('Đã bật. Sáng mai mở lại để xem giờ ngủ.');
      case 'denied':
        _say(
          'Z cần quyền Hoạt động thể chất để đoán giờ ngủ.',
          settings: 'app',
        );
      case 'error':
        _say('Dịch vụ của Google chưa nhận. Bạn thử lại sau nhé.');
    }
  });

  Future<void> _clearSleep() async {
    final linked = drive.signedIn;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(linked ? 'Xóa cả trên Drive?' : 'Xóa hết giờ ngủ?'),
        content: Text(
          linked
              ? 'Xóa hết giờ ngủ đã ghi và đã sửa trên máy này.'
              : 'Mọi đêm đã ghi và đã sửa đều bị xóa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(linked ? 'Chỉ trên máy' : 'Giữ lại'),
          ),
          TextButton(
            key: const Key('sleep-clear-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(linked ? 'Xóa cả hai' : 'Xóa hết'),
          ),
        ],
      ),
    );
    if (sure == true) {
      await _sleepRun(() => drive.change('all', widget.sleep.clear));
    }
    if (linked && sure == false) {
      await _sleepRun(() => drive.clearLocal(widget.sleep.clear));
    }
  }

  Future<void> _openSleep() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            SleepScreen(drive: drive, store: widget.sleep, now: widget.now),
      ),
    );
    if (mounted) await _loadSleep();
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
            unawaited(drive.sync());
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
      if (keep) unawaited(drive.sync());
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
        builder: (_) => RideScreen(
          drive: drive,
          ride: ride,
          store: widget.rides,
          tiles: widget.tiles,
        ),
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
        TextButton(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => MonthsScreen(
                now: widget.now(),
                steps: drive.readSteps(phone: widget.steps.read()),
                sleep: widget.sleep,
                rides: widget.rides,
              ),
            ),
          ),
          child: const Text('12 tháng'),
        ),
        PopupMenuButton<String>(
          key: const Key('health-menu'),
          onSelected: (value) async {
            if (value == 'goal') return _editGoal();
            if (value == 'sleep-off') return _sleepRun(widget.sleep.disable);
            if (value == 'sleep-clear') return _clearSleep();
            try {
              await MapTiles.clear();
              _say('Đã xóa ảnh bản đồ. Chuyến đạp vẫn còn.');
            } catch (_) {
              _say('Chưa xóa được ảnh bản đồ.');
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'goal',
              child: Text('Mục tiêu bước chân'),
            ),
            if (_sleep?.state == 'on' || _sleep?.state == 'denied')
              const PopupMenuItem(
                value: 'sleep-off',
                child: Text('Tắt ghi giờ ngủ'),
              ),
            if (_sleep?.sleeps.isNotEmpty ?? false)
              const PopupMenuItem(
                value: 'sleep-clear',
                child: Text('Xóa hết giờ ngủ'),
              ),
            const PopupMenuItem(
              value: 'map',
              child: Text('Xóa ảnh bản đồ đã tải'),
            ),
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
          _sleepCard(),
          const SizedBox(height: PetServeSpace.md),
          _rideCard(),
          const SizedBox(height: PetServeSpace.sm),
          ..._rideList(),
          const SizedBox(height: PetServeSpace.md),
          Text(
            'Hỏi Z về bước chân, giờ ngủ hay chuyến đạp ngay trong Chat. Z gửi số tổng cho Gemini, hoặc Claude khi Gemini lỗi, để viết câu trả lời. Tin sức khỏe trong Chat chỉ lưu trên máy.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          DriveFooter(
            drive: drive,
            onRefresh: _refresh,
            signIn: () {
              Navigator.of(context).popUntil((route) => route.isFirst);
              widget.signIn?.call();
            },
          ),
        ],
      ),
    ),
  );

  Widget _card(List<Widget> children, {Key? key, VoidCallback? onTap}) => Card(
    clipBehavior: onTap == null ? null : Clip.antiAlias,
    child: InkWell(
      key: key,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(PetServeSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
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
    switch (steps.action ?? steps.state) {
      case 'activity':
        return ask(
          'Cho Z đếm bước chân trên máy này.',
          'Bật đếm bước',
          _allowSteps,
        );
      case 'blocked':
        return ask(
          'Z chưa có quyền Hoạt động thể chất nên chưa đếm được.',
          'Mở cài đặt',
          () async {
            if (!await widget.steps.openSettings()) {
              _say('Không mở được cài đặt.');
            }
          },
        );
      case 'playServices':
        return ask(
          'Cần cập nhật Google Play services để đếm bước.',
          'Cập nhật',
          () async {
            if (!await widget.steps.install()) {
              _say('Không mở được Play Store.');
            }
          },
        );
      case 'counting':
        return _card([
          _title('Bước chân'),
          const SizedBox(height: PetServeSpace.sm),
          _note('Đang đếm. Đi vài bước rồi mở lại.'),
        ]);
      case 'install':
        return ask(
          'Cần cài hoặc cập nhật Health Connect để xem bước chân.',
          'Mở Play Store',
          () async {
            if (!await widget.steps.install()) {
              _say('Không mở được Play Store.');
            }
          },
        );
      case 'denied' when _askedSteps:
        // Android không hỏi lại sau khi đã từ chối.
        return ask('Z chưa có quyền đọc bước chân. Bật cho PetServe trong Health Connect.', 'Mở Health Connect', () async {
          if (!await widget.steps.openSettings()) {
            _say('Không mở được Health Connect.');
          }
        });
      case 'denied':
        return ask(
          'Cho Z đọc số bước từ Health Connect. $healthPrivacy',
          'Cho phép',
          _allowSteps,
        );
      case 'unsupported':
        return _card([
          _title('Bước chân'),
          _note('Máy này không dùng được Health Connect.'),
        ]);
      case 'foreground':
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
      if (today != null && steps.firstDay)
        _note('Z đếm từ hôm nay nên số có thể thiếu.'),
      if (today != null && goal != null) ...[
        const SizedBox(height: PetServeSpace.sm),
        LinearProgressIndicator(value: min(1, today / goal)),
      ],
      const SizedBox(height: PetServeSpace.md),
      _DayChart(
        days: days,
        values: steps.days,
        top: goal,
        label: (day) => '${formatSteps(steps.days[day]!)} bước',
      ),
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

  Widget _sleepCard() {
    final data = _sleep;
    if (data == null) return _card([_title('Giờ ngủ'), _note('Đang đọc…')]);
    if (data.state != 'on') {
      final text = switch (data.state) {
        'unsupported' => 'Máy này không hỗ trợ đoán giờ ngủ. Cần Android 10 và Google Play services.',
        'error' => 'Chưa đọc được giờ ngủ.',
        'denied' => 'Đang bật nhưng Z không còn quyền Hoạt động thể chất, nên chưa ghi được.',
        _ =>
          'Z đoán giờ ngủ và giờ dậy từ ánh sáng và chuyển động của điện thoại. '
              'Đây là ước đoán, bạn sửa được. $healthPrivacy',
      };
      return _card([
        _title('Giờ ngủ'),
        const SizedBox(height: PetServeSpace.sm),
        _note(text, key: const Key('sleep-note')),
        if (data.state != 'unsupported') ...[
          const SizedBox(height: PetServeSpace.sm),
          OutlinedButton(
            key: const Key('sleep-action'),
            onPressed: _sleepBusy
                ? null
                : () => unawaited(
                    data.state == 'error' ? _loadSleep() : _enableSleep(),
                  ),
            child: Text(switch (data.state) {
              'error' => 'Thử lại',
              'denied' => 'Cho phép',
              _ => 'Bật',
            }),
          ),
        ],
        if (data.sleeps.isNotEmpty)
          TextButton(
            key: const Key('sleep-open'),
            onPressed: () => unawaited(_openSleep()),
            child: const Text('Xem các đêm đã ghi'),
          ),
      ]);
    }
    final nights = groupNights(data.sleeps);
    final days = lastDays(widget.now(), 7);
    final last = nights[days.last];
    final lengths = {
      for (final day in days)
        if (nights[day] case final night?) day: night.main.duration,
    };
    final average = lengths.isEmpty
        ? null
        : lengths.values.reduce((a, b) => a + b) ~/ lengths.length;
    return _card(
      key: const Key('sleep-card'),
      onTap: () => unawaited(_openSleep()),
      [
        Row(
          children: [
            Expanded(child: _title('Giờ ngủ đêm qua')),
            const Icon(Icons.chevron_right_rounded, size: 20),
          ],
        ),
        const SizedBox(height: PetServeSpace.xs),
        if (last == null)
          _note(
            data.sleeps.any((s) => s.wrongGuess && s.day == days.last)
                ? 'Máy đoán đêm qua có vẻ sai. Chạm để sửa.'
                : 'Chưa có số liệu đêm qua.',
            key: const Key('sleep-last'),
          )
        else ...[
          _big(
            formatDuration(last.main.duration),
            key: const Key('sleep-last'),
          ),
          _note(sleepNote(last.main)),
        ],
        const SizedBox(height: PetServeSpace.md),
        _DayChart(
          days: days,
          values: lengths.map((day, value) => MapEntry(day, value.inMinutes)),
          label: (day) => formatDuration(lengths[day]!),
        ),
        if (average != null) ...[
          const SizedBox(height: PetServeSpace.sm),
          _note(
            'Trung bình ${formatDuration(average)} · ${lengths.length} đêm có số liệu',
            key: const Key('sleep-average'),
          ),
        ],
        if (_sleepLost) ...[
          const SizedBox(height: PetServeSpace.sm),
          _note(
            'Chưa nối được dịch vụ của Google, đêm nay có thể không ghi.',
            key: const Key('sleep-lost'),
          ),
          OutlinedButton(
            key: const Key('sleep-action'),
            onPressed: () => unawaited(_loadSleep()),
            child: const Text('Thử lại'),
          ),
        ],
      ],
    );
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
      onPressed: _busy
          ? null
          : () => unawaited(
              _run(() async {
                await widget.rides.finish();
                unawaited(drive.sync());
              }),
            ),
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

/// Cột theo ngày. Ngày không có số liệu chỉ có vạch mờ.
class _DayChart extends StatelessWidget {
  const _DayChart({
    required this.days,
    required this.values,
    required this.label,
    this.top,
  });

  final List<DateTime> days;
  final Map<DateTime, int> values;
  final String Function(DateTime day) label;

  /// Mức cao tối thiểu của cột, ví dụ mục tiêu bước.
  final int? top;

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    final top = days.fold(
      this.top ?? 1,
      (best, day) => max(best, values[day] ?? 0),
    );
    final week = days.length <= 7;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final day in days)
          Expanded(
            child: Semantics(
              container: true,
              label:
                  '${formatDay(day)}: ${values[day] == null ? 'chưa có số liệu' : label(day)}',
              excludeSemantics: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 72,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: max(0.03, (values[day] ?? 0) / top),
                        widthFactor: 0.7,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: values[day] == null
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
