import 'file_transfers.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'notices_screen.dart';
import 'qr_scan_screen.dart';
import 'remote_desktop_store.dart';
import 'screen_control_screen.dart';
import 'transfer_screen.dart';
import 'wake_on_lan.dart';
import 'watch_monitor.dart';
import 'watch_widgets.dart';
import 'desk_assistants.dart';
import 'zdesk_client.dart';
import 'zdesk_protocol.dart';

/// Màn hình "Máy tính": điều khiển máy tính ở nhà qua Z Desk hoặc trạm ở nhà.
/// Trạm ở nhà nay là app riêng Z mini (apps/z_mini), không còn là chế độ của PetServe Z.
class RemoteDesktopScreen extends StatefulWidget {
  const RemoteDesktopScreen({super.key, this.store, this.monitor});

  final RemoteDesktopStore? store;
  final WatchMonitor? monitor;

  @override
  State<RemoteDesktopScreen> createState() => _RemoteDesktopScreenState();
}

class _RemoteDesktopScreenState extends State<RemoteDesktopScreen> {
  late final RemoteDesktopStore _store = widget.store ?? const SecureRemoteDesktopStore();
  late final ZDeskClient _client = ZDeskClient(store: _store);
  late final WatchMonitor _monitor = widget.monitor ?? WatchMonitor.instance;
  RemoteDesktopState? _state;
  DeskDraft _reportDraft = DeskDraft();
  bool? _deskOnline;
  bool _wasStation = false;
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
      if (state.role == RemoteRole.station) {
        // Máy này từng là trạm trong PetServe Z. Trạm nay là app Z mini, nên chuyển về điện thoại chính.
        state.role = RemoteRole.main;
        await _store.save(state);
        _wasStation = true;
      }
      if (widget.store == null) await DeskTransfers.instance.configure(state);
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
    final confirmed = await _confirm(
      title: desk ? 'Ghép với máy tính?' : 'Ghép với trạm ở nhà?',
      body: 'IP Tailscale: ${code.host}\nTên máy: ${code.name}\n\nChỉ ghép nếu tên và IP khớp với máy của bạn.',
      action: 'Ghép cặp',
    );
    if (!confirmed || !mounted) return;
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
      _reportDraft = DeskDraft();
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

  // ---------- Giao diện ----------

  @override
  Widget build(BuildContext context) {
    final state = _state;
    return Scaffold(
      appBar: AppBar(title: const Text('Máy tính')),
      body: SafeArea(
        child: state == null
            ? (_error == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: <Widget>[
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      ..._filesCard(),
                    ],
                  ))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: <Widget>[
                  if (_wasStation) ...<Widget>[
                    const Card(
                      child: ListTile(
                        leading: Icon(Icons.info_outline_rounded),
                        title: Text('Trạm ở nhà đã chuyển sang app Z mini'),
                        subtitle: Text('Điện thoại này từng làm trạm trong PetServe Z. Muốn dùng làm trạm, cài app Z mini rồi ghép lại bằng mã QR của Z mini.'),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_busy != null) ...<Widget>[
                    LinearProgressIndicator(semanticsLabel: _busy),
                    const SizedBox(height: 8),
                    Text(_busy!, style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 8),
                  ],
                  ..._mainPanel(state),
                ],
              ),
      ),
    );
  }

  /// Lối vào Chuyển tệp. Hiện cả khi chưa ghép máy tính, vì danh sách cũ vẫn cần để lưu bản sao hay phát nhạc.
  List<Widget> _filesCard() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return const <Widget>[];
    final transfers = DeskTransfers.instance;
    return <Widget>[
      Card(
        clipBehavior: Clip.antiAlias,
        child: ListenableBuilder(
          listenable: transfers,
          builder: (context, _) {
            final left = transfers.remaining;
            return ListTile(
              key: const Key('desk-files'),
              leading: const Icon(Icons.swap_horiz_rounded),
              title: const Text('Chuyển tệp'),
              subtitle: Text(left > 0 ? 'Còn $left việc' : 'Gửi, nhận tệp và tải nhạc'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TransferScreen()))),
            );
          },
        ),
      ),
      const SizedBox(height: 12),
    ];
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
                        TextButton.icon(
                          onPressed: () => unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NoticesScreen()))),
                          icon: const Icon(Icons.notifications_none_rounded),
                          label: const Text('Thông báo từ PC'),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ),
      const SizedBox(height: 12),
      if (desk != null) Card(child: ListTile(
        leading: const Icon(Icons.assignment_ind_outlined),
        title: const Text('Giao việc cho Z Desk'),
        subtitle: const Text('Trợ lý và báo cáo từ ghi chú'),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Máy tính · Trợ lý')),
            body: SafeArea(child: DeskAssistants(call: assistantCall(_client, desk), draft: _reportDraft)),
          ),
        )),
      )),
      ..._filesCard(),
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
