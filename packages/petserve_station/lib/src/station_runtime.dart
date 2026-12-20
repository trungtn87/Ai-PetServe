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
  StationRuntime._(this._findAddress, this._retryDelay);

  @visibleForTesting
  factory StationRuntime.forTesting(Future<String?> Function() findAddress, {Duration retryDelay = const Duration(seconds: 10)}) =>
      StationRuntime._(findAddress, retryDelay);

  final Future<String?> Function() _findAddress;
  final Duration _retryDelay;
  Timer? _retry;
  Future<HomeStation>? _starting;

  static final StationRuntime instance = StationRuntime._(findTailscaleAddress, const Duration(seconds: 10));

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
    notifyListeners();
    return station;
  }

  Future<void> stop() async {
    try {
      await _starting;
    } on Object {
      // Vẫn phải hủy lần thử lại nếu Owner vừa tắt trạm.
    }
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
