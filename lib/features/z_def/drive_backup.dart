import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:z_def/z_def.dart';
import 'package:z_def/core/progress.dart';

import 'archive.dart';
import 'prefs_storage.dart';

/// Một hàng đợi cho cả lúc rời game rồi mở lại trong khi đang tải lên.
class ZDefDrive extends ZDefBackup {
  ZDefDrive({
    this.connect = ZDefArchive.connect,
    this.clock = DateTime.now,
    this.local = const PrefsZDefStorage(),
  });
  static final shared = ZDefDrive();
  final Future<ZDefArchive> Function() connect;
  final DateTime Function() clock;
  final ZDefStorage local;
  static const _verified = 'z_def.drive.verified';
  static const conflict =
      'Hai bản Z def khác nhau. Đã giữ cả hai. Chọn Lấy lại từ Drive để so sánh.';
  // Compare the progress payload, excluding the archive timestamp.
  static String _stamp(String raw) =>
      sha256.convert(utf8.encode(jsonEncode(jsonDecode(raw)))).toString();

  static const _dirty = 'z_def.drive.pending',
      _last = 'z_def.drive.last',
      _protect = 'z_def.drive.protect';
  static const interval = Duration(minutes: 5);
  static const unavailable = 'Chưa lưu được tiến trình Z def lên Drive';
  String _status = unavailable;
  @override
  String get status => _status;
  void _show(String message) {
    _status = message;
    notifyListeners();
  }

  void _saved(DateTime time) => _show(
    'Đã lưu tiến trình Z def lên Drive lúc ${time.toLocal().toString().substring(0, 16)}',
  );

  Timer? _timer;
  int _generation = 0;
  Future<void> _pending = Future.value();
  Future<T> _enqueue<T>(Future<T> Function() work) {
    final result = _pending.then((_) => work());
    _pending = result.then<void>(
      (_) {},
      onError: (Object error) {
        _show(error is DriveChanged ? DriveChanged.message : unavailable);
      },
    );
    return result;
  }

  Future<T> _run<T>(Future<T> Function(ZDefArchive) action) async {
    final archive = await connect();
    try {
      return await action(archive);
    } finally {
      archive.api.dispose();
    }
  }

  @override
  Future<void> resume() => _send();
  @override
  Future<void> changed() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dirty, true);
    unawaited(_send());
  }

  @override
  Future<void> flush() => _send(force: true);

  Future<void> _send({bool force = false}) => _enqueue(() async {
    final prefs = await SharedPreferences.getInstance();
    final last = DateTime.tryParse(prefs.getString(_last) ?? '');
    if (prefs.getBool(_dirty) != true) {
      if (last != null) _saved(last);
      return;
    }
    _timer?.cancel();
    final now = clock();
    final wait = last?.add(interval).difference(now);
    if (!force && wait != null && wait > Duration.zero && wait <= interval) {
      _timer = Timer(wait, resume);
      return;
    }
    final generation = _generation;
    final raw = await local.read();
    if (raw == null) return;
    try {
      Progress.decode(raw);
      await _run((archive) async {
        archive.cancelled = () => generation != _generation;
        final known = prefs.getString(_verified);
        final stamp = _stamp(raw);
        final exists = await archive.open(write: false);
        final remote = exists ? await archive.current() : null;
        final other = remote == null ? null : _stamp(remote.raw);
        if (other != stamp) {
          if (other != known || (remote == null && last != null)) {
            throw const _Conflict();
          }
          await archive.open(write: true);
          // A new installation must not claim an existing archive.
          final check = await archive.current();
          if ((check == null ? null : _stamp(check.raw)) != other) {
            throw const _Conflict();
          }
          if (check == null && !await archive.canResumeInitial(raw)) {
            throw const _Conflict();
          }
          await archive.publish(
            raw,
            now,
            protectDay: prefs.getString(_protect),
          );
        }
        await archive.check();
        if (!await prefs.setString(_verified, stamp)) {
          throw StateError('Chưa lưu mốc Z def');
        }
      });
      if (generation != _generation) return;
      await prefs.setString(_last, now.toIso8601String());
      _saved(now);
      if (await local.read() == raw) {
        await prefs.remove(_dirty);
      } else {
        _timer = Timer(interval, resume);
      }
    } on _Conflict {
      _show(conflict);
    } on DriveChanged {
      _show(DriveChanged.message);
    } catch (_) {
      if (generation != _generation) return;
      _show(unavailable);
      _timer = Timer(interval, resume);
    }
  });

  @override
  Future<void> reset() async {
    _generation++;
    _timer?.cancel();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_dirty);
    await prefs.remove(_last);
    await prefs.setString(_protect, ZDefArchive.day(clock()));
    _show(unavailable);
  }

  @override
  Future<DriveCopy?> preview() => _enqueue(
    () => _run((archive) async {
      if (!await archive.open(write: false)) return null;
      return archive.current();
    }),
  );

  @override
  Future<void> restore(DriveCopy selected, Future<void> Function() replace) =>
      _enqueue(
        () => _run((archive) async {
          if (!await archive.open(write: false)) throw const DriveChanged();
          final fresh = await archive.current();
          if (fresh == null ||
              fresh.raw != selected.raw ||
              fresh.savedAt != selected.savedAt) {
            throw const FormatException('Bản trên Drive đã thay đổi');
          }
          final old = await local.read();
          if (old != null) {
            await archive.open(write: true);
            await archive.safety(old, clock());
          }
          await archive.check();
          if (await local.read() != old) {
            throw const FormatException('Tiến trình Z def vừa thay đổi');
          }
          await replace();
          final prefs = archive.prefs;
          if (!await prefs.setString(_verified, _stamp(selected.raw))) {
            throw StateError('Chưa lưu mốc khôi phục');
          }
          _timer?.cancel();
          await prefs.remove(_dirty);
          await prefs.setString(_last, selected.savedAt.toIso8601String());
          _saved(selected.savedAt);
        }),
      );

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

class _Conflict implements Exception {
  const _Conflict();
}
