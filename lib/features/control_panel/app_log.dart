import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../chat_log/app_secrets.dart';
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
  static const int _maxLineLength = 2000;

  final Future<Directory?> Function() _directory;
  final DateTime Function() _now;
  final int keepDays;
  final int maxBytes;

  final List<String> _memory = <String>[];
  Future<void> _queue = Future<void>.value();
  File? _file;
  int _writes = 0;
  int _revision = -1;
  Future<List<String>?>? _known;

  Future<List<String>?> _secrets() {
    final revision = appSecretsRevision;
    if (_revision != revision) {
      _revision = revision;
      _known = null;
    }
    return _known ??= loadAppSecrets().then<List<String>?>(
      (values) => values,
      onError: (_) {
        // Bỏ dòng nếu kho chưa sẵn sàng và thử đọc lại ở dòng kế tiếp.
        if (_revision == revision) _known = null;
        return null;
      },
    );
  }

  Future<void> flush() => _queue;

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
    final day = dayOf(at ?? _now());
    final known = _secrets();
    _queue = _queue
        .then((_) async {
          final secrets = await known;
          if (secrets == null) return;
          await _write(_format(day, line, secrets));
        })
        .catchError((Object _) {});
  }

  String _format(String day, String line, List<String> known) {
    final clean = SecretRedactor.redact(
      line,
      known: known,
    ).replaceAll(RegExp(r'\s*\n\s*'), ' | ');
    var stamped = '$day $clean';
    // Một dòng UTF-8 vẫn phải vừa sau khi cắt tệp xuống 3/4 giới hạn.
    final limit = (maxBytes ~/ 4).clamp(12, _maxLineLength);
    if (stamped.length > limit) {
      // Không tách đôi cặp surrogate ở cuối dòng.
      var end = limit - 1;
      if (stamped.codeUnitAt(end - 1) & 0xfc00 == 0xd800) end--;
      stamped = '${stamped.substring(0, end)}…';
    }
    return stamped;
  }

  Future<File?> _resolve() async {
    if (_file != null) return _file;
    try {
      final dir = await _directory();
      if (dir == null) return null;
      await dir.create(recursive: true);
      final file = File('${dir.path}${Platform.pathSeparator}$fileName');
      // Ghi bù theo đúng thứ tự khi thư mục dùng được trở lại.
      if (_memory.isNotEmpty) {
        await file.writeAsString(
          '${_memory.join('\n')}\n',
          mode: FileMode.append,
        );
        _memory.clear();
      }
      _file = file;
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

  List<String> _keep(List<String> lines, {int? fileBytes}) {
    final oldest = dayOf(_now().subtract(Duration(days: keepDays - 1)));
    final kept = lines
        .where(
          (l) =>
              l.isNotEmpty &&
              l.length >= 10 &&
              l.substring(0, 10).compareTo(oldest) >= 0,
        )
        .toList();
    // Khi Xem, thường đã biết tệp vừa giới hạn từ lần đọc duy nhất.
    if (fileBytes != null && fileBytes <= maxBytes) return kept;
    var size = kept.fold<int>(0, (sum, l) => sum + utf8.encode(l).length + 1);
    if (size <= maxBytes) return kept;
    // Bỏ dòng cũ đến khi còn khoảng 3/4 giới hạn, để không phải cắt sau mỗi dòng.
    final target = maxBytes * 3 ~/ 4;
    var drop = 0;
    while (drop < kept.length && size > target) {
      size -= utf8.encode(kept[drop]).length + 1;
      drop++;
    }
    return kept.sublist(drop);
  }

  Future<List<String>> _prune(File file, {List<String>? known}) async {
    if (!await file.exists()) return <String>[];
    final bytes = await file.readAsBytes();
    final lines = const LineSplitter().convert(utf8.decode(bytes));
    // Tệp từ phiên bản cũ có thể còn bí mật. Android chia sẻ chính tệp này.
    var changed = false;
    if (known != null) {
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        final clean = SecretRedactor.redact(line, known: known);
        if (clean != lines[i]) {
          lines[i] = clean;
          changed = true;
        }
      }
    }
    final kept = _keep(lines, fileBytes: changed ? null : bytes.length);
    if (!changed && kept.length == lines.length) return kept;
    final temp = File('${file.path}.tmp');
    try {
      await temp.writeAsString(
        kept.isEmpty ? '' : '${kept.join('\n')}\n',
        flush: true,
      );
      await temp.rename(file.path);
    } on FileSystemException {
      if (await temp.exists()) await temp.delete();
      rethrow;
    }
    return kept;
  }

  /// Toàn bộ nhật ký còn giữ, dòng cũ trước.
  Future<List<String>> lines() {
    final done = Completer<List<String>>();
    _queue = _queue
        .then((_) async {
          final file = await _resolve();
          final known = await loadAppSecrets();
          done.complete(
            file == null
                ? _keep(_memory)
                      .map((l) => SecretRedactor.redact(l, known: known))
                      .toList()
                : await _prune(file, known: known),
          );
        })
        .catchError((Object e) {
          if (!done.isCompleted) done.complete(<String>[]);
        });
    return done.future;
  }

  Future<String> text() async => (await lines()).join('\n');

  /// Chỉ xuất tệp nếu đã đọc và lọc được nhật ký trên đĩa.
  Future<bool> shareLogFile(List<String> lines) async {
    if (_file != null) {
      try {
        if ((await this.lines()).isEmpty && await _file!.exists()) return false;
        if (await _channel.invokeMethod<bool>('shareLogFile') == true) {
          return true;
        }
      } catch (_) {
        return false;
      }
    }
    return shareLogText(lines.join('\n'));
  }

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

const _channel = MethodChannel('petserve/app');

/// Nếu thiếu tệp, chỉ đưa tối đa 64 KB mới nhất sang bảng chia sẻ.
Future<bool> shareLogText(String text) async {
  try {
    const limit = 64 * 1024;
    text = SecretRedactor.redact(text, known: await loadAppSecrets());
    final bytes = utf8.encode(text);
    if (bytes.length > limit) {
      var start = bytes.length - limit;
      while (bytes[start] & 0xc0 == 0x80) {
        start++;
      }
      text = utf8.decoder.convert(bytes, start);
    }
    return await _channel.invokeMethod<bool>('shareText', {'text': text}) ==
        true;
  } catch (_) {
    return false;
  }
}
