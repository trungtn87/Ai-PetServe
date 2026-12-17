import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../chat_log/secret_redactor.dart';

/// Nhật ký của app, lưu trong một tệp riêng trên máy.
///
/// Mỗi dòng mở đầu bằng ngày (yyyy-MM-dd). Dòng cũ hơn [keepDays] ngày bị bỏ,
/// và khi tệp vượt [maxBytes] thì bỏ bớt dòng cũ nhất. Khóa, mật khẩu và số
/// thẻ được che bằng [SecretRedactor] trước khi ghi. Không gửi đi đâu: chỉ khi
/// Owner bấm Xuất thì nội dung mới được đưa sang bảng chia sẻ của Android.
class AppLog {
  AppLog({
    Future<Directory?> Function()? directory,
    DateTime Function()? now,
    this.keepDays = 7,
    this.maxBytes = 256 * 1024,
  }) : _directory = directory ?? _defaultDirectory,
       _now = now ?? DateTime.now;

  static final AppLog instance = AppLog();

  static const String fileName = 'petserve-z.log';
  static const int _memoryLines = 400;

  final Future<Directory?> Function() _directory;
  final DateTime Function() _now;
  final int keepDays;
  final int maxBytes;

  final List<String> _memory = <String>[];
  Future<void> _queue = Future<void>.value();
  File? _file;
  bool _resolved = false;
  int _writes = 0;

  static Future<Directory?> _defaultDirectory() async {
    try {
      final root = await getApplicationSupportDirectory();
      return Directory('${root.path}${Platform.pathSeparator}logs');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String dayOf(DateTime t) {
    final l = t.toLocal();
    return '${l.year}-${_two(l.month)}-${_two(l.day)}';
  }

  /// Ghi một dòng. Không chờ ghi xong; lỗi ghi tệp không làm hỏng app.
  void add(String line, {DateTime? at}) {
    final clean = SecretRedactor.redact(line)
        .replaceAll(RegExp(r'\s*\n\s*'), ' | ');
    final stamped = '${dayOf(at ?? _now())} $clean';
    _queue = _queue.then((_) => _write(stamped)).catchError((Object _) {});
  }

  Future<File?> _resolve() async {
    if (_resolved) return _file;
    _resolved = true;
    try {
      final dir = await _directory();
      if (dir == null) return null;
      await dir.create(recursive: true);
      _file = File('${dir.path}${Platform.pathSeparator}$fileName');
    } catch (_) {
      _file = null;
    }
    return _file;
  }

  Future<void> _write(String line) async {
    final file = await _resolve();
    if (file == null) {
      _memory.add(line);
      if (_memory.length > _memoryLines) {
        _memory.removeRange(0, _memory.length - _memoryLines);
      }
      return;
    }
    await file.writeAsString('$line\n', mode: FileMode.append, flush: false);
    _writes++;
    if (_writes % 50 == 1 || await file.length() > maxBytes) {
      await _prune(file);
    }
  }

  List<String> _keep(List<String> lines) {
    final oldest = dayOf(_now().subtract(Duration(days: keepDays - 1)));
    final kept = lines
        .where(
          (l) =>
              l.isNotEmpty &&
              l.length >= 10 &&
              l.substring(0, 10).compareTo(oldest) >= 0,
        )
        .toList();
    var size = kept.fold<int>(0, (sum, l) => sum + utf8.encode(l).length + 1);
    // Bỏ dòng cũ đến khi còn khoảng 3/4 giới hạn, để không phải cắt sau mỗi dòng.
    final target = size > maxBytes ? maxBytes * 3 ~/ 4 : maxBytes;
    var drop = 0;
    while (drop < kept.length && size > target) {
      size -= utf8.encode(kept[drop]).length + 1;
      drop++;
    }
    return kept.sublist(drop);
  }

  Future<void> _prune(File file) async {
    if (!await file.exists()) return;
    final lines = await file.readAsLines();
    final kept = _keep(lines);
    if (kept.length == lines.length) return;
    await file.writeAsString(
      kept.isEmpty ? '' : '${kept.join('\n')}\n',
      flush: true,
    );
  }

  /// Toàn bộ nhật ký còn giữ, dòng cũ trước.
  Future<List<String>> lines() {
    final done = Completer<List<String>>();
    _queue = _queue
        .then((_) async {
          final file = await _resolve();
          if (file == null) {
            done.complete(_keep(_memory));
            return;
          }
          if (!await file.exists()) {
            done.complete(<String>[]);
            return;
          }
          await _prune(file);
          done.complete(_keep(await file.readAsLines()));
        })
        .catchError((Object e) {
          if (!done.isCompleted) done.complete(<String>[]);
        });
    return done.future;
  }

  Future<String> text() async => (await lines()).join('\n');

  Future<void> clear() {
    final done = Completer<void>();
    _queue = _queue
        .then((_) async {
          _memory.clear();
          final file = await _resolve();
          if (file != null && await file.exists()) await file.writeAsString('');
          done.complete();
        })
        .catchError((Object e) {
          if (!done.isCompleted) done.complete();
        });
    return done.future;
  }
}

/// Mở bảng chia sẻ của Android với nội dung nhật ký. Trả về false nếu không mở được.
Future<bool> shareLogText(String text) async {
  try {
    await const MethodChannel('petserve/app').invokeMethod<void>(
      'shareText',
      <String, String>{'subject': 'Nhật ký PetServe Z', 'text': text},
    );
    return true;
  } catch (_) {
    return false;
  }
}
