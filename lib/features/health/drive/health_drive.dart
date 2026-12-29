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

/// Chỉ app chính đồng bộ. Z nổi chỉ xem bước từ bảng đã liên kết.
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
  static const _imported = 'health.drive.legacyStepsImported';
  static const _last = 'health.drive.last', _latestRide = 'health.drive.latest';

  Archive _archive(GoogleDriveAccount account, SharedPreferences prefs) =>
      Archive(
        account,
        prefs,
        storage,
        () => foreground,
        tokens ?? GoogleSignInTokenSource(),
        httpClient(),
      );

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
            prefs.getBool(_imported) == true &&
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
        drive = _archive(account, prefs);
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
    await sync(force: false);
  }

  /// Chỉ đọc bảng đã ghim. Không tạo bảng, bật đăng nhập hay tải tệp GPX.
  Future<Map<DateTime, int>?> _sheetSteps() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString('health.drive.sheet');
    if (id == null || !validId(id)) return null;
    final account = await storage.read();
    if (!account.signedIn ||
        !validId(account.folderId) ||
        prefs.getString(ownerKey) != owner(account)) {
      return null;
    }
    final a = _archive(account, prefs);
    try {
      final book = await a.metadata(id);
      final folder = prefs.getString('health.drive.folder');
      if (book['trashed'] != false ||
          book['name'] != 'PetServe Z sức khỏe' ||
          book['mimeType'] != DriveApiClient.sheetMime ||
          book['appProperties']?[Archive.tag] != 'sheet' ||
          !validId(folder) ||
          !(book['parents'] as List).contains(folder)) {
        return null;
      }
      final tab = await a.api.getValues(id, ["'$dayTitle'"]);
      await a.check();
      final rows = Grid(0, 0, const ['Ngày', 'Bước'], tab.single).rows;
      final days = <DateTime, int>{};
      for (final row in rows.values) {
        if (row[1] == null) continue;
        try {
          final d = fromSerial(dayKey(row[0]));
          final date = DateTime(d.year, d.month, d.day);
          final n = integer(row[1], 0, 1000000);
          if (n > (days[date] ?? -1)) days[date] = n;
        } on FormatException {
          // Một ô hỏng không được che ngày khác hay số trên điện thoại.
        }
      }
      return days;
    } finally {
      a.client.close();
    }
  }

  Future<StepsResult> readSteps({Future<StepsResult>? phone}) async {
    final remote = _sheetSteps()
        .timeout(const Duration(seconds: 4))
        .catchError((Object _) => null);
    final data = await (phone ?? steps.read()).catchError(
      (Object _) => const StepsResult('error'),
    );
    final days = await remote;
    if (days == null) return data;
    data.mergeInto(days);
    final action =
        data.action ??
        (const {
              'activity',
              'blocked',
              'playServices',
              'install',
              'denied',
              'unsupported',
            }.contains(data.state)
            ? data.state
            : null);
    return StepsResult(
      days.isEmpty ? data.state : 'ok',
      days,
      data.local,
      data.firstDay,
      action,
      true,
    );
  }

  Future<void> sync({bool force = true}) async {
    await run((drive) async {
      final prefs = drive.prefs;
      await _editing.idle;
      final epoch = _sleepEpoch;
      bool current() => epoch == _sleepEpoch;
      final pending = commands(prefs);
      final done = await rides.list();
      // Tệp của bản cũ chỉ đọc, không sửa và không xóa khi chuyển sang Sheets.
      final migrate = prefs.getBool(_imported) != true;
      final days = <DateTime, int>{};
      var legacyFailed = false;
      if (migrate) {
        try {
          days.addAll(await steps.legacyDays());
        } catch (_) {
          legacyFailed = true;
        }
      }
      final phone = await steps.read().catchError(
        (Object _) => const StepsResult('error'),
      );
      phone.mergeInto(days);
      final data = HealthSnapshot(days, (await sleep.read()).sleeps, done);
      final backup = Backup(drive, data, pending, rides, current);
      await backup.save();
      if (!current()) return;
      if (legacyFailed) {
        throw const HealthProblem(
          'Đã lưu số mới. Chưa chuyển được bước từ bản cũ.',
        );
      }
      if (migrate) await prefs.setBool(_imported, true);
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
