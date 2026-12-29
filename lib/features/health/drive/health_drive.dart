import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/storage/google_drive_storage.dart';
import '../../google_drive/drive_api_client.dart';
import '../../google_drive/google_auth.dart';
import '../rides.dart';
import '../sleep.dart';
import '../steps.dart';
import 'archive.dart';
import 'backup.dart';
import 'grid.dart';
import 'rows.dart';
import 'restore.dart';

/// Chỉ ControlPanel của app chính kích hoạt. Không đăng ký trong engine Z nổi.
class HealthDrive extends ChangeNotifier {
  HealthDrive({
    this.storage = const FlutterGoogleDriveStorage(),
    this.rides = const RideStore(),
    this.steps = const StepsStore(),
    this.sleep = const SleepStore(),
    this.tokens,
    this.httpClient = http.Client.new,
    this.clock = DateTime.now,
  });
  static final shared = HealthDrive();
  final GoogleDriveStorage storage;
  final RideStore rides;
  final SleepStore sleep;
  final StepsStore steps;
  final GoogleTokenSource? tokens;
  final http.Client Function() httpClient;
  final DateTime Function() clock;
  bool signedIn = false, foreground = true, suggest = false, busy = false;
  bool _retryOnResume = false;
  String status = 'Chưa lưu', lastError = '';
  String? sheet;
  final _editing = _Queue(), _network = _Queue();
  static const _last = 'health.drive.last', _latestRide = 'health.drive.latest';

  Future<T?> run<T>(
    Future<T> Function(Archive) action, {
    bool force = true,
    bool create = true,
  }) {
    return _network.run<T?>(() async {
      if (!foreground) {
        if (create) _retryOnResume = true;
        return null;
      }
      Archive? drive;
      try {
        final account = await storage.read();
        signedIn = account.signedIn;
        sheet = null;
        if (!signedIn) {
          suggest = false;
          status = 'Chưa đăng nhập Google';
          return null;
        }
        final prefs = await SharedPreferences.getInstance();
        if (!validId(account.folderId)) throw missingRoot;
        await pin(prefs, ownerKey, owner(account));
        final last = prefs.getInt(_last);
        if (!force &&
            !_retryOnResume &&
            lastError.isEmpty &&
            last != null &&
            commands(prefs).isEmpty &&
            clock().difference(DateTime.fromMillisecondsSinceEpoch(last)) <
                const Duration(hours: 3) &&
            prefs.getString(_latestRide) == latest(await rides.list())) {
          sheet = prefs.getString('health.drive.sheet');
          status = savedAt(last);
          suggest = prefs.getBool('health.drive.suggest') ?? false;
          return null;
        }
        busy = true;
        lastError = '';
        status = create ? 'Đang lưu…' : 'Đang kiểm tra…';
        notifyListeners();
        drive = Archive(
          account,
          prefs,
          storage,
          () => foreground,
          tokens ?? GoogleSignInTokenSource(),
          httpClient(),
        );
        await drive.open(create: create);
        if (!foreground) throw const HealthPaused();
        sheet = drive.sheet;
        final result = await action(drive);
        if (create) _retryOnResume = false;
        return result;
      } catch (e) {
        if (e is HealthPaused || !foreground) {
          _retryOnResume = true;
          lastError = '';
          final prefs = await SharedPreferences.getInstance();
          final last = prefs.getInt(_last);
          status = last == null ? 'Chưa lưu' : savedAt(last);
          sheet = prefs.getString('health.drive.sheet');
          return null;
        }
        status = lastError = switch (e) {
          HealthProblem p => p.message,
          DriveApiException(statusCode: 401 || 403) ||
          GoogleAuthRequired() => 'Cần đăng nhập lại Google.',
          DriveApiException(statusCode: 404) =>
            'Bảng PetServe Z sức khỏe không còn trên Drive.',
          FormatException() => invalid.message,
          _ => 'Chưa lưu được. Kiểm tra mạng và thử lại.',
        };
        return null;
      } finally {
        drive?.client.close();
        busy = false;
        notifyListeners();
      }
    });
  }

  String savedAt(int ms) =>
      'Đã lưu lúc ${formatTime(DateTime.fromMillisecondsSinceEpoch(ms))}';
  String latest(List<Ride> list) => digest(list.firstOrNull?.startMs ?? 0);

  Future<void> resume() async {
    foreground = true;
    try {
      await steps.read();
    } catch (_) {
      /* Vẫn dùng lịch sử đã lưu. */
    }
    await sync(force: false);
  }

  Future<void> sync({bool force = true}) async {
    await run((drive) async {
      final prefs = drive.prefs;
      await _editing.idle;
      final epoch = _sleepEpoch;
      bool current() => epoch == _sleepEpoch;
      final pending = commands(prefs);
      final done = await rides.list();
      final data = HealthSnapshot(
        await steps.history(),
        (await sleep.read()).sleeps,
        done,
      );
      final backup = Backup(drive, data, pending, rides, current);
      await backup.save();
      if (!current()) return;
      final now = clock().millisecondsSinceEpoch;
      suggest = backup.suggest;
      await prefs.setBool('health.drive.suggest', suggest);
      await prefs.setString(_latestRide, latest(done));
      await prefs.setInt(_last, now);
      status = savedAt(now);
    }, force: force);
  }

  String _previous(Archive a) {
    final last = a.prefs.getInt(_last);
    return last == null ? 'Chưa lưu' : savedAt(last);
  }

  Future<RestorePlan?> preview() => run((a) async {
    final plan = await RestorePlan.inspect(a);
    status = plan.firstProblem ?? _previous(a);
    return plan;
  }, create: false);

  Future<bool> restore(RestorePlan plan) async =>
      await run((a) async {
        await _editing.run(() => plan.copy(a));
        suggest = false;
        status = _previous(a);
        return true;
      }, create: false) ??
      false;

  Future<void> openSheet() async {
    final id = sheet;
    if (id == null) return;
    try {
      final account = await storage.read();
      if (!account.signedIn ||
          (await SharedPreferences.getInstance()).getString(ownerKey) !=
              owner(account)) {
        throw changed;
      }
      await const MethodChannel('petserve/rides')
          .invokeMethod<void>('sheet', id);
    } catch (_) {
      status = 'Chưa mở được bảng.';
      notifyListeners();
    }
  }

  Future<void> change(
    String command,
    Future<void> Function() local, {
    int day = 0,
  }) {
    return _editing.run(() => _recordChange(command, local, day: day));
  }

  Future<void> _recordChange(
    String command,
    Future<void> Function() local, {
    int day = 0,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$pendingPrefix$command';
    final value = '$day:${DateTime.now().microsecondsSinceEpoch}';
    final old = prefs.getString(key);
    if (signedIn && !prefs.containsKey(ownerKey)) {
      final account = await storage.read();
      if (account.signedIn && validId(account.folderId)) {
        await pin(prefs, ownerKey, owner(account));
      }
    }
    final linked = prefs.containsKey(ownerKey);
    if (linked && !await prefs.setString(key, value)) throw changed;
    try {
      await local();
    } catch (_) {
      if (linked && prefs.getString(key) == value) {
        if (old == null) {
          await prefs.remove(key);
        } else {
          await prefs.setString(key, old);
        }
      }
      rethrow;
    }
    unawaited(sync());
  }

  int _sleepEpoch = 0;

  Future<void> clearLocal(Future<void> Function() local) =>
      _editing.run(() async {
        final prefs = await SharedPreferences.getInstance();
        _sleepEpoch++;
        final saved = marks(prefs)
          ..removeWhere((key, _) => key.startsWith('n'));
        if (!await prefs.setBool('health.localClear', true) ||
            !await prefs.setString(markKey, jsonEncode(saved))) {
          throw changed;
        }
        // Discard stale offline edits that would give a new nap permission to
        // replace a protected night. Explicit deletion requests remain queued.
        for (final key in commands(
          prefs,
        ).keys.where((k) => k.startsWith('edit'))) {
          await prefs.remove('$pendingPrefix$key');
        }
        await local();
        unawaited(sync());
      });
}

/// Các thay đổi trên máy không phải chờ mạng. Lượt sau vẫn chạy nếu lượt trước lỗi.
class _Queue {
  Future<void>? idle;
  Future<T> run<T>(Future<T> Function() action) async {
    final previous = idle;
    final done = Completer<void>();
    idle = done.future;
    try {
      if (previous != null) await previous;
      return await action();
    } finally {
      if (idle == done.future) idle = null;
      done.complete();
    }
  }
}
