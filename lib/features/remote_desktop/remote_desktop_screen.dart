import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'home_station.dart';
import 'qr_scan_screen.dart';
import 'remote_desktop_store.dart';
import 'screen_control_screen.dart';
import 'station_platform.dart';
import 'station_runtime.dart';
import 'wake_on_lan.dart';
import 'watch_monitor.dart';
import 'watch_widgets.dart';
import 'zdesk_client.dart';
import 'zdesk_protocol.dart';

/// Màn hình "Máy tính": điều khiển máy tính ở nhà, hoặc đặt điện thoại phụ làm Trạm ở nhà.
class RemoteDesktopScreen extends StatefulWidget {
  const RemoteDesktopScreen({super.key, this.store, this.runtime, this.monitor});

  final RemoteDesktopStore? store;
  final StationRuntime? runtime;
  final WatchMonitor? monitor;

  @override
  State<RemoteDesktopScreen> createState() => _RemoteDesktopScreenState();
}

class _RemoteDesktopScreenState extends State<RemoteDesktopScreen> {
  late final RemoteDesktopStore _store = widget.store ?? StationRuntime.instance.store;
  late final StationRuntime _runtime = widget.runtime ?? StationRuntime.instance;
  late final ZDeskClient _client = ZDeskClient(store: _store);
  late final WatchMonitor _monitor = widget.monitor ?? WatchMonitor.instance;
  RemoteDesktopState? _state;
  bool? _deskOnline;
  String? _busy;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final state = await _store.load();
      if (!mounted) return;
      setState(() {
        _state = state;
        _error = null;
      });
      unawaited(_refreshOnline());
      if (state.role == RemoteRole.main && state.station != null) {
        unawaited(_monitor.startIfMain());
      } else {
        _monitor.stop();
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'Không đọc được kho khóa: $e');
    }
  }

  Future<void> _refreshOnline() async {
    final desk = _state?.desk;
    if (desk == null || _state?.role != RemoteRole.main) return;
    final online = await _client.ping(desk);
    if (mounted) setState(() => _deskOnline = online);
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(String label, Future<void> Function() action) async {
    if (_busy != null) return;
    setState(() => _busy = label);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  // ---------- Điện thoại chính ----------

  Future<void> _pair({required bool desk}) async {
    final code = await Navigator.of(context).push<PairingCode>(
      MaterialPageRoute<PairingCode>(
        builder: (_) => QrScanScreen(
          title: desk ? 'Quét mã Z Desk' : 'Quét mã Trạm ở nhà',
          expectKind: desk ? PairingCode.deskKind : PairingCode.stationKind,
        ),
      ),
    );
    if (code == null || !mounted) return;
    await _run('Đang ghép cặp…', () async {
      final result = await _client.pair(code, phoneName: 'Điện thoại chính');
      if (!mounted) return;
      _toast(result.ok ? 'Đã ghép với ${code.name}.' : result.message ?? 'Ghép cặp không được.');
      await _load();
    });
  }

  Future<void> _unpair({required bool desk}) async {
    final ok = await _confirm(
      title: desk ? 'Gỡ ghép máy tính?' : 'Gỡ ghép trạm ở nhà?',
      body: 'Điện thoại sẽ quên khóa của máy này. Muốn dùng lại thì quét mã QR lần nữa.',
      action: 'Gỡ',
    );
    if (!ok) return;
    final state = await _store.load();
    if (desk) {
      state.desk = null;
      state.forgetRemoteId();
    } else {
      state.station = null;
    }
    await _store.save(state);
    await _load();
  }

  Future<void> _wake() async {
    final state = _state;
    final desk = state?.desk;
    if (state == null || desk == null) return;
    await _run('Đang bật máy…', () async {
      final notes = <String>[];
      var sent = false;
      final station = state.station;
      if (station != null) {
        final result = await _client.wakeViaStation(station, desk);
        if (result.ok) {
          sent = true;
        } else {
          notes.add('Trạm: ${result.message}');
        }
      }
      final mac = desk.wakeMac;
      if (mac != null) {
        try {
          if (await const UdpWakeSender().send(mac, desk.wakeBroadcast ?? '255.255.255.255') > 0) sent = true;
        } on Object {
          // Ngoài mạng nhà thì gửi thẳng không tới, chỉ trạm mới tới được.
        }
      }
      if (!sent) {
        _toast(notes.isNotEmpty ? notes.first : 'Chưa có trạm ở nhà và chưa biết card mạng của máy tính.');
        return;
      }
      if (mounted) setState(() => _busy = 'Đã gửi lệnh bật, chờ máy lên…');
      for (var i = 0; i < 36 && mounted; i++) {
        if (await _client.ping(desk)) {
          if (mounted) setState(() => _deskOnline = true);
          _toast('${desk.name} đã lên.');
          return;
        }
        await Future<void>.delayed(const Duration(seconds: 5));
      }
      _toast('Đã gửi lệnh bật nhưng sau 3 phút chưa thấy Z Desk. Kiểm tra Wake-on-LAN và Z Desk tự chạy khi mở máy.');
    });
  }

  Future<void> _power(String action, String verb) async {
    final desk = _state?.desk;
    if (desk == null) return;
    final ok = await _confirm(
      title: '$verb ${desk.name}?',
      body: 'Máy sẽ $verb sau khoảng 1 phút. Trong lúc đó bạn bấm "Hủy lệnh" để giữ máy. Việc đang mở trên máy chưa lưu có thể mất.',
      action: verb,
      danger: true,
    );
    if (!ok) return;
    await _run('Đang gửi lệnh…', () async {
      final result = await _client.command(desk, action);
      final text = result.ok
          ? ((result.result as Map?)?['message'] as String? ?? 'Đã gửi lệnh.')
          : result.message ?? 'Lệnh không được.';
      _toast(text);
    });
  }

  Future<void> _cancel() async {
    final desk = _state?.desk;
    if (desk == null) return;
    await _run('Đang hủy…', () async {
      final result = await _client.command(desk, 'power.cancel');
      _toast(result.ok ? 'Đã hủy lệnh tắt máy.' : result.message ?? 'Không hủy được.');
    });
  }

  Future<void> _openRemote() async {
    final desk = _state?.desk;
    if (desk == null) return;
    RemoteCredentials? creds;
    String? failure;
    await _run('Đang mở UltraViewer…', () async {
      final (opened, result) = await _client.openRemote(desk);
      if (opened == null) {
        failure = result.message ?? 'Không lấy được ID.';
        return;
      }
      creds = opened;
      // Nhớ ID (không nhớ mật khẩu) để dùng khi máy còn ở màn hình đăng nhập Windows.
      final state = await _store.load();
      state.rememberRemoteId(opened.provider, opened.id, DateTime.now().millisecondsSinceEpoch);
      await _store.save(state);
      if (mounted) setState(() => _state = state);
    });
    if (!mounted) return;
    final shown = creds;
    if (shown != null) {
      await showDialog<void>(
        context: context,
        builder: (context) => _CredentialsDialog(credentials: shown),
      );
      return;
    }
    final lastId = _state?.lastRemoteId;
    if (lastId == null) {
      _toast(failure ?? 'Không lấy được ID.');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => _LastIdDialog(
        reason: failure ?? 'Không lấy được ID mới.',
        provider: _state?.lastRemoteProvider,
        id: lastId,
        at: _state?.lastRemoteAt,
      ),
    );
  }

  Future<bool> _confirm({required String title, required String body, required String action, bool danger = false}) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Thôi')),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error) : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _setRole(RemoteRole role) async {
    final state = await _store.load();
    if (state.role == role) return;
    state.role = role;
    await _store.save(state);
    if (role == RemoteRole.main) await _runtime.stop();
    await _load();
  }

  // ---------- Giao diện ----------

  @override
  Widget build(BuildContext context) {
    final state = _state;
    return Scaffold(
      appBar: AppBar(title: const Text('Máy tính')),
      body: SafeArea(
        child: state == null
            ? Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: <Widget>[
                  SegmentedButton<RemoteRole>(
                    segments: const <ButtonSegment<RemoteRole>>[
                      ButtonSegment<RemoteRole>(value: RemoteRole.main, label: Text('Điện thoại chính'), icon: Icon(Icons.smartphone_rounded)),
                      ButtonSegment<RemoteRole>(value: RemoteRole.station, label: Text('Trạm ở nhà'), icon: Icon(Icons.router_rounded)),
                    ],
                    selected: <RemoteRole>{state.role},
                    onSelectionChanged: _busy == null ? (s) => unawaited(_setRole(s.first)) : null,
                  ),
                  const SizedBox(height: 16),
                  if (_busy != null) ...<Widget>[
                    LinearProgressIndicator(semanticsLabel: _busy),
                    const SizedBox(height: 8),
                    Text(_busy!, style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 8),
                  ],
                  if (state.role == RemoteRole.main) ..._mainPanel(state) else StationPanel(store: _store, runtime: _runtime),
                ],
              ),
      ),
    );
  }

  List<Widget> _mainPanel(RemoteDesktopState state) {
    final desk = state.desk;
    final station = state.station;
    final idle = _busy == null;
    return <Widget>[
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: desk == null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('Chưa ghép máy tính', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    const Text('Trên máy tính, chạy "zdesk pair" rồi quét mã QR hiện ra.'),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: idle ? () => _pair(desk: true) : null,
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: const Text('Quét mã máy tính'),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(Icons.circle, size: 12, color: _deskOnline == null ? Colors.grey : (_deskOnline! ? Colors.green : Colors.redAccent)),
                        const SizedBox(width: 8),
                        Expanded(child: Text(desk.name, style: Theme.of(context).textTheme.titleMedium)),
                        IconButton(tooltip: 'Kiểm tra lại', onPressed: idle ? _refreshOnline : null, icon: const Icon(Icons.refresh_rounded)),
                        PopupMenuButton<String>(
                          onSelected: (_) => _unpair(desk: true),
                          itemBuilder: (_) => const <PopupMenuEntry<String>>[PopupMenuItem<String>(value: 'unpair', child: Text('Gỡ ghép máy tính'))],
                        ),
                      ],
                    ),
                    Text(
                      _deskOnline == null ? 'Đang kiểm tra…' : (_deskOnline! ? 'Z Desk đang chạy' : 'Máy đang tắt hoặc chưa nối Tailscale'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (state.lastRemoteId != null)
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '${_providerName(state.lastRemoteProvider)} lần trước: ${state.lastRemoteId}'
                              '${state.lastRemoteAt == null ? '' : ' (${formatWhen(state.lastRemoteAt!, DateTime.now().millisecondsSinceEpoch)})'}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Chép ID',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            onPressed: () {
                              unawaited(Clipboard.setData(ClipboardData(text: state.lastRemoteId!)));
                              _toast('Đã chép ID.');
                            },
                          ),
                        ],
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        FilledButton.icon(onPressed: idle ? _wake : null, icon: const Icon(Icons.power_settings_new_rounded), label: const Text('Bật máy')),
                        FilledButton.tonalIcon(onPressed: idle ? _openRemote : null, icon: const Icon(Icons.screen_share_rounded), label: const Text('Mở UltraViewer')),
                        OutlinedButton.icon(onPressed: idle ? () => _power('power.shutdown', 'Tắt') : null, icon: const Icon(Icons.power_off_rounded), label: const Text('Tắt máy')),
                        OutlinedButton.icon(onPressed: idle ? () => _power('power.restart', 'Khởi động lại') : null, icon: const Icon(Icons.restart_alt_rounded), label: const Text('Khởi động lại')),
                        OutlinedButton.icon(onPressed: idle ? () => _power('power.sleep', 'Cho ngủ') : null, icon: const Icon(Icons.bedtime_rounded), label: const Text('Ngủ')),
                        TextButton.icon(onPressed: idle ? _cancel : null, icon: const Icon(Icons.cancel_rounded), label: const Text('Hủy lệnh')),
                      ],
                    ),
                  ],
                ),
        ),
      ),
      const SizedBox(height: 12),
      if (station != null) ...<Widget>[
        WatchStatusCard(
          monitor: _monitor,
          enabled: idle,
          onRefresh: () => unawaited(_monitor.check()),
          onControl: () => unawaited(Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => ScreenControlScreen(
              store: _store,
              station: station,
              label: _monitor.latest.value?.report?.label,
            ),
          ))),
        ),
        const SizedBox(height: 12),
      ],
      Card(
        child: ListTile(
          leading: const Icon(Icons.router_rounded),
          title: Text(station == null ? 'Chưa ghép trạm ở nhà' : 'Trạm: ${station.name}'),
          subtitle: Text(station == null
              ? 'Điện thoại phụ ở nhà gửi lệnh bật máy khi bạn ở ngoài.'
              : 'Bật máy từ xa đi qua trạm này.'),
          trailing: station == null
              ? TextButton(onPressed: idle ? () => _pair(desk: false) : null, child: const Text('Quét mã'))
              : TextButton(onPressed: idle ? () => _unpair(desk: false) : null, child: const Text('Gỡ')),
        ),
      ),
    ];
  }
}

String _providerName(String? provider) => provider == 'rustdesk' ? 'RustDesk' : 'UltraViewer';

/// Khi chưa lấy được ID mới (máy còn ở màn hình đăng nhập, Z Desk chưa chạy…), hiện ID lần trước.
class _LastIdDialog extends StatelessWidget {
  const _LastIdDialog({required this.reason, required this.provider, required this.id, required this.at});

  final String reason;
  final String? provider;
  final String id;
  final int? at;

  @override
  Widget build(BuildContext context) {
    final name = _providerName(provider);
    final when = at == null ? '' : ' (đọc lúc ${formatWhen(at!, DateTime.now().millisecondsSinceEpoch)})';
    return AlertDialog(
      title: Text('Dùng ID $name lần trước'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(reason),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('ID$when'),
            subtitle: SelectableText(id, style: Theme.of(context).textTheme.titleLarge),
            trailing: IconButton(
              tooltip: 'Chép ID',
              icon: const Icon(Icons.copy_rounded),
              onPressed: () {
                unawaited(Clipboard.setData(ClipboardData(text: id)));
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Đã chép ID.')));
              },
            ),
          ),
          Text('Nếu $name chạy cùng Windows, bạn kết nối được cả khi máy còn ở màn hình đăng nhập, '
              'bằng mật khẩu riêng bạn đặt trong $name. Z không lưu mật khẩu.'),
        ],
      ),
      actions: <Widget>[FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Xong'))],
    );
  }
}

/// Hiện ID vừa đọc. RustDesk có thêm mật khẩu mới, chỉ hiện một lần, không lưu.
class _CredentialsDialog extends StatelessWidget {
  const _CredentialsDialog({required this.credentials});

  final RemoteCredentials credentials;

  @override
  Widget build(BuildContext context) {
    final name = credentials.provider == 'rustdesk' ? 'RustDesk' : 'UltraViewer';
    Widget row(String label, String value) => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          subtitle: SelectableText(value, style: Theme.of(context).textTheme.titleLarge),
          trailing: IconButton(
            tooltip: 'Chép $label',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () {
              unawaited(Clipboard.setData(ClipboardData(text: value)));
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('Đã chép $label.')));
            },
          ),
        );
    return AlertDialog(
      title: Text('$name đã mở'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          row('ID', credentials.id),
          if (credentials.password != null) row('Mật khẩu', credentials.password!),
          const SizedBox(height: 8),
          Text(credentials.password != null
              ? 'Z chỉ nhớ ID, không lưu mật khẩu này. Đóng hộp thoại là mất mật khẩu.'
              : 'Z đã nhớ ID này. Kết nối bằng mật khẩu riêng bạn đặt trong $name.'),
        ],
      ),
      actions: <Widget>[FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Xong'))],
    );
  }
}

/// Phần "Trạm ở nhà" cho điện thoại phụ.
class StationPanel extends StatefulWidget {
  const StationPanel({super.key, required this.store, required this.runtime});

  final RemoteDesktopStore store;
  final StationRuntime runtime;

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
    unawaited(_refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
      _clients = state.stationClients;
    });
  }

  Future<void> _toggle(bool on) async {
    try {
      if (on) {
        await widget.runtime.start();
      } else {
        await widget.runtime.stop();
      }
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Không bật được trạm: $e')));
    }
    await _refresh();
  }

  Future<void> _showCode() async {
    final station = widget.runtime.station;
    final address = _address;
    if (station == null || address == null) return;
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
                value: _running,
                onChanged: (v) => unawaited(_toggle(v)),
                title: const Text('Bật trạm'),
                subtitle: Text(_running
                    ? 'Đang nghe lệnh bật máy. Để app mở, đừng vuốt tắt app.'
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
        WatchSetupCard(key: _watchKey, store: widget.store, platform: widget.runtime.watch, screen: widget.runtime.screen),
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
