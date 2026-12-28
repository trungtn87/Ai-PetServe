import 'dart:convert';

import 'progress.dart';
import 'backup.dart';

abstract interface class ZDefStorage {
  Future<String?> read();
  Future<void> write(String data);
  Future<void> deleteSave();
}

/// Tách lỗi đọc kho khỏi lỗi JSON. Không tự ghi đè bản hỏng khi mở.
class Campaign {
  Campaign(this.storage, this._progress, {this.corrupt = false});
  final ZDefStorage storage;
  ZDefBackup? backup;
  bool empty = false;
  Progress _progress;
  Progress get progress => _progress;
  bool corrupt;
  Future<void> _pending = Future.value();

  static Future<Campaign> open(ZDefStorage storage) async {
    final raw = await storage.read();
    final Progress progress;
    try {
      progress = Progress.decode(raw);
    } on Object {
      return Campaign(storage, Progress(), corrupt: true);
    }
    final campaign = Campaign(storage, progress)..empty = raw == null;
    final data = raw == null ? null : jsonDecode(raw) as Map;
    if (data != null &&
        (data['schema'] != Progress.schema || data['command'] == null)) {
      // Chỉ ghi sau khi kiểm tra đủ tiến trình cũ. Lỗi ghi cho phép mở lại.
      if (data['schema'] == Progress.schema) progress.command.persist();
      await campaign._write(progress.encode(), false);
    }
    return campaign;
  }

  Future<void> save({bool upload = true}) {
    progress.command.persist();
    return _write(progress.encode(), upload);
  }

  Future<void> _write(String raw, bool upload) => _enqueue(() async {
    await storage.write(raw);
    empty = false;
    if (upload) await backup?.changed();
  });

  Future<void> leave() async {
    await _pending;
    await backup?.flush();
  }

  Future<void> restore(DriveCopy copy) => _enqueue(() async {
    final validated = Progress.decode(copy.raw)..command.persist();
    await backup!.restore(copy, () async {
      await storage.write(validated.encode());
      _progress = validated;
      empty = false;
    });
  });

  Future<void> reset() => _enqueue(() async {
    await storage.deleteSave();
    _progress = Progress();
    empty = true;
    await backup?.reset();
  });

  Future<void> _enqueue(Future<void> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.catchError((Object _) {});
    return result.then((_) {
      corrupt = false;
    });
  }
}
