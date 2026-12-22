part of 'progress.dart';

const parents = {
  TowerType.ice: (TowerType.cannon, 2),
  TowerType.antiAir: (TowerType.gun, 3),
  TowerType.beam: (TowerType.ice, 3),
  TowerType.coil: (TowerType.beam, 4),
  TowerType.mortar: (TowerType.cannon, 5),
};

enum Apex {
  rapid(TowerType.gun, 'Liên thanh', 'Tốc bắn +40%.'),
  through(TowerType.gun, 'Nòng xuyên', 'Xuyên thêm 1 robot cùng cột.'),
  heavy(TowerType.cannon, 'Pháo nặng', 'Sát thương +50%, tốc bắn −20%.'),
  doubleShot(TowerType.cannon, 'Song pháo', 'Bắn 2 quả vào 2 mục tiêu.'),
  linger(TowerType.ice, 'Băng lâu', 'Giữ chậm 2 giây khi rời vùng.'),
  shatter(
    TowerType.ice,
    'Băng vỡ',
    'Robot đang chậm bị hạ làm chậm quanh 1 ô.',
  ),
  homing(
    TowerType.antiAir,
    'Tên lửa dò',
    'Bám mục tiêu nhanh, sát thương +20%.',
  ),
  net(
    TowerType.antiAir,
    'Lưới chặn',
    'Trúng 3 lần, Bay xuống đất trong 3 giây.',
  ),
  focus(TowerType.beam, 'Hội tụ', 'Tích công suất nhanh gấp đôi.'),
  sweep(TowerType.beam, 'Tia quét', 'Mỗi 3 giây quét thêm 1 cột cạnh.'),
  storm(TowerType.coil, 'Bão sét', 'Đánh vùng 5 × 5.'),
  arc(TowerType.coil, 'Sét xích', 'Nảy 4 lần, mỗi lần giảm 20% sát thương.'),
  range(TowerType.mortar, 'Cối xa', 'Bắn hàng 5–14 tính từ tường.'),
  flame(
    TowerType.mortar,
    'Cối cháy',
    'Ô trúng đạn cháy 4 giây, 10 sát thương/giây.',
  );

  const Apex(this.owner, this.label, this.effect);
  final TowerType owner;
  final String label, effect;
  static const price = 600;
  static Iterable<Apex> of(TowerType t) => values.where((a) => a.owner == t);
}

// Làm tròn một lần ở cuối. Dừng tăng giá trước khi tạo số lớn,
// vẫn cho mua các bậc tiếp theo với giá niêm yết.
const maxRefinePrice = 999999999;
int refinePrice(int rank) {
  if (rank < 0) throw RangeError.value(rank);
  if (rank >= 129) return maxRefinePrice;
  final denominator = BigInt.from(25).pow(rank);
  return ((BigInt.from(500) * BigInt.from(28).pow(rank) + (denominator >> 1)) ~/
          denominator)
      .toInt();
}

extension Growth on Progress {
  List<String> towerNeeds(TowerType t) {
    if (legacy.contains(t)) return [];
    final gate = towerUnlock[t]!;
    return [
      if (gate > 0 && !stars.containsKey(gate))
        gate > 5 ? 'Thắng trùm Chương ${chapterOf(gate)}' : 'Thắng bài $gate',
      if (parents[t] case (final parent, final n) when level(parent) < n)
        '${parent.label} cấp $n',
    ];
  }

  bool owns(TowerType t) => towerNeeds(t).isEmpty;
  Set<TowerType> get opened => TowerType.values.where(owns).toSet();
  List<String> apexNeeds(TowerType t) => [
    ...towerNeeds(t),
    if (level(t) < 10) 'Thân cấp 10',
    if (rounds(t) < 5) 'Đạn chính cấp 5',
  ];
  int apexPrice(TowerType t) =>
      apex.containsKey(t) ? Apex.price ~/ 2 : Apex.price;
  bool choose(Apex a) {
    final t = a.owner, price = apexPrice(t);
    if (apex[t] == a || apexNeeds(t).isNotEmpty || parts < price) return false;
    parts -= price;
    apex[t] = a;
    return true;
  }

  // null là nhánh Tường.
  int refinement(TowerType? t) => t == null ? wallRank : refined[t] ?? 0;
  bool canRefine(TowerType? t) => t == null
      ? passive(Passive.wall) == Passive.wall.cap
      : apex.containsKey(t);
  bool refine(TowerType? t) {
    final n = refinement(t), price = refinePrice(n);
    if (!canRefine(t) || parts < price) return false;
    parts -= price;
    if (t == null) {
      wallRank++;
    } else {
      refined[t] = n + 1;
    }
    return true;
  }
}
