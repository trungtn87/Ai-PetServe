import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/alarm_platform.dart';
import '../domain/countdown_tool.dart';
import 'alarm_theme.dart';

String _two(int n) => n.toString().padLeft(2, '0');
String _time(int s) =>
    '${s >= 3600 ? "${s ~/ 3600}:" : ""}${_two(s ~/ 60 % 60)}:${_two(s % 60)}';
String _end(int millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  final day = DateUtils.isSameDay(d, DateTime.now())
      ? ''
      : ' ${d.day}/${d.month}';
  return '${_two(d.hour)}:${_two(d.minute)}$day';
}

class RingPermissions extends StatefulWidget {
  const RingPermissions({super.key, required this.platform});
  final AlarmPlatform platform;
  @override
  State<RingPermissions> createState() => _RingPermissionsState();
}

class _RingPermissionsState extends State<RingPermissions>
    with WidgetsBindingObserver {
  Map<String, bool> flags = {};
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    if (!widget.platform.supported) return;
    try {
      final value = await widget.platform.permissions();
      if (mounted) setState(() => flags = value);
    } on Exception {
      return;
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final e in const {
        'exactAlarm': 'Báo thức chính xác',
        'notification': 'Thông báo',
        'fullScreenIntent': 'Hiện toàn màn hình',
        'dndAlarmAllowed': 'Cho phép báo thức trong Không làm phiền',
      }.entries)
        if (flags[e.key] == false)
          Row(
            children: [
              Expanded(child: Text(e.value)),
              TextButton(
                onPressed: () async {
                  await widget.platform.invoke<void>('requestPermission', {
                    'permission': e.key,
                  });
                  await load();
                },
                child: const Text('Cài đặt'),
              ),
            ],
          ),
    ],
  );
}

// Each engine reads native state only at lifecycle boundaries and on changes.
class _Live extends StatefulWidget {
  const _Live(this.platform, this.builder);
  final AlarmPlatform platform;
  final Widget Function(_LiveState) builder;
  @override
  State<_Live> createState() => _LiveState();
}

class _LiveState extends State<_Live> with WidgetsBindingObserver {
  StreamSubscription<void>? events;
  final watch = Stopwatch();
  Timer? tick;
  Map? data;
  int revision = 0;
  bool loading = true, busy = false;
  String error = '';
  int get rounds => data?['rounds'] ?? 1;
  int get round => data?['round'] ?? 1;
  bool get resting => data?['phase'] == 'rest';
  String get phase => resting ? 'Nghỉ' : 'Lượt $round/$rounds';
  bool get paused => data?['state'] == 'paused';
  bool get ringing => data?['state'] == 'ringing';
  int get seconds {
    final ms =
        data?['remainingMillis'] as int? ??
        (data?['seconds'] as int? ?? 0) * 1000;
    return ((ms - watch.elapsedMilliseconds + 999) ~/ 1000).clamp(
      0,
      0x7fffffff,
    );
  }

  double get progress =>
      seconds /
      ((data?['totalSeconds'] as int?) ?? seconds).clamp(1, 0x7fffffff);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.platform.supported) {
      events = widget.platform.countdownChanges.listen((_) => load());
      load();
    } else {
      loading = false;
    }
  }

  @override
  void dispose() {
    tick?.cancel();
    events?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.platform.supported) load();
  }

  Future<void> load() async {
    final request = ++revision;
    try {
      final value = await widget.platform.invoke<Map>('getCountdown');
      if (!mounted || request != revision) return;
      tick?.cancel();
      data = value;
      watch
        ..stop()
        ..reset();
      if (data != null && !paused && !ringing) {
        watch.start();
        tick = Timer.periodic(const Duration(milliseconds: 250), (timer) {
          if (seconds <= 0) {
            timer.cancel();
            load();
          } else {
            setState(() {});
          }
        });
      }
    } on Exception catch (e) {
      error = e.toString();
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> act(String op, [Map<String, dynamic>? args]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await widget.platform.invoke<Object>(
        '${op}Countdown',
        args ?? {'id': data?['id']},
      );
      if (mounted) await load();
    } on Exception catch (e) {
      error = e.toString();
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => widget.builder(this);
}

class CountdownTile extends StatelessWidget {
  const CountdownTile({super.key, required this.platform});
  final AlarmPlatform platform;
  @override
  Widget build(BuildContext context) => _Live(
    platform,
    (live) => ListTile(
      tileColor: alarmSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      leading: const Icon(Icons.timer_outlined, color: alarmAccent),
      title: const Text('Đếm ngược'),
      subtitle: live.data == null
          ? null
          : Text(live.ringing ? 'Hết giờ' : _time(live.seconds)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(context, CountdownScreen.route(platform)),
    ),
  );
}

class CountdownCard extends StatelessWidget {
  const CountdownCard({super.key, required this.platform, required this.id});
  final AlarmPlatform platform;
  final String id;
  @override
  Widget build(BuildContext context) => _Live(platform, (live) {
    if (live.data?['id'] != id || live.ringing) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (live.rounds > 1) Text(live.phase),
        Text(
          _time(live.seconds),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 26,
            color: alarmAccent,
          ),
        ),
        LinearProgressIndicator(value: live.progress, color: alarmAccent),
        Wrap(
          spacing: 6,
          children: [
            OutlinedButton(
              onPressed: () => live.act(live.paused ? 'resume' : 'pause'),
              child: Text(live.paused ? 'Chạy tiếp' : 'Tạm dừng'),
            ),
            OutlinedButton(
              onPressed: () => live.act('extend'),
              child: const Text('+1 phút'),
            ),
            OutlinedButton(
              onPressed: () => live.act('open'),
              child: const Text('Mở'),
            ),
          ],
        ),
        AlarmFeedback(live.error),
      ],
    );
  });
}

class CountdownScreen extends StatelessWidget {
  const CountdownScreen({super.key, required this.platform, this.now});
  final DateTime Function()? now;
  final AlarmPlatform platform;
  static Route<void> route([AlarmPlatform? platform]) =>
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'countdown'),
        builder: (_) =>
            CountdownScreen(platform: platform ?? AlarmPlatform.instance),
      );
  @override
  Widget build(BuildContext context) => Theme(
    data: alarmTheme(),
    child: Scaffold(
      appBar: AppBar(title: const Text('Đếm ngược')),
      body: SafeArea(
        child: !platform.supported
            ? const Center(child: Text('Đếm ngược chỉ có trên Android.'))
            : _Live(
                platform,
                (live) => live.loading
                    ? const Center(child: CircularProgressIndicator())
                    : LayoutBuilder(
                        builder: (context, box) => SingleChildScrollView(
                          padding: const EdgeInsets.all(20),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: 440,
                                minHeight: (box.maxHeight - 40).clamp(
                                  0,
                                  double.infinity,
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  RingPermissions(platform: platform),
                                  AlarmFeedback(live.error),
                                  if (live.data == null)
                                    _Picker(live, now)
                                  else
                                    _Running(live),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
      ),
    ),
  );
}

class _Running extends StatelessWidget {
  const _Running(this.live);
  final _LiveState live;
  @override
  Widget build(BuildContext context) {
    final data = live.data!;
    final over = live.ringing;
    final end = data['endsAt'];
    final multiple = live.rounds > 1;
    final color = live.resting ? const Color(0xff5bc8af) : alarmAccent;
    final heading = multiple ? 'Xong cả ${live.rounds} lượt' : 'Hết giờ';
    final sub = live.paused
        ? 'Đang tạm dừng'
        : live.resting
        ? 'Sắp vào lượt ${live.round + 1}/${live.rounds}'
        : end is int
        ? 'Hết giờ lúc ${_end(end)}'
        : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (multiple && !over)
          Padding(
            padding: const EdgeInsets.only(bottom: 26),
            child: Text(
              live.phase,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
          ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 290),
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: over ? 1 : live.progress,
                    strokeWidth: 10,
                    backgroundColor: const Color(0xff34373d),
                    color: color,
                  ),
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(
                            child: Text(
                              over ? heading : _time(live.seconds),
                              semanticsLabel: over
                                  ? heading
                                  : 'Còn ${CountdownTool.durationText(live.seconds)}',
                              style: const TextStyle(
                                fontSize: 66,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (!over)
                            FittedBox(
                              child: Text(
                                sub,
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 36),
        if (multiple && !over) ...[
          if (live.rounds > 12)
            LinearProgressIndicator(value: live.round / live.rounds)
          else
            Row(
              children: [
                for (var i = 1; i <= live.rounds; i++)
                  Expanded(
                    child: Container(
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        color: i <= live.round ? alarmAccent : Colors.white24,
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 16),
          if (!live.paused)
            Text(
              'Xong hết lúc ${_end(data["allEndsAt"])}',
              textAlign: TextAlign.center,
            ),
          if (data['chiming'] == true)
            TextButton(
              onPressed: () => live.act('silence'),
              child: const Text('Dừng chuông'),
            ),
        ] else
          Text(
            'Đếm ngược ${CountdownTool.durationText(data["totalSeconds"] ?? live.seconds)}',
            textAlign: TextAlign.center,
          ),
        const SizedBox(height: 54),
        FilledButton(
          onPressed: () => live.act(
            over
                ? 'silence'
                : live.paused
                ? 'resume'
                : 'pause',
          ),
          child: Text(
            over
                ? 'DỪNG CHUÔNG'
                : live.paused
                ? 'CHẠY TIẾP'
                : 'TẠM DỪNG',
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                onPressed: () => live.act('extend'),
                child: Text(over ? 'Thêm 1 phút' : '+1 phút'),
              ),
            ),
            if (!over) ...[
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    foregroundColor: const Color(0xffffb4ab),
                  ),
                  onPressed: () => live.act('cancel'),
                  child: Text(multiple ? 'Hủy hết' : 'Hủy'),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _Picker extends StatefulWidget {
  const _Picker(this.live, this.now);
  final DateTime Function()? now;
  final _LiveState live;
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  int rounds = 1, rest = 0;
  Timer? repeat;
  static const rests = [0, 10, 15, 20, 30, 45, 60, 120, 180, 300, 600];
  int get total => seconds * rounds + rest * (rounds - 1);
  final parts = [0, 5, 0];
  late final wheels = parts
      .map((n) => FixedExtentScrollController(initialItem: n))
      .toList();
  int get seconds => parts[0] * 3600 + parts[1] * 60 + parts[2];
  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt('countdown.last');
    if (mounted && last != null) {
      rounds = prefs.getInt('countdown.rounds') ?? 1;
      rest = prefs.getInt('countdown.rest') ?? 0;
      select(last);
    }
  }

  @override
  void dispose() {
    repeat?.cancel();
    for (final w in wheels) {
      w.dispose();
    }
    super.dispose();
  }

  void select(int n) {
    setState(() {
      parts.setAll(0, [n ~/ 3600, n ~/ 60 % 60, n % 60]);
      for (var i = 0; i < 3; i++) {
        wheels[i].jumpToItem(parts[i]);
      }
    });
  }

  Future<void> start() async {
    final n = seconds;
    final state = widget.live;
    await state.act('start', {
      'seconds': n,
      'rounds': rounds,
      'restSeconds': rest,
    });
    if (state.error.isEmpty) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('countdown.last', n);
      await prefs.setInt('countdown.rounds', rounds);
      await prefs.setInt('countdown.rest', rest);
    }
  }

  Future<void> custom(bool isRest) async {
    var value = isRest ? rest : rounds;
    final result = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isRest ? 'Nghỉ giữa lượt (giây)' : 'Số lượt'),
        content: TextFormField(
          initialValue: '$value',
          keyboardType: TextInputType.number,
          autofocus: true,
          onChanged: (v) => value = int.tryParse(v) ?? -1,
          decoration: InputDecoration(
            helperText: isRest ? '0 hoặc 5–3600 giây' : '1–99 lượt',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, value),
            child: const Text('Đặt'),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    final valid = isRest
        ? result == 0 || result >= 5 && result <= 3600
        : result >= 1 && result <= 99;
    if (!valid) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isRest ? 'Chọn 0 hoặc 5–3600 giây' : 'Chọn 1–99 lượt'),
        ),
      );
      return;
    }
    setState(() {
      if (isRest) {
        rest = result;
      } else {
        rounds = result;
      }
    });
  }

  Widget adjust(bool isRest) {
    void change(int delta) => setState(() {
      if (isRest) {
        rest = delta > 0
            ? rests.firstWhere((v) => v > rest, orElse: () => rest)
            : rests.lastWhere((v) => v < rest, orElse: () => 0);
      } else {
        rounds = (rounds + delta).clamp(1, 99);
      }
    });
    Widget button(int delta) => GestureDetector(
      onLongPressStart: (_) {
        repeat?.cancel();
        repeat = Timer.periodic(
          const Duration(milliseconds: 110),
          (_) => change(delta),
        );
      },
      onLongPressEnd: (_) => repeat?.cancel(),
      onLongPressCancel: () => repeat?.cancel(),
      child: IconButton.filledTonal(
        style: IconButton.styleFrom(
          backgroundColor: const Color(0xff34373d),
          foregroundColor: Colors.white,
        ),
        tooltip: delta > 0 ? 'Tăng' : 'Giảm',
        onPressed: () => change(delta),
        icon: Icon(delta > 0 ? Icons.add : Icons.remove),
      ),
    );
    final label = Text(isRest ? 'Nghỉ giữa lượt' : 'Số lượt');
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(-1),
        Flexible(
          child: TextButton(
            onPressed: () => custom(isRest),
            child: Text(
              isRest
                  ? rest == 0
                        ? 'Không'
                        : CountdownTool.durationText(rest)
                  : '$rounds',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        button(1),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) =>
          box.maxWidth < 305 || MediaQuery.textScalerOf(context).scale(14) > 18
          ? Column(children: [label, controls])
          : Row(
              children: [
                Expanded(child: label),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * .62),
                  child: controls,
                ),
              ],
            ),
    );
  }

  Widget wheel(int index) {
    final count = index == 0 ? 24 : 60;
    return Expanded(
      child: Column(
        children: [
          SizedBox(
            height: 190,
            child: ListWheelScrollView.useDelegate(
              controller: wheels[index],
              itemExtent: 64,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: (n) =>
                  setState(() => parts[index] = n % count),
              childDelegate: ListWheelChildLoopingListDelegate(
                children: [
                  for (var i = 0; i < count; i++)
                    Container(
                      alignment: Alignment.center,
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        color: parts[index] == i ? alarmSurface : null,
                      ),
                      child: FittedBox(
                        child: Text(
                          index == 0 ? '$i' : _two(i),
                          style: TextStyle(
                            fontSize: parts[index] == i ? 44 : 30,
                            fontWeight: parts[index] == i
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: parts[index] == i
                                ? Colors.white
                                : Colors.blueGrey,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Text(
            ['giờ', 'phút', 'giây'][index],
            style: const TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(children: [for (var i = 0; i < 3; i++) wheel(i)]),
      const SizedBox(height: 30),
      for (final row in const [
        [1, 3, 5],
        [10, 15, 30],
      ])
        Row(
          children: [
            for (final n in row)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      foregroundColor: seconds == n * 60
                          ? alarmAccent
                          : Colors.white,
                      backgroundColor: seconds == n * 60
                          ? const Color(0xff3f3406)
                          : alarmSurface,
                      side: BorderSide(
                        color: seconds == n * 60
                            ? alarmAccent
                            : Colors.transparent,
                      ),
                    ),
                    onPressed: () => select(n * 60),
                    child: Text('$n phút', textAlign: TextAlign.center),
                  ),
                ),
              ),
          ],
        ),
      const SizedBox(height: 18),
      Container(
        decoration: BoxDecoration(
          color: alarmSurface,
          borderRadius: BorderRadius.circular(18),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          children: [
            adjust(false),
            if (rounds > 1) ...[const Divider(), adjust(true)],
          ],
        ),
      ),
      const SizedBox(height: 14),
      if (rounds > 1) ...[
        Text(
          '$rounds lượt × ${CountdownTool.durationText(seconds)}${rest == 0 ? "" : ", nghỉ ${CountdownTool.durationText(rest)}"}',
          textAlign: TextAlign.center,
        ),
        Text(
          seconds < 10
              ? 'Mỗi lượt cần ít nhất 10 giây.'
              : 'Tổng ${CountdownTool.durationText(total)}, xong hết lúc ${_end((widget.now?.call() ?? DateTime.now()).millisecondsSinceEpoch + total * 1000)}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70),
        ),
      ] else
        const Text(
          'Hết giờ, chuông reo tới khi bấm Dừng.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70),
        ),
      const SizedBox(height: 54),
      FilledButton(
        onPressed:
            seconds == 0 || (rounds > 1 && seconds < 10) || widget.live.busy
            ? null
            : start,
        child: const Text('BẮT ĐẦU'),
      ),
    ],
  );
}
