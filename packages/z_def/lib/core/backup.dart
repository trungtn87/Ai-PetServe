import 'package:flutter/foundation.dart';

import 'progress.dart';

class DriveCopy {
  DriveCopy(this.raw, this.savedAt) : progress = Progress.decode(raw);
  final String raw;
  final DateTime savedAt;
  final Progress progress;
}

class DriveChanged implements Exception {
  const DriveChanged();
  static const message =
      'Tài khoản hoặc thư mục Drive đã đổi. Đã dừng sao lưu.';
}

abstract class ZDefBackup extends ChangeNotifier {
  String get status;
  Future<void> resume();
  Future<void> changed();
  Future<void> flush();
  Future<void> reset();
  Future<DriveCopy?> preview();
  Future<void> restore(DriveCopy selected, Future<void> Function() replace);
}
