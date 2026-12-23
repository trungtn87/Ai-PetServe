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
  film('Màng nhầy cả đàn'),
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
    'Dung nham',
    TowerType.mortar,
    TowerType.cannon,
    'Vùng cháy 3 × 3 trong 4 giây, phá 3 giáp.',
  ),
  snow(
    'Bão tuyết',
    TowerType.antiAir,
    TowerType.ice,
    'Làm chậm vùng 45% trong 3 giây, đánh mạnh Ong vò vẽ.',
  ),
  rain(
    'Mưa giông',
    TowerType.coil,
    TowerType.ice,
    'Sét lan 5 × 5, nảy thêm khi trúng bọ ướt.',
  ),
  light(
    'Quang hợp',
    TowerType.beam,
    TowerType.gun,
    'Tia xuyên cột, mỗi bọ hạ hồi 2 máu rào đá.',
  ),
  twister(
    'Lốc lửa',
    TowerType.antiAir,
    TowerType.mortar,
    'Xoáy dọc cột, đốt 8 máu/giây trong 4 giây.',
  ),
  grove(
    'Rừng đá',
    TowerType.cannon,
    TowerType.gun,
    'Gai đá chặn đường 4 giây, làm chậm 50% và gây sát thương.',
  ),
  toxicCloud(
    'Khí độc',
    TowerType.spore,
    TowerType.antiAir,
    'Mây trôi dọc cột, thêm 2 lớp độc mỗi giây.',
  ),
  toxicSwamp(
    'Đầm độc',
    TowerType.swamp,
    TowerType.spore,
    'Bùn thêm 1 lớp độc mỗi giây.',
  ),
  thornPoison(
    'Gai độc',
    TowerType.gun,
    TowerType.spore,
    'Gai bắn nhanh, mỗi gai thêm 1 lớp độc.',
  );

  const Fusion(this.label, this.base, this.other, this.effect);
  final String label, effect;
  final TowerType base, other;
  String get pair => '${base.element.label} + ${other.element.label}';
  int get cost => base.cost;
  static const price = 1500;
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
  armor('Sát thương lên bọ có giáp +8%'),
  wounded('Sát thương khi bọ còn nửa máu +8%'),
  fresh('Sát thương lên bọ đầy máu +8%'),
  slow('Sát thương lên bọ chậm +10%'),
  burn('Sát thương lên bọ cháy +10%'),
  wing('Sát thương lên ong +8%'),
  crowd('Sát thương lên muỗi +8%'),
  boss('Sát thương lên Kiến chúa +8%'),
  ground('Sát thương lên bọ mặt đất +5%'),
  shield('Sát thương lên màng nhầy +10%'),
  splash('Bán kính lan +8%'),
  chill('Sức làm chậm +5%'),
  hold('Thời gian giữ chậm +10%'),
  freeze('Thời gian đóng băng +10%'),
  brittle('Hiệu lực Giá buốt +8%'),
  iceCycle('Hồi Đóng băng nhanh hơn 5%'),
  ramp('Tốc độ tích nắng +10%'),
  charge('Hiệu lực Tích sấm +10%'),
  smoke('Thời gian Tro bụi +10%'),
  stun('Thời gian Sấm rền +10%');

  const Trait(this.effect);
  final String effect;
}

typedef Talent = ({String name, Trait trait});
const talents = <TowerType, List<Talent>>{
  TowerType.gun: [
    (name: 'Gai sắc', trait: Trait.damage),
    (name: 'Lá bật', trait: Trait.speed),
    (name: 'Rễ dài', trait: Trait.reach),
    (name: 'Gai thép', trait: Trait.armor),
    (name: 'Chồi săn', trait: Trait.wounded),
    (name: 'Gai than', trait: Trait.burn),
  ],
  TowerType.cannon: [
    (name: 'Đá nặng', trait: Trait.damage),
    (name: 'Dốc cao', trait: Trait.speed),
    (name: 'Chấn động', trait: Trait.splash),
    (name: 'Đá tảng', trait: Trait.boss),
    (name: 'Đá vụn mịn', trait: Trait.crowd),
    (name: 'Nứt băng', trait: Trait.slow),
  ],
  TowerType.ice: [
    (name: 'Sương sâu', trait: Trait.chill),
    (name: 'Lạnh dai', trait: Trait.hold),
    (name: 'Băng cứng', trait: Trait.freeze),
    (name: 'Sương mỏng', trait: Trait.reach),
    (name: 'Nứt vỏ', trait: Trait.brittle),
    (name: 'Băng sớm', trait: Trait.iceCycle),
  ],
  TowerType.antiAir: [
    (name: 'Gió giật', trait: Trait.speed),
    (name: 'Đón gió', trait: Trait.reach),
    (name: 'Cắt cánh', trait: Trait.wing),
    (name: 'Gió sát đất', trait: Trait.ground),
    (name: 'Lốc mở màn', trait: Trait.fresh),
    (name: 'Gió buốt', trait: Trait.slow),
  ],
  TowerType.beam: [
    (name: 'Nắng trưa', trait: Trait.damage),
    (name: 'Bình minh', trait: Trait.ramp),
    (name: 'Nắng soi', trait: Trait.armor),
    (name: 'Nắng xuyên', trait: Trait.shield),
    (name: 'Hoàng hôn', trait: Trait.wounded),
    (name: 'Nắng cháy', trait: Trait.burn),
  ],
  TowerType.coil: [
    (name: 'Mây dày', trait: Trait.damage),
    (name: 'Sấm dồn', trait: Trait.speed),
    (name: 'Dẫn sét', trait: Trait.charge),
    (name: 'Choáng lâu', trait: Trait.stun),
    (name: 'Sấm đàn', trait: Trait.crowd),
    (name: 'Tan màng', trait: Trait.shield),
  ],
  TowerType.spore: [
    (name: 'Nọc tím', trait: Trait.damage),
    (name: 'Nấm bung', trait: Trait.speed),
    (name: 'Bụi nhẹ', trait: Trait.reach),
    (name: 'Mốc vỏ', trait: Trait.armor),
    (name: 'Nấm ký sinh', trait: Trait.wounded),
    (name: 'Nấm lạnh', trait: Trait.slow),
  ],
  TowerType.vine: [
    (name: 'Thân gai', trait: Trait.damage),
    (name: 'Tua cuốn', trait: Trait.speed),
    (name: 'Dây dài', trait: Trait.reach),
    (name: 'Siết chúa', trait: Trait.boss),
    (name: 'Chồi đón', trait: Trait.fresh),
    (name: 'Gai móc', trait: Trait.armor),
  ],
  TowerType.swamp: [
    (name: 'Bùn nóng', trait: Trait.damage),
    (name: 'Sủi bọt', trait: Trait.speed),
    (name: 'Lầy sâu', trait: Trait.chill),
    (name: 'Cát lún', trait: Trait.slow),
    (name: 'Lún giáp', trait: Trait.armor),
    (name: 'Đầm săn', trait: Trait.wounded),
  ],
  TowerType.mortar: [
    (name: 'Lõi nóng', trait: Trait.damage),
    (name: 'Địa chấn', trait: Trait.splash),
    (name: 'Tro dày', trait: Trait.smoke),
    (name: 'Nhắm chúa', trait: Trait.boss),
    (name: 'Miệng núi', trait: Trait.fresh),
    (name: 'Nham lạnh', trait: Trait.slow),
  ],
};
