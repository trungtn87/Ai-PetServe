part of 'progress.dart';

/// Rương chỉ lưu số phần đã nhận. Giá trị mỗi phần lấy theo bài cuối
/// của chương lúc nhận, kể cả với sao kiếm được trước khi có rương.
extension StarChests on Progress {
  int chapterStars(int c) {
    var sum = 0;
    for (int n = c * 5 - 4; n <= c * 5; n++) {
      sum += stars[n] ?? 0;
    }
    return sum;
  }

  int chestTier(int c) {
    if (c < 4 || c > unlockedChapter) return 0;
    final total = chapterStars(c);
    return total == 15
        ? 2
        : total >= 10
        ? 1
        : 0;
  }

  void _readChests(Object? raw) {
    if (raw is! Map<String, dynamic>) return;
    for (final e in raw.entries) {
      final c = int.tryParse(e.key), tier = e.value;
      if (c == null ||
          c.toString() != e.key ||
          tier is! int ||
          tier < 1 ||
          tier > chestTier(c)) {
        continue;
      }
      chests[c] = tier;
    }
  }

  bool readyChest(int c) => chestTier(c) > (chests[c] ?? 0);
  Iterable<int> get readyChapters sync* {
    for (int c = 4; c <= unlockedChapter; c++) {
      if (readyChest(c)) yield c;
    }
  }

  int chestParts(int c) {
    if (!readyChest(c)) return 0;
    final n = c * 5, level = battle(n);
    if (level == null) return 0;
    final worth = battleWorth(n, level);
    return (chests.containsKey(c) ? 0 : worth * 30 ~/ 100) +
        (chestTier(c) == 2 ? worth * 25 ~/ 100 : 0);
  }

  /// Không truyền chương thì nhận tất cả. Cập nhật cả túi và rương
  /// trước khi giao bản lưu cho hàng đợi ghi của Campaign.
  int openChests([int? only]) {
    int sum = 0;
    for (final c in only == null ? readyChapters : [only]) {
      final amount = chestParts(c);
      if (amount == 0) continue;
      sum += amount;
      chests[c] = chestTier(c);
    }
    parts += sum;
    return sum;
  }

  List<int> get perfectByZone {
    final counts = List.filled(5, 0);
    for (int c = 4; c <= unlockedChapter; c++) {
      if (chapterStars(c) == 15) counts[BossKind.zone(c)]++;
    }
    return counts;
  }

  int starCores(BossKind kind) {
    final counts = perfectByZone;
    int total = 0;
    for (int z = 0; z < counts.length; z++) {
      if (BossKind.at(z) != kind) continue;
      if (counts[z] >= 1) total++;
      if (counts[z] >= 3) total++;
    }
    return total;
  }

  /// Duyệt chương mới trước và bài nhỏ trước để giữ thứ tự khi hòa.
  int? get closestStage {
    int? best;
    int gap = 16;
    for (int c = unlockedChapter; c >= 4; c--) {
      final sum = chapterStars(c);
      final missing = (sum < 10 ? 10 : 15) - sum;
      if (missing >= gap || missing == 0) continue;
      int? pick;
      for (int n = c * 5 - 4; n <= 5 * c; n++) {
        final value = stars[n] ?? 0;
        if (value == 0 || value == 3) continue;
        if (pick == null || value > stars[pick]!) pick = n;
      }
      if (pick != null) {
        best = pick;
        gap = missing;
      }
    }
    return best;
  }
}
