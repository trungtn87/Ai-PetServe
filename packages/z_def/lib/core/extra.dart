part of 'progress.dart';

/// Đánh tiếp sau khi thắng một bài chiến dịch. Sao và thưởng của bài đã chốt
/// từ lúc thắng, đợt thêm chỉ cược phần thưởng thêm.
abstract final class Extra {
  /// Số đợt thêm nhiều nhất một trận.
  static const most = 5;

  /// Thưởng thêm khi đã qua bao nhiêu đợt, theo phần trăm thưởng của bài.
  static const shares = [0, 20, 50, 100, 180, 300];

  /// Lần đầu qua đợt này ở mỗi chương thì nhận một lõi trùm của chương.
  static const coreAt = 3;

  /// Quái ra dày hơn: khoảng cách còn từng này phần trăm.
  static const pace = 40;

  /// Bàn đã đông từng này con thì quái sau chờ ở cổng, để máy không giật.
  static const crowd = 80;

  /// Có từ Chương 2, trừ bài trùm.
  static bool open(int level) => chapterOf(level) >= 2 && stageOf(level) < 5;

  /// Máu quái mỗi đợt thêm so với đợt trước. Hai chương đầu tháp còn yếu.
  static double growth(int level) => switch (chapterOf(level)) {
    < 4 => 1.7,
    < 12 => 2.3,
    _ => 2.4,
  };
  static double health(int level, int wave) =>
      pow(growth(level), wave).toDouble();
}

/// Phần nhận ngay khi vừa qua một đợt thêm.
typedef ExtraPay = ({int parts, BossKind? core});

extension ExtraWaves on Progress {
  /// Thưởng thêm đang giữ sau [cleared] đợt. Đánh lại bài cũ thì còn một phần ba.
  int extraPot(int cleared, Payout base) =>
      base.parts * Extra.shares[cleared] ~/ (base.firstWin ? 100 : 300);

  /// Phần không mất dù vỡ tường: một phần ba.
  int extraSafe(int cleared, Payout base) => extraPot(cleared, base) ~/ 3;

  /// Chương này đã có lõi từ đợt thêm.
  bool extraCore(int chapter) => extras.entries.any(
    (e) => chapterOf(e.key) == chapter && e.value >= Extra.coreAt,
  );

  /// Qua một đợt thì cả phần thưởng thêm vào kho ngay, nên tắt máy ở màn chọn
  /// cũng không mất gì.
  ExtraPay clearExtra(int level, int cleared, Payout base) {
    if (!Extra.open(level) ||
        !stars.containsKey(level) ||
        cleared < 1 ||
        cleared > Extra.most) {
      throw ArgumentError('Đợt thêm không hợp lệ');
    }
    final had = extraCore(chapterOf(level));
    final gain = extraPot(cleared, base) - extraSafe(cleared - 1, base);
    extras[level] = max(extras[level] ?? 0, cleared);
    command.earn(10);
    parts += gain;
    return (
      parts: gain,
      core: !had && extraCore(chapterOf(level))
          ? bossOf(chapterOf(level) * 5)
          : null,
    );
  }

  /// Đánh tiếp: rút hai phần ba ra cược. Hỏng hay bỏ giữa chừng thì phần còn
  /// lại vẫn nằm trong kho.
  int stakeExtra(int cleared, Payout base) {
    final stake = extraPot(cleared, base) - extraSafe(cleared, base);
    parts -= stake;
    return stake;
  }

  /// Bản lưu hỏng ở mục này thì bỏ mục đó, không làm hỏng cả bản lưu.
  void readExtras(Object? data) {
    if (data is! Map<String, dynamic>) return;
    for (final e in data.entries) {
      final n = int.tryParse(e.key), best = e.value;
      if (n == null || best is! int || !stars.containsKey(n)) continue;
      if (Extra.open(n) && best >= 1 && best <= Extra.most) extras[n] = best;
    }
  }
}
