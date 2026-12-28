import 'dart:async';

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
  String status = 'Chưa lưu', lastError = '';
  String? sheet;
  Future<void> _editing = Future.value();
  Future<void> _tail = Future.value();
  static const _last = 'health.drive.last', _latestRide = 'health.drive.latest';

  Future<T?> run<T>(
    Future<T> Function(Archive) action, {
    bool force = true,
    bool create = true,
  }) {
    final next = _tail.then((_) async {
      if (!foreground) return null;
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
        if (!validId(account.folderId)) throw changed;
        await pin(prefs, ownerKey, owner(account));
        final last = prefs.getInt(_last);
        if (!force &&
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
        sheet = drive.sheet;
        return await action(drive);
      } catch (e) {
        status = lastError = switch (e) {
          HealthProblem p => p.message,
          DriveApiException(statusCode: 401 || 403) ||
          GoogleAuthRequired() => 'Cần đăng nhập lại Google.',
          DriveApiException(statusCode: 404) => changed.message,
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
    _tail = next.then<void>((_) {});
    return next;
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
      await _editing;
      final pending = commands(prefs);
      final done = await rides.list();
      final data = HealthSnapshot(
        await steps.history(),
        (await sleep.read()).sleeps,
        done,
      );
      final backup = Backup(drive, data, pending, rides);
      await backup.save();
      final now = clock().millisecondsSinceEpoch;
      suggest = backup.suggest;
      await prefs.setBool('health.drive.suggest', suggest);
      await prefs.setString(_latestRide, latest(done));
      await prefs.setInt(_last, now);
      status = savedAt(now);
    }, force: force);
  }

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
    final task = _editing.then((_) => _recordChange(command, local, day: day));
    _editing = task.catchError((Object _) {});
    return task;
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
    if (!prefs.containsKey(ownerKey)) {
      try {
        final account = await storage.read();
        if (account.signedIn && validId(account.folderId))
          await pin(prefs, ownerKey, owner(account));
      } on MissingPluginException {
        // Nền tảng không có kho tài khoản vẫn dùng được dữ liệu trên máy.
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

  Future<void> clearLocal(Future<void> Function() local) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('health.localClear', true);
    await local();
    unawaited(sync());
  }
}
