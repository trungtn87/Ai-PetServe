import 'dart:async';

import 'app_watch.dart';
import 'home_station.dart';
import 'remote_desktop_store.dart';
import 'screen_control.dart';
import 'station_platform.dart';

/// Giữ một máy chủ trạm duy nhất cho cả app, để rời màn hình không làm trạm ngừng.
class StationRuntime {
  StationRuntime._();

  static final StationRuntime instance = StationRuntime._();

  RemoteDesktopStore store = const SecureRemoteDesktopStore();
  StationPlatform platform = const StationPlatform();
  AppWatchPlatform watch = const AndroidAppWatchPlatform();
  ScreenControlPlatform screen = const AndroidScreenControlPlatform();
  HomeStation? _station;
  final List<StationEvent> recent = <StationEvent>[];
  StreamSubscription<StationEvent>? _sub;

  HomeStation? get station => _station;
  bool get running => _station?.running ?? false;

  Future<HomeStation> start() async {
    final existing = _station;
    if (existing != null && existing.running) return existing;
    final station = HomeStation(store: store, watch: watch, screen: screen);
    await station.start();
    _sub = station.events.listen((event) {
      recent.insert(0, event);
      if (recent.length > 20) recent.removeLast();
    });
    _station = station;
    await platform.startKeepAlive();
    return station;
  }

  Future<void> stop() async {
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
