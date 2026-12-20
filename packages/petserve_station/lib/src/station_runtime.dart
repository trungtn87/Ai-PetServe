import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'app_watch.dart';
import 'home_station.dart';
import 'remote_desktop_store.dart';
import 'screen_control.dart';
import 'station_platform.dart';

/// Giữ một máy chủ trạm duy nhất cho cả app, để rời màn hình không làm trạm ngừng.
class StationRuntime extends ChangeNotifier {
  StationRuntime._(this._findAddress, this._retryDelay, this._watchInterval);

  @visibleForTesting
  factory StationRuntime.forTesting(
    Future<String?> Function() findAddress, {
    Duration retryDelay = const Duration(seconds: 10),
    Duration watchInterval = const Duration(seconds: 30),
  }) =>
      StationRuntime._(findAddress, retryDelay, watchInterval);

  final Future<String?> Function() _findAddress;
  final Duration _retryDelay;
  final Duration _watchInterval;
  Timer? _retry;
  Timer? _watch;
  Future<HomeStation>? _starting;
  Future<void>? _checking;
  // Owner đã bật trạm và chưa tắt. Giữ nguyên cả khi đang chuyển sang IP Tailscale mới.
  bool _wanted = false;

  static final StationRuntime instance =
      StationRuntime._(findTailscaleAddress, const Duration(seconds: 10), const Duration(seconds: 30));

  RemoteDesktopStore store = const SecureRemoteDesktopStore();
  StationPlatform platform = const StationPlatform();
  AppWatchPlatform watch = const AndroidAppWatchPlatform();
  ScreenControlPlatform screen = const AndroidScreenControlPlatform();
  HomeStation? _station;
  final List<StationEvent> recent = <StationEvent>[];
  StreamSubscription<StationEvent>? _sub;

  HomeStation? get station => _station;
  bool get running => _station?.running ?? false;
  bool get waitingForTailscale => _retry != null;

  Future<HomeStation> start() => _starting ??= _start().whenComplete(() => _starting = null);

  Future<HomeStation> _start() async {
    final existing = _station;
    if (existing != null && existing.running) return existing;
    final host = await _findAddress();
    if (host == null) {
      // Lúc khởi động Android, dịch vụ Z mini có thể chạy trước VPN.
      if (await platform.wantsAutostart()) {
        _retry?.cancel();
        _retry = Timer(_retryDelay, () async {
          try {
            await start();
          } on Object {
            // Nếu VPN vẫn chưa sẵn sàng, _start đã hẹn lần thử kế tiếp.
          }
        });
      }
      throw StateError('Chưa thấy IP Tailscale. Bật Tailscale rồi thử lại.');
    }
    _retry?.cancel();
    _retry = null;
    final station = HomeStation(store: store, watch: watch, screen: screen);
    await station.start(address: InternetAddress(host));
    try {
      await platform.startKeepAlive();
    } on Object {
      await station.dispose();
      rethrow;
    }
    _sub = station.events.listen((event) {
      recent.insert(0, event);
      if (recent.length > 20) recent.removeLast();
    });
    _station = station;
    _wanted = true;
    _watch ??= Timer.periodic(_watchInterval, (_) => unawaited(checkAddress()));
    notifyListeners();
    return station;
  }

  /// Tailscale có thể nối lại với IP khác khi trạm đang chạy. Cổng cũ khi đó không còn
  /// nhận lệnh, nên đóng cổng cũ và mở lại trên IP mới. Mất IP tạm thời thì giữ cổng cũ.
  @visibleForTesting
  Future<void> checkAddress() => _checking ??= _checkAddress().whenComplete(() => _checking = null);

  Future<void> _checkAddress() async {
    if (!_wanted || _starting != null) return;
    final String? host;
    try {
      host = await _findAddress();
    } on Object {
      return;
    }
    final current = _station;
    if (!_wanted || host == null || (current != null && current.running && current.host == host)) return;
    if (current != null) {
      _station = null;
      await _sub?.cancel();
      _sub = null;
      await current.dispose();
    }
    try {
      await start();
    } on Object {
      // Lần kiểm sau sẽ thử mở lại. Trạm hiện như đang tắt cho tới khi mở được cổng.
      notifyListeners();
    }
  }

  Future<void> stop() async {
    _wanted = false;
    _watch?.cancel();
    _watch = null;
    for (final pending in [_starting, _checking]) {
      try {
        await pending;
      } on Object {
        // Vẫn phải hủy lần thử lại nếu Owner vừa tắt trạm.
      }
    }
    // Một lần bật đang dở có thể vừa hẹn lại việc kiểm IP.
    _wanted = false;
    _watch?.cancel();
    _watch = null;
    _retry?.cancel();
    _retry = null;
    await _sub?.cancel();
    _sub = null;
    final station = _station;
    _station = null;
    await station?.dispose();
    await platform.stopKeepAlive();
  }

  /// Gọi khi app mở: điện thoại đã đặt làm trạm thì tự chạy lại trạm.
  Future<void> resumeIfStation() async {
    try {
      final state = await store.load();
      if (state.role == RemoteRole.station) await start();
    } on Object {
      // Trạm sẽ được bật lại khi Owner mở màn hình Máy tính.
    }
  }
}
