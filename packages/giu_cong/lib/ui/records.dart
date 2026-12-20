import 'dart:convert';

import '../core/replay.dart';

/// Nơi lưu kết quả trên máy. App cung cấp cách lưu thật; game chỉ đọc và ghi
/// một chuỗi JSON. Không gửi đi đâu.
abstract class GiuCongStorage {
  Future<String?> read();

  Future<void> write(String value);
}

/// Lưu trong bộ nhớ, dùng cho test hoặc khi app không truyền cách lưu.
class MemoryGiuCongStorage implements GiuCongStorage {
  MemoryGiuCongStorage([this.value]);

  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;
}

class BestResult {
  const BestResult({required this.won, required this.coreHp});

  final bool won;
  final int coreHp;

  bool betterThan(BestResult? other) {
    if (other == null) return true;
    if (won != other.won) return won;
    return coreHp > other.coreHp;
  }

  Map<String, Object?> toJson() => {'won': won, 'hp': coreHp};

  factory BestResult.fromJson(Map<String, Object?> json) =>
      BestResult(won: json['won'] == true, coreHp: (json['hp'] as num?)?.toInt() ?? 0);
}

/// Kết quả tốt nhất mỗi map và bản ghi các ván gần nhất.
class GiuCongRecords {
  GiuCongRecords({Map<String, BestResult>? best, List<Replay>? recent})
      : best = best ?? {},
        recent = recent ?? [];

  static const keepRecent = 20;

  final Map<String, BestResult> best;
  final List<Replay> recent;

  /// Ghi một ván vừa xong. Trả về true nếu là kết quả tốt nhất mới.
  bool add(Replay replay, BestResult result) {
    recent.insert(0, replay);
    if (recent.length > keepRecent) recent.removeRange(keepRecent, recent.length);
    if (result.betterThan(best[replay.mapId])) {
      best[replay.mapId] = result;
      return true;
    }
    return false;
  }

  String encode() => jsonEncode({
        'version': 1,
        'best': {for (final e in best.entries) e.key: e.value.toJson()},
        'recent': [for (final r in recent) r.toJson()],
      });

  static GiuCongRecords decode(String? source) {
    if (source == null || source.isEmpty) return GiuCongRecords();
    try {
      final json = jsonDecode(source) as Map<String, Object?>;
      final best = (json['best'] as Map<String, Object?>?) ?? const {};
      final recent = (json['recent'] as List?) ?? const [];
      return GiuCongRecords(
        best: {
          for (final e in best.entries) e.key: BestResult.fromJson(e.value! as Map<String, Object?>),
        },
        recent: [for (final r in recent) Replay.fromJson(r as Map<String, Object?>)],
      );
    } on Object {
      // Dữ liệu hỏng thì bắt đầu lại, không làm game dừng.
      return GiuCongRecords();
    }
  }
}
