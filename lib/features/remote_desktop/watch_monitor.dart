import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_watch.dart';
import 'remote_desktop_store.dart';
import 'zdesk_client.dart';

/// Lần hỏi trạm gần nhất. `report` null khi không hỏi được, lúc đó có `error`.
class WatchSnapshot {
  const WatchSnapshot({required this.at, required this.health, this.report, this.error});

  final int at;
  final WatchReport? report;
  final WatchHealth health;
  final String? error;
}

/// Cách báo cho Owner trên điện thoại chính. Bản Android hiện một thông báo.
abstract interface class WatchNotifier {
  Future<void> notify(String title, String body);
}

class AndroidWatchNotifier implements WatchNotifier {
  const AndroidWatchNotifier();

  static const MethodChannel _channel = MethodChannel('petserve/station');

  @override
  Future<void> notify(String title, String body) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    await _channel.invokeMethod<bool>('notifyWatch', <String, String>{'title': title, 'body': body});
  }
}

/// Điện thoại chính hỏi trạm ở nhà định kỳ (khi app còn chạy) và báo khi app tự gửi SMS
/// im lặng quá lâu, bị dừng, hoặc trạm không trả lời. Mỗi vấn đề chỉ báo một lần.
class WatchMonitor {
  WatchMonitor({
    required this.store,
    this.notifier = const AndroidWatchNotifier(),
    ZDeskClient Function(RemoteDesktopStore store)? client,
    this.interval = const Duration(minutes: 15),
    int Function()? now,
  })  : _client = client ?? ((s) => ZDeskClient(store: s)),
        _now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  static final WatchMonitor instance = WatchMonitor(store: const SecureRemoteDesktopStore());

  /// Trạm không trả lời liền mấy lần thì báo (mặc định 2 lần, khoảng 30 phút).
  static const int unreachableAlertAfter = 2;

  final RemoteDesktopStore store;
  final WatchNotifier notifier;
  final Duration interval;
  final ZDeskClient Function(RemoteDesktopStore store) _client;
  final int Function() _now;

  final ValueNotifier<WatchSnapshot?> latest = ValueNotifier<WatchSnapshot?>(null);
  Timer? _timer;
  String? _alerted;
  int _misses = 0;
  Future<WatchSnapshot?>? _running;

  bool get active => _timer != null;

  /// Gọi khi app mở hoặc sau khi ghép trạm: điện thoại chính đã ghép trạm thì bắt đầu hỏi.
  Future<void> startIfMain() async {
    try {
      final state = await store.load();
      if (state.role != RemoteRole.main || state.station == null) {
        stop();
        return;
      }
    } on Object {
      return;
    }
    _timer ??= Timer.periodic(interval, (_) => unawaited(check()));
    await check();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Hỏi trạm ngay. Hai lần gọi chồng nhau thì dùng chung một lần hỏi.
  Future<WatchSnapshot?> check() => _running ??= _check().whenComplete(() => _running = null);

  Future<WatchSnapshot?> _check() async {
    final RemoteDesktopState state;
    try {
      state = await store.load();
    } on Object {
      return latest.value;
    }
    final station = state.station;
    if (station == null || state.role != RemoteRole.main) {
      latest.value = null;
      return null;
    }
    final client = _client(store);
    try {
      final (report, result) = await client.watchStatus(station);
      final now = _now();
      if (report == null) {
        _misses++;
        final snapshot = WatchSnapshot(
          at: now,
          health: WatchHealth(WatchLevel.unknown, <String>[result.message ?? 'Không hỏi được trạm ở nhà.']),
          error: result.message,
        );
        latest.value = snapshot;
        if (result.code == 'UNREACHABLE' && _misses >= unreachableAlertAfter) {
          await _alert('unreachable', 'Không hỏi được trạm ở nhà',
              'Trạm ${station.name} không trả lời. Điện thoại trạm có thể hết pin, mất mạng hoặc tắt Tailscale.');
        }
        return snapshot;
      }
      _misses = 0;
      final health = evaluateWatch(report, now);
      final snapshot = WatchSnapshot(at: now, report: report, health: health);
      latest.value = snapshot;
      if (health.level == WatchLevel.warn) {
        await _alert('warn:${health.reasons.join('|')}', '${report.label ?? 'App gửi SMS'} cần xem lại', health.summary);
      } else {
        _alerted = null;
      }
      return snapshot;
    } finally {
      client.close();
    }
  }

  Future<void> _alert(String key, String title, String body) async {
    // Lý do "cách đây X giờ" đổi theo giờ, nên chỉ so phần đầu để không báo lặp mỗi lần hỏi.
    final stable = key.replaceAll(RegExp(r'\d+ (phút|giờ|ngày)'), '#');
    if (_alerted == stable) return;
    _alerted = stable;
    try {
      await notifier.notify(title, body);
    } on Object {
      // Không hiện được thông báo thì Owner vẫn thấy trên màn hình Máy tính.
    }
  }
}
