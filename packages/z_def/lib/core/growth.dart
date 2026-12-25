part of 'progress.dart';

const parents = {
  TowerType.ice: (TowerType.cannon, 2),
  TowerType.antiAir: (TowerType.gun, 3),
  TowerType.beam: (TowerType.ice, 3),
  TowerType.coil: (TowerType.beam, 4),
  TowerType.spore: (TowerType.mortar, 4),
  TowerType.vine: (TowerType.gun, 6),
  TowerType.swamp: (TowerType.ice, 6),
  TowerType.mortar: (TowerType.cannon, 5),
};

enum Apex {
  rapid(TowerType.gun, 'Bắn liên hồi', 'Tốc bắn +40%.'),
  through(TowerType.gun, 'Đạn xuyên', 'Xuyên thêm 1 quái cùng cột.'),
  heavy(TowerType.cannon, 'Đạn cỡ lớn', 'Sát thương +50%, tốc bắn −20%.'),
  doubleShot(TowerType.cannon, 'Đạn đôi', 'Bắn 2 viên vào 2 mục tiêu.'),
  linger(TowerType.ice, 'Lạnh lâu', 'Giữ chậm 2 giây khi rời vùng.'),
  shatter(TowerType.ice, 'Băng vỡ', 'Quái đang chậm bị hạ làm chậm quanh 1 ô.'),
  homing(TowerType.antiAir, 'Luồng dò', 'Bám mục tiêu nhanh, sát thương +20%.'),
  net(
    TowerType.antiAir,
    'Luồng quật',
    'Mắt bay rơi xuống đất 3 giây sau 3 lần trúng đòn.',
  ),
  focus(TowerType.beam, 'Tia hội tụ', 'Tích nhiệt nhanh gấp đôi.'),
  sweep(TowerType.beam, 'Tia quét', 'Mỗi 3 giây quét thêm 1 cột cạnh.'),
  storm(TowerType.coil, 'Bão điện', 'Đánh vùng 5 × 5.'),
  arc(TowerType.coil, 'Điện xích', 'Nảy 4 lần, mỗi lần giảm 20% sát thương.'),
  range(TowerType.mortar, 'Bắn xa', 'Bắn hàng 5–14 tính từ tường thép.'),
  flame(
    TowerType.mortar,
    'Đạn napalm',
    'Ô trúng đạn cháy 4 giây, 10 sát thương/giây.',
  ),
  cap(TowerType.spore, 'Bình độc lớn', 'Sát thương độc +35%.'),
  colony(TowerType.spore, 'Chuỗi độc', 'Độc lan khi hạ quái trong 2 ô.'),
  bind(TowerType.vine, 'Khóa chặt', 'Trói lâu hơn 40%.'),
  whip(TowerType.vine, 'Roi thép', 'Sát thương gấp đôi.'),
  marsh(TowerType.swamp, 'Bể rộng', 'Axit rộng thêm 2 cột.'),
  mire(TowerType.swamp, 'Axit dính', 'Chậm thêm 15 điểm phần trăm.'),
  verdict(
    TowerType.seer,
    'Soi chí mạng',
    'Con bị soi còn dưới nửa máu chịu thêm 20 điểm phần trăm.',
  ),
  halo(
    TowerType.seer,
    'Soi rộng',
    'Quái trong 1 ô quanh con bị soi chịu nửa mức soi.',
  ),
  stock(TowerType.jar, 'Kho bình', 'Để dành tối đa 6 bình, thả nhanh hơn 30%.'),
  dense(TowerType.jar, 'Độc đậm', 'Bình vỡ dính 5 lớp độc thay vì 2.'),
  pack(TowerType.kennel, 'Hàm rộng', 'Giữ chân thêm 2 quái.'),
  mauler(TowerType.kennel, 'Hàm thép', 'Sát thương cắn +60%.');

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
    if (rounds(t) < 5) 'Đòn chính cấp 5',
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
