import 'dart:convert';

import 'progress.dart';

abstract interface class ZDefStorage {
  Future<String?> read();
  Future<void> write(String data);
}

/// Tách lỗi đọc kho khỏi lỗi JSON. Không tự ghi đè bản hỏng khi mở.
class Campaign {
  Campaign(this.storage, this.progress, {this.corrupt = false});
  final ZDefStorage storage;
  final Progress progress;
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
    final campaign = Campaign(storage, progress);
    if (raw != null && !(jsonDecode(raw) as Map).containsKey('evolution')) {
      // Chỉ ghi sau khi kiểm tra đủ tiến trình v1. Lỗi ghi cho phép mở lại.
      await campaign.save();
    }
    return campaign;
  }

  Future<void> save() {
    final raw = progress.encode();
    final write = _pending.then((_) => storage.write(raw));
    _pending = write.catchError((Object _) {});
    return write.then((_) {
      corrupt = false;
    });
  }
}
