import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'app_watch.dart';
import 'home_station.dart';
import 'remote_desktop_store.dart';
import 'screen_control.dart';
import 'station_platform.dart';
import 'station_runtime.dart';
import 'zdesk_protocol.dart';

String _two(int n) => n.toString().padLeft(2, '0');

/// "14:05" nếu cùng ngày, "14:05 13/12" nếu khác ngày.
String formatWhen(int ms, int now) {
  final at = DateTime.fromMillisecondsSinceEpoch(ms);
  final today = DateTime.fromMillisecondsSinceEpoch(now);
  final clock = '${_two(at.hour)}:${_two(at.minute)}';
  final sameDay = at.year == today.year && at.month == today.month && at.day == today.day;
  return sameDay ? clock : '$clock ${_two(at.day)}/${_two(at.month)}';
}

String silentLabel(int minutes) => minutes < 60 ? '$minutes phút' : (minutes < 2880 ? '${minutes ~/ 60} giờ' : '${minutes ~/ 1440} ngày');

/// Các dòng tình trạng app, dùng chung cho trạm và điện thoại chính.
class WatchReportView extends StatelessWidget {
  const WatchReportView({super.key, required this.report, required this.health, required this.now});

  final WatchReport report;
  final WatchHealth health;
  final int now;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final color = switch (health.level) {
      WatchLevel.ok => Colors.green,
      WatchLevel.warn => Colors.redAccent,
      WatchLevel.unknown => Colors.orange,
    };
    final lines = <String>[];
    if (report.usageAccess) {
      if (report.serviceRunning == true) {
        lines.add('Dịch vụ nền của app đang chạy.');
      } else if (report.lastActiveAt != null) {
        lines.add('App chạy lần cuối lúc ${formatWhen(report.lastActiveAt!, now)}.');
      }
    } else {
      lines.add('Chưa có quyền xem app còn chạy (Usage access).');
    }
    if (report.smsAccess) {
      final window = report.smsWindowMinutes ?? 1440;
      final scope = report.smsFromAppOnly ? 'của app' : 'gửi từ trạm';
      lines.add('Tin $scope trong ${silentLabel(window)} qua: ${report.smsCount ?? 0}.');
      if (report.lastSmsAt != null) lines.add('Tin cuối lúc ${formatWhen(report.lastSmsAt!, now)}.');
    } else {
      lines.add('Chưa có quyền đếm tin đã gửi.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(Icons.circle, size: 12, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(health.summary, style: text.bodyMedium)),
          ],
        ),
        const SizedBox(height: 6),
        for (final line in lines) Text(line, style: text.bodySmall),
      ],
    );
  }
}

/// Phần trên trạm: chọn app tự gửi SMS, cấp quyền, xem trước tình trạng.
class WatchSetupCard extends StatefulWidget {
  const WatchSetupCard({super.key, required this.store, required this.platform, this.screen, this.now, this.appName = 'PetServe Z'});

  final RemoteDesktopStore store;

  /// Tên app hiện trong Cài đặt > Trợ năng, để hướng dẫn đúng mục cần bật.
  final String appName;
  final AppWatchPlatform platform;

  /// R2: Trợ năng để điện thoại chính xem và chạm vào app. Không có thì ẩn phần này.
  final ScreenControlPlatform? screen;
  final int Function()? now;

  @override
  State<WatchSetupCard> createState() => WatchSetupCardState();
}

class WatchSetupCardState extends State<WatchSetupCard> {
  RemoteDesktopState? _state;
  WatchReport? _report;
  bool _screenOn = false;

  int _now() => (widget.now ?? () => DateTime.now().millisecondsSinceEpoch)();

  @override
  void initState() {
    super.initState();
    unawaited(refresh());
  }

  Future<void> refresh() async {
    final state = await widget.store.load();
    final report = await buildWatchReport(state, widget.platform, _now());
    var screenOn = false;
    try {
      screenOn = await widget.screen?.isEnabled() ?? false;
    } on Object {
      screenOn = false;
    }
    if (!mounted) return;
    setState(() {
      _state = state;
      _report = report;
      _screenOn = screenOn;
    });
  }

  Future<void> _pickApp() async {
    List<InstalledApp> apps;
    try {
      apps = await widget.platform.installedApps();
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Không đọc được danh sách app: $e')));
      return;
    }
    if (!mounted) return;
    final picked = await showDialog<InstalledApp>(context: context, builder: (_) => _AppPicker(apps: apps));
    if (picked == null) return;
    final state = await widget.store.load();
    state
      ..watchPackage = picked.package
      ..watchLabel = picked.label;
    await widget.store.save(state);
    await refresh();
  }

  Future<void> _setSilent(int minutes) async {
    final state = await widget.store.load();
    state.watchSilentMinutes = minutes;
    await widget.store.save(state);
    await refresh();
  }

  Future<void> _stopWatching() async {
    final state = await widget.store.load();
    state
      ..watchPackage = null
      ..watchLabel = null;
    await widget.store.save(state);
    await refresh();
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final report = _report;
    final text = Theme.of(context).textTheme;
    if (state == null || report == null) return const SizedBox.shrink();
    final silent = watchSilentChoices.contains(state.watchSilentMinutes) ? state.watchSilentMinutes : defaultWatchSilentMinutes;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Theo dõi app tự gửi SMS', style: text.titleMedium),
            const SizedBox(height: 4),
            const Text('Điện thoại chính xem được app còn chạy không và giờ tin cuối đã gửi. Z không đọc nội dung tin hay số nhận.'),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.sms_rounded),
              title: Text(state.watchPackage == null ? 'Chưa chọn app' : state.watchLabel ?? state.watchPackage!),
              subtitle: state.watchPackage == null ? null : Text(state.watchPackage!),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (state.watchPackage != null)
                    IconButton(tooltip: 'Thôi theo dõi', onPressed: _stopWatching, icon: const Icon(Icons.close_rounded)),
                  TextButton(onPressed: _pickApp, child: Text(state.watchPackage == null ? 'Chọn app' : 'Đổi')),
                ],
              ),
            ),
            if (state.watchPackage != null) ...<Widget>[
              Row(
                children: <Widget>[
                  const Expanded(child: Text('Báo khi im lặng quá')),
                  DropdownButton<int>(
                    value: silent,
                    items: <DropdownMenuItem<int>>[
                      for (final m in watchSilentChoices) DropdownMenuItem<int>(value: m, child: Text(silentLabel(m))),
                    ],
                    onChanged: (m) => m == null ? null : unawaited(_setSilent(m)),
                  ),
                ],
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(report.usageAccess ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                    color: report.usageAccess ? Colors.green : Colors.orange),
                title: const Text('Xem app còn chạy'),
                subtitle: const Text('Quyền Usage access, cấp một lần trong Cài đặt.'),
                trailing: report.usageAccess
                    ? null
                    : TextButton(onPressed: () => unawaited(widget.platform.openUsageAccessSettings()), child: const Text('Cấp quyền')),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(report.smsAccess ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                    color: report.smsAccess ? Colors.green : Colors.orange),
                title: const Text('Đếm tin đã gửi'),
                subtitle: const Text('Chỉ đọc giờ gửi, không đọc nội dung hay số.'),
                trailing: report.smsAccess
                    ? null
                    : TextButton(onPressed: () => unawaited(widget.platform.requestSmsAccess()), child: const Text('Cho phép')),
              ),
              if (widget.screen != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_screenOn ? Icons.check_circle_rounded : Icons.touch_app_rounded,
                      color: _screenOn ? Colors.green : Colors.orange),
                  title: const Text('Cho điện thoại chính xem và chạm vào app'),
                  subtitle: Text(_screenOn
                      ? 'Đã bật Trợ năng. Chỉ chạy khi điện thoại chính ra lệnh, chỉ trên app này, không gõ chữ.'
                      : 'Bật Trợ năng cho ${widget.appName} trong Cài đặt. Android 13 trở lên: nếu mục bị mờ, vào Thông tin ứng dụng của ${widget.appName}, '
                          'bấm dấu ba chấm, chọn Cho phép cài đặt bị hạn chế, rồi bật lại. Màn hình trạm không được khóa bằng mã.'),
                  isThreeLine: true,
                  trailing: _screenOn
                      ? null
                      : TextButton(onPressed: () => unawaited(widget.screen!.openSettings()), child: const Text('Bật')),
                ),
              const Divider(),
              WatchReportView(report: report, health: evaluateWatch(report, _now()), now: _now()),
            ],
          ],
        ),
      ),
    );
  }
}

class _AppPicker extends StatefulWidget {
  const _AppPicker({required this.apps});

  final List<InstalledApp> apps;

  @override
  State<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<_AppPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final shown = widget.apps
        .where((a) => q.isEmpty || a.label.toLowerCase().contains(q) || a.package.toLowerCase().contains(q))
        .toList();
    return AlertDialog(
      title: const Text('Chọn app tự gửi SMS'),
      content: SizedBox(
        width: double.maxFinite,
        height: 420,
        child: Column(
          children: <Widget>[
            TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Tìm app'),
              onChanged: (v) => setState(() => _query = v),
            ),
            Expanded(
              child: shown.isEmpty
                  ? const Center(child: Text('Không thấy app nào.'))
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (context, i) => ListTile(
                        title: Text(shown[i].label),
                        subtitle: Text(shown[i].package),
                        onTap: () => Navigator.pop(context, shown[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
      actions: <Widget>[TextButton(onPressed: () => Navigator.pop(context), child: const Text('Thôi'))],
    );
  }
}

/// Phần "Trạm ở nhà" cho điện thoại phụ.
class StationPanel extends StatefulWidget {
  const StationPanel({super.key, required this.store, required this.runtime, this.appName = 'PetServe Z', this.keepAliveHint});

  final RemoteDesktopStore store;
  final StationRuntime runtime;

  /// Tên app hiện trong Cài đặt, dùng trong lời hướng dẫn.
  final String appName;

  /// Câu nhắc dưới công tắc khi trạm đang chạy. Bỏ trống thì nhắc giữ app mở.
  final String? keepAliveHint;

  @override
  State<StationPanel> createState() => _StationPanelState();
}

class _StationPanelState extends State<StationPanel> with WidgetsBindingObserver {
  String? _address;
  bool _batteryOk = false;
  bool _running = false;
  List<StationClient> _clients = <StationClient>[];
  PairingCode? _code;
  Timer? _codeTimer;
  StreamSubscription<StationEvent>? _events;
  final GlobalKey<WatchSetupCardState> _watchKey = GlobalKey<WatchSetupCardState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.runtime.addListener(_refresh);
    unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.runtime.removeListener(_refresh);
    _codeTimer?.cancel();
    unawaited(_events?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refresh());
      unawaited(_watchKey.currentState?.refresh());
    }
  }

  Future<void> _refresh() async {
    final address = await findTailscaleAddress();
    final battery = await widget.runtime.platform.isIgnoringBatteryOptimizations();
    final state = await widget.store.load();
    await _events?.cancel();
    _events = widget.runtime.station?.events.listen((_) {
      if (mounted) setState(() {});
    });
    if (!mounted) return;
    setState(() {
      _address = address;
      _batteryOk = battery;
      _running = widget.runtime.running;
      if (!_running || _code?.host != address) _code = null;
      _clients = state.stationClients;
    });
  }

  Future<void> _toggle(bool on) async {
    try {
      if (on) {
        await widget.runtime.start();
        return; // Runtime báo lại qua _refresh kể cả khi phải chờ VPN.
      }
      await widget.runtime.stop();
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Không bật được trạm: $e')));
    }
    await _refresh();
  }

  Future<void> _showCode() async {
    final station = widget.runtime.station;
    final address = _address;
    if (station == null || address == null) return;
    if (station.host != address) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('IP Tailscale đã đổi. Tắt và bật lại trạm.')));
      return;
    }
    final code = await station.openPairing(host: address, name: 'Trạm ở nhà');
    _codeTimer?.cancel();
    _codeTimer = Timer(pairingWindow, () {
      if (mounted) setState(() => _code = null);
    });
    if (mounted) setState(() => _code = code);
  }

  Future<void> _remove(StationClient client) async {
    final state = await widget.store.load();
    state.stationClients.removeWhere((c) => c.id == client.id);
    await widget.store.save(state);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final recent = widget.runtime.recent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Card(
          child: Column(
            children: <Widget>[
              SwitchListTile(
                value: _running || widget.runtime.waitingForTailscale,
                onChanged: (v) => unawaited(_toggle(v)),
                title: const Text('Bật trạm'),
                subtitle: Text(widget.runtime.waitingForTailscale
                    ? 'Đang chờ Tailscale để nhận lệnh.'
                    : _running
                        ? (widget.keepAliveHint ?? 'Đang nghe lệnh bật máy. Để app mở, đừng vuốt tắt app.')
                        : 'Điện thoại này sẽ gửi lệnh bật máy tính vào mạng nhà.'),
              ),
              ListTile(
                leading: Icon(_address == null ? Icons.warning_amber_rounded : Icons.check_circle_rounded,
                    color: _address == null ? Colors.orange : Colors.green),
                title: Text(_address == null ? 'Chưa thấy Tailscale' : 'Tailscale: $_address'),
                subtitle: _address == null ? const Text('Mở app Tailscale và đăng nhập cùng tài khoản với điện thoại chính.') : null,
              ),
              ListTile(
                leading: Icon(_batteryOk ? Icons.check_circle_rounded : Icons.battery_alert_rounded,
                    color: _batteryOk ? Colors.green : Colors.orange),
                title: Text(_batteryOk ? 'Đã bỏ tiết kiệm pin' : 'Tiết kiệm pin có thể làm trạm ngủ'),
                trailing: _batteryOk
                    ? null
                    : TextButton(
                        onPressed: () async {
                          await widget.runtime.platform.requestIgnoreBatteryOptimizations();
                        },
                        child: const Text('Bỏ'),
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Ghép điện thoại chính', style: text.titleMedium),
                const SizedBox(height: 8),
                if (_code == null) ...<Widget>[
                  const Text('Hiện mã QR rồi quét bằng điện thoại chính, ở màn hình Máy tính, mục Trạm ở nhà.'),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _running && _address != null ? _showCode : null,
                    icon: const Icon(Icons.qr_code_2_rounded),
                    label: const Text('Hiện mã QR'),
                  ),
                ] else ...<Widget>[
                  Center(
                    child: Container(
                      color: Colors.white,
                      padding: const EdgeInsets.all(12),
                      child: QrImageView(data: jsonEncode(_code!.toJson()), size: 240),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('Mã dùng được một lần trong 5 phút.', textAlign: TextAlign.center),
                ],
                if (_clients.isNotEmpty) ...<Widget>[
                  const Divider(height: 24),
                  for (final client in _clients)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.smartphone_rounded),
                      title: Text(client.name),
                      trailing: TextButton(onPressed: () => _remove(client), child: const Text('Gỡ')),
                    ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        WatchSetupCard(
          key: _watchKey,
          store: widget.store,
          platform: widget.runtime.watch,
          screen: widget.runtime.screen,
          appName: widget.appName,
        ),
        if (recent.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: <Widget>[
                for (final event in recent.take(8))
                  ListTile(
                    dense: true,
                    leading: Icon(!event.ok
                        ? Icons.error_outline_rounded
                        : (event.action == 'screen' ? Icons.touch_app_rounded : Icons.power_settings_new_rounded)),
                    title: Text(event.title),
                    subtitle: Text('${event.from} · ${TimeOfDay.fromDateTime(event.at).format(context)}'),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
