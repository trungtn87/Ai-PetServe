import 'config.dart';
import 'rng.dart';

extension Affinity on RobotType {
  (Element, Element) get affinity => switch (this) {
    RobotType.soldier => (Element.dat, Element.gio),
    RobotType.runner => (Element.cay, Element.nuoc),
    RobotType.heavy => (Element.lua, Element.cay),
    RobotType.swarm => (Element.sam, Element.dat),
    RobotType.flying => (Element.gio, Element.dat),
    RobotType.breaker => (Element.nuoc, Element.anhSang),
    RobotType.engineer => (Element.sam, Element.nuoc),
    RobotType.shielder => (Element.anhSang, Element.lua),
    RobotType.nest => (Element.lua, Element.nuoc),
    RobotType.larva => (Element.doc, Element.dat),
    RobotType.moth => (Element.gio, Element.doc),
    RobotType.worm => (Element.doc, Element.cay),
    RobotType.digger => (Element.nuoc, Element.lua),
  };
  int modifier(Element e) => affinity.$1 == e
      ? 25
      : affinity.$2 == e
      ? -25
      : 0;
  String get counter =>
      'Sợ ${affinity.$1.label} · Chịu được ${affinity.$2.label}';
}

enum QueenMove {
  eggs('Đẻ trứng'),
  film('Màng nhầy cả bầy'),
  dive('Đào xuống'),
  venom('Phun nọc');

  const QueenMove(this.label);
  final String label;
  static List<QueenMove> at(int level) {
    final chapter = chapterOf(level);
    if (chapter < 12 || stageOf(level) != 5) return [];
    final count = 1 + (chapter - 12) ~/ 10;
    final rng = SeededRng(level ^ 0x51ee);
    final moves = <QueenMove>[];
    while (moves.length < count) {
      final batch = [...values];
      rng.shuffle(batch);
      moves.addAll(batch);
    }
    return moves.take(count).toList();
  }
}

enum Fusion {
  lava(
    'Đạn napalm',
    TowerType.mortar,
    TowerType.cannon,
    'Vùng cháy 3 × 3 trong 4 giây, phá 3 giáp.',
  ),
  snow(
    'Bão lạnh',
    TowerType.antiAir,
    TowerType.ice,
    'Làm chậm vùng 45% trong 3 giây, đánh mạnh Mắt bay.',
  ),
  rain(
    'Lưới điện',
    TowerType.coil,
    TowerType.ice,
    'Điện lan 5 × 5, nảy thêm khi trúng quái ướt.',
  ),
  light(
    'Laser hồi năng',
    TowerType.beam,
    TowerType.gun,
    'Tia xuyên cột, mỗi quái hạ hồi 2 máu tường thép.',
  ),
  twister(
    'Lốc lửa',
    TowerType.antiAir,
    TowerType.mortar,
    'Xoáy dọc cột, đốt 8 máu/giây trong 4 giây.',
  ),
  grove(
    'Bãi chông',
    TowerType.cannon,
    TowerType.gun,
    'Chông thép chặn đường 4 giây, làm chậm 50% và gây sát thương.',
  ),
  toxicCloud(
    'Bom khí độc',
    TowerType.spore,
    TowerType.antiAir,
    'Mây độc trôi dọc cột, thêm 2 lớp độc mỗi giây.',
  ),
  toxicSwamp(
    'Bể độc',
    TowerType.swamp,
    TowerType.spore,
    'Axit thêm 1 lớp độc mỗi giây.',
  ),
  thornPoison(
    'Đạn tẩm độc',
    TowerType.gun,
    TowerType.spore,
    'Bắn nhanh, mỗi viên thêm 1 lớp độc.',
  ),
  stormEye(
    'Mắt sấm',
    TowerType.seer,
    TowerType.coil,
    'Soi con khỏe nhất và giật điện nó. Cột điện đánh ở đâu cũng nảy thêm vào con bị soi.',
  ),
  fireMine(
    'Bãi mìn lửa',
    TowerType.jar,
    TowerType.mortar,
    'Bình vỡ để lại vũng lửa 3 × 3 trong 3 giây.',
  ),
  venomPack(
    'Bầy chó độc',
    TowerType.kennel,
    TowerType.spore,
    'Thả hai chó một lúc, mỗi nhát cắn thêm 1 lớp độc. Quái chết thì lây độc.',
  );

  const Fusion(this.label, this.base, this.other, this.effect);
  final String label, effect;
  final TowerType base, other;
  String get pair => '${base.element.label} + ${other.element.label}';
  int get cost => base.cost;
  static const price = 1500;

  /// Số lõi trùm để học một cách ghép, loại nào cũng được.
  static const cores = 3;

  /// Chương bắt đầu ghép tháp.
  static const chapter = 12;
  bool allowed(TowerLimit? limit, Iterable<TowerType> normal) {
    if (limit == null) return true;
    if (limit.banned == base ||
        limit.banned == other ||
        normal.contains(limit.banned) ||
        normal.length >= limit.cap(5)) {
      return false;
    }
    final group = limit.group;
    if (group == null) return true;
    final outside = normal.where((t) => !group.members.contains(t)).length;
    return outside +
            (group.members.contains(base) && group.members.contains(other)
                ? 0
                : 1) <=
        1;
  }
}

enum GemKind { damage, speed, range, pierce, splash, hunter }

class Gem {
  Gem(this.kind, this.rank, [this.prey]) {
    if (rank < BigInt.one || (kind == GemKind.hunter) != (prey != null)) {
      throw const FormatException('Sai ngọc');
    }
  }
  final GemKind kind;
  final BigInt rank;
  final RobotType? prey;
  static Gem drop(int level, int reward, {bool classic = false}) {
    final rng = SeededRng(level * 7919 + reward * 104729);
    final kind = GemKind.values[rng.nextInt(GemKind.values.length)];
    return Gem(
      kind,
      BigInt.from(((chapterOf(level) - 12) ~/ 10 + 1).clamp(1, 5)),
      kind == GemKind.hunter
          ? RobotType.values[rng.nextInt(classic ? 9 : RobotType.values.length)]
          : null,
    );
  }

  String get effect => switch (kind) {
    GemKind.damage => '+${rank * BigInt.from(4)}% sát thương',
    GemKind.speed => '+${rank * BigInt.from(3)}% tốc đánh',
    GemKind.range =>
      '+${(rank.toInt().clamp(1, 10) / 10).toStringAsFixed(1)} ô tầm',
    GemKind.pierce => 'Xuyên ${rank * BigInt.two} giáp',
    GemKind.splash => '+${rank * BigInt.from(5)}% sát thương lan',
    GemKind.hunter => '+${rank * BigInt.from(8)}% với ${prey!.label}',
  };
  String get label => 'Bậc $rank · $effect';
  bool matches(Gem g) => kind == g.kind && rank == g.rank && prey == g.prey;
  List<Object?> toJson() => [kind.name, rank.toString(), prey?.name];
  factory Gem.read(dynamic json) => Gem(
    GemKind.values.byName(json[0] as String),
    BigInt.parse(json[1] as String),
    json[2] == null ? null : RobotType.values.byName(json[2] as String),
  );
}

enum Trait {
  damage('Sát thương +5%'),
  speed('Tốc đánh +5%'),
  reach('Tầm +5%'),
  armor('Sát thương lên quái có giáp +8%'),
  wounded('Sát thương khi quái còn nửa máu +8%'),
  fresh('Sát thương lên quái đầy máu +8%'),
  slow('Sát thương lên quái chậm +10%'),
  burn('Sát thương lên quái cháy +10%'),
  wing('Sát thương lên quái bay +8%'),
  crowd('Sát thương lên ký sinh +8%'),
  boss('Sát thương lên trùm +8%'),
  ground('Sát thương lên quái mặt đất +5%'),
  shield('Sát thương lên màng nhầy +10%'),
  splash('Bán kính lan +8%'),
  chill('Sức làm chậm +5%'),
  hold('Thời gian giữ chậm +10%'),
  freeze('Thời gian đóng băng +10%'),
  brittle('Hiệu lực Giòn lạnh +8%'),
  iceCycle('Hồi Đóng băng nhanh hơn 5%'),
  ramp('Tốc độ tích nhiệt +10%'),
  charge('Hiệu lực Tụ điện +10%'),
  smoke('Thời gian Khói mù +10%'),
  stun('Thời gian Giật choáng +10%'),
  mark('Mức soi +2 điểm phần trăm'),
  grip('Thời gian giữ chân +10%');

  const Trait(this.effect);
  final String effect;
}

typedef Talent = ({String name, Trait trait});
const talents = <TowerType, List<Talent>>{
  TowerType.gun: [
    (name: 'Đạn sắc', trait: Trait.damage),
    (name: 'Nạp nhanh', trait: Trait.speed),
    (name: 'Nòng dài', trait: Trait.reach),
    (name: 'Lõi thép', trait: Trait.armor),
    (name: 'Ngắm săn', trait: Trait.wounded),
    (name: 'Đạn nóng', trait: Trait.burn),
  ],
  TowerType.cannon: [
    (name: 'Đạn đặc', trait: Trait.damage),
    (name: 'Nạp dồn', trait: Trait.speed),
    (name: 'Chấn động', trait: Trait.splash),
    (name: 'Đạn phá chúa', trait: Trait.boss),
    (name: 'Mảnh vụn', trait: Trait.crowd),
    (name: 'Nứt băng', trait: Trait.slow),
  ],
  TowerType.ice: [
    (name: 'Lạnh sâu', trait: Trait.chill),
    (name: 'Lạnh dai', trait: Trait.hold),
    (name: 'Băng cứng', trait: Trait.freeze),
    (name: 'Vòi dài', trait: Trait.reach),
    (name: 'Nứt da', trait: Trait.brittle),
    (name: 'Băng sớm', trait: Trait.iceCycle),
  ],
  TowerType.antiAir: [
    (name: 'Quạt nhanh', trait: Trait.speed),
    (name: 'Cánh quạt dài', trait: Trait.reach),
    (name: 'Cắt cánh', trait: Trait.wing),
    (name: 'Luồng sát đất', trait: Trait.ground),
    (name: 'Lốc mở màn', trait: Trait.fresh),
    (name: 'Khí lạnh', trait: Trait.slow),
  ],
  TowerType.beam: [
    (name: 'Tia mạnh', trait: Trait.damage),
    (name: 'Khởi động nhanh', trait: Trait.ramp),
    (name: 'Tia soi giáp', trait: Trait.armor),
    (name: 'Tia xuyên màng', trait: Trait.shield),
    (name: 'Tia kết liễu', trait: Trait.wounded),
    (name: 'Tia đốt', trait: Trait.burn),
  ],
  TowerType.coil: [
    (name: 'Cuộn dây dày', trait: Trait.damage),
    (name: 'Phóng dồn', trait: Trait.speed),
    (name: 'Dẫn điện', trait: Trait.charge),
    (name: 'Choáng lâu', trait: Trait.stun),
    (name: 'Giật bầy', trait: Trait.crowd),
    (name: 'Tan màng', trait: Trait.shield),
  ],
  TowerType.spore: [
    (name: 'Độc mạnh', trait: Trait.damage),
    (name: 'Phun nhanh', trait: Trait.speed),
    (name: 'Phun xa', trait: Trait.reach),
    (name: 'Ăn mòn giáp', trait: Trait.armor),
    (name: 'Thấm vết thương', trait: Trait.wounded),
    (name: 'Độc lạnh', trait: Trait.slow),
  ],
  TowerType.vine: [
    (name: 'Cáp thép', trait: Trait.damage),
    (name: 'Cuốn nhanh', trait: Trait.speed),
    (name: 'Cáp dài', trait: Trait.reach),
    (name: 'Siết chúa', trait: Trait.boss),
    (name: 'Móc phủ đầu', trait: Trait.fresh),
    (name: 'Móc xé giáp', trait: Trait.armor),
  ],
  TowerType.swamp: [
    (name: 'Axit nóng', trait: Trait.damage),
    (name: 'Sủi bọt', trait: Trait.speed),
    (name: 'Bể sâu', trait: Trait.chill),
    (name: 'Đáy dính', trait: Trait.slow),
    (name: 'Mòn giáp', trait: Trait.armor),
    (name: 'Axit săn mồi', trait: Trait.wounded),
  ],
  TowerType.seer: [
    (name: 'Mắt sáng', trait: Trait.mark),
    (name: 'Đảo mắt nhanh', trait: Trait.speed),
    (name: 'Tia gắt', trait: Trait.damage),
    (name: 'Nhìn thấu trùm', trait: Trait.boss),
    (name: 'Nhìn thấu màng', trait: Trait.shield),
    (name: 'Nhìn thấu giáp', trait: Trait.armor),
  ],
  TowerType.jar: [
    (name: 'Bình đầy', trait: Trait.damage),
    (name: 'Tay thả nhanh', trait: Trait.speed),
    (name: 'Mảnh văng', trait: Trait.splash),
    (name: 'Bẫy mở màn', trait: Trait.fresh),
    (name: 'Ngấm da lạnh', trait: Trait.slow),
    (name: 'Diệt bầy', trait: Trait.crowd),
  ],
  TowerType.kennel: [
    (name: 'Hàm khỏe', trait: Trait.damage),
    (name: 'Sạc nhanh', trait: Trait.speed),
    (name: 'Cắn dai', trait: Trait.grip),
    (name: 'Cắn xuyên giáp', trait: Trait.armor),
    (name: 'Đánh hơi máu', trait: Trait.wounded),
    (name: 'Vồ trùm', trait: Trait.boss),
  ],
  TowerType.mortar: [
    (name: 'Lõi nóng', trait: Trait.damage),
    (name: 'Địa chấn', trait: Trait.splash),
    (name: 'Khói dày', trait: Trait.smoke),
    (name: 'Nhắm chúa', trait: Trait.boss),
    (name: 'Loạt mở màn', trait: Trait.fresh),
    (name: 'Đạn lạnh', trait: Trait.slow),
  ],
};
