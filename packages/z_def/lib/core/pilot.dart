import 'dart:math' as math;

import 'bosses.dart';
import 'config.dart' show RobotType;
import 'rng.dart';

part 'pilot_road.dart';

/// Trận Lái máy: máy chạy ngang sát tường, tự bắn thẳng lên. Bàn rộng 7 ô,
/// cao 15,5 ô, tọa độ tính bằng ô, gốc ở góc trên bên trái.
const pilotHz = 60;
const pilotWidth = 7.0, pilotHeight = 15.5;

/// Hàng của máy và vạch tường. Quái chạm vạch là mất giáp.
const mechRow = 12.2, _line = 12.9, _entry = -1.2;

/// Giây trùm vào trận.
const bossSecond = 112;

enum MechGift {
  barrel('+1 nòng'),
  rate('Bắn nhanh +25%'),
  power('Sát thương +30%'),
  rocket('Tên lửa dò'),
  bolt('Tia sét'),
  frost('Đạn băng'),
  pierce('Đạn xuyên'),
  drone('Máy bay con'),
  heal('Vá giáp 35%'),
  shield('Khiên 40');

  const MechGift(this.label);
  final String label;
}

/// Hai món hợp nhau thì tự ghép thành sức mới, món gốc vẫn còn. Mỗi món chỉ
/// thuộc một cặp.
enum MechCombo {
  thunder(
    'Tên lửa sấm',
    'Tên lửa nổ thì sét nảy sang hai con gần đó',
    MechGift.rocket,
    MechGift.bolt,
  ),
  hail(
    'Mưa băng',
    'Cứ 5 giây băng rơi cả bàn, quái đau và chậm lại',
    MechGift.barrel,
    MechGift.frost,
  ),
  cannon(
    'Đại pháo',
    'Cứ 4 giây một phát xuyên cả cột',
    MechGift.power,
    MechGift.pierce,
  ),
  squad(
    'Phi đội',
    'Bốn máy bay con thay cho hai',
    MechGift.rate,
    MechGift.drone,
  ),
  living(
    'Giáp sống',
    'Giáp tự hồi, khiên tự dày lại',
    MechGift.heal,
    MechGift.shield,
  );

  const MechCombo(this.label, this.detail, this.first, this.second);
  final String label, detail;
  final MechGift first, second;

  static MechCombo of(MechGift g) =>
      values.firstWhere((c) => c.first == g || c.second == g);
  MechGift partner(MechGift g) => g == first ? second : first;
}

/// Quái của chế độ này. Dùng lại tranh và tên của trận thường, đồ trên đường có tranh riêng.
enum Prey {
  swarm(RobotType.swarm, hp: 14, speed: 1.5, span: .85, damage: 2),
  soldier(RobotType.soldier, hp: 46, speed: 1.25, span: 1.5, damage: 6),
  runner(RobotType.runner, hp: 30, speed: 2.3, span: 1.3, damage: 5),
  flying(RobotType.flying, hp: 42, speed: 1.5, span: 1.45, damage: 5),
  moth(RobotType.moth, hp: 46, speed: 1.2, span: 1.5, damage: 5),
  shielder(RobotType.shielder, hp: 95, speed: 1, span: 1.55, damage: 8),
  breaker(RobotType.breaker, hp: 130, speed: 1.05, span: 1.6, damage: 14),
  heavy(RobotType.heavy, hp: 360, speed: .72, span: 2.1, damage: 20),
  queen(null, hp: 5200, speed: .55, span: 4.4, damage: 60),
  crate(null, hp: 230, speed: .95, span: 1.5, damage: 0, prop: true),
  drum(null, hp: 60, speed: 1, span: 1.2, damage: 9, prop: true),
  block(null, hp: 1, speed: 1.35, span: 1.9, damage: 9, prop: true),
  thief(null, hp: 260, speed: 1.3, span: 1.5, damage: 0, prop: true),
  pod(null, hp: 1, speed: 0, span: 2.1, damage: 0, prop: true),
  egg(null, hp: 110, speed: 0, span: 1.9, damage: 0, prop: true);

  const Prey(
    this.type, {
    required this.hp,
    required this.speed,
    required this.span,
    this.prop = false,
    required this.damage,
  });
  final bool prop;
  final RobotType? type;
  final double hp, speed, span, damage;
  bool get flies => this == flying || this == moth;
}

/// Quả cối đang bay: rời máy ở nhịp [from], nổ ở nhịp [at].
class Bomb {
  Bomb(
    this.startX,
    this.x,
    this.y, {
    required this.from,
    required this.at,
    this.aim,
  });
  final double startX, y;
  double x;
  final int from, at;

  /// Quái bay lượn ngang nên quả cối bám theo.
  final PreyUnit? aim;
}

class PreyUnit {
  PreyUnit(
    this.id,
    this.kind,
    this.x,
    this.y,
    double health, {
    this.gift,
    this.elite = false,
  }) : hp = health,
       maxHp = health,
       lane = x;
  final int id;
  final Prey kind;
  final MechGift? gift;
  bool get steel => kind == Prey.block;

  /// Con to giữa ván của tầng Đầu đàn.
  final bool elite;
  final double maxHp, lane;
  double x, y, hp;
  int hitAt = -100, slow = 0, age = 0;
  double get span => kind.span * (elite && !steel ? 1.45 : 1);
  double get radius => span * .34;
  bool get boss => kind == Prey.queen;
}

class PilotShot {
  PilotShot(
    this.x,
    this.y,
    this.vx,
    this.vy,
    this.damage, {
    this.rocket = false,
    this.pierce = 0,
  });
  double x, y, vx, vy, damage;
  final bool rocket;
  int pierce;
  bool gone = false;
  PreyUnit? aim;
  // Quái đã trúng viên này, để đạn xuyên không trúng hai lần.
  late final struck = <int>{};
}

class Spit {
  Spit(this.x, this.y, this.vx, this.vy);
  double x, y;
  final double vx, vy;
  bool gone = false;
}

/// Vùng nguy hiểm của ba trùm mới: hiện vệt báo trước rồi mới đánh.
class Hazard {
  Hazard(
    this.kind,
    this.x,
    this.width, {
    required this.shown,
    required this.from,
    required this.to,
    this.sweep = 0,
    this.rock = false,
  });
  final BossKind kind;

  /// Đá rơi của tầng Mưa đá, không phải đòn của trùm.
  final bool rock;

  /// Tâm và bề rộng tính bằng ô; [sweep] là quãng tia quét đi trong lúc đánh.
  final double x, width, sweep;

  /// Nhịp hiện vệt báo, nhịp bắt đầu đánh và nhịp hết đánh.
  final int shown, from, to;
  bool struck = false;

  bool live(int tick) => tick >= from && tick < to;
  double at(int tick) =>
      x + sweep * ((tick - from) / (to - from)).clamp(0.0, 1.0);

  /// Còn quét qua cột [c] kể từ nhịp [tick] hay không.
  bool covers(double c, int tick) {
    final a = at(tick), b = x + sweep;
    return c > math.min(a, b) - width / 2 - .4 &&
        c < math.max(a, b) + width / 2 + .4;
  }
}

class PowerCell {
  PowerCell(this.x, this.y);
  final double x;
  double y;
  bool gone = false;
}

class GiftGate {
  GiftGate(this.left, this.right);
  final MechGift left, right;
  static const door = [1.9, 5.1], requiredTicks = 7 * pilotHz ~/ 2;
  final load = [0, 0];
  bool full(int i) => load[i] >= requiredTicks;
  double y = _entry;

  /// Cổng đã đi qua: 0 bên trái, 1 bên phải.
  int? taken;
}

enum SparkKind { blast, splat, bolt, struck, gift, combo, ice, pickup, roar }

typedef Spark = ({
  SparkKind kind,
  int tick,
  double x,
  double y,
  double radius,
  double toX,
  double toY,
  MechGift? gift,
  MechCombo? combo,
});

/// Sức của máy theo cấp. Cấp nào cũng tăng, không có trần.
double mechPower(int level) => 11 * math.pow(1.10, level - 1).toDouble();
int mechArmor(int level) => 100 + 8 * (level - 1);

/// Giá lên cấp kế tiếp, dừng tăng trước khi vượt số linh kiện giữ được.
int mechPrice(int level) =>
    math.min(999999999, (60 * math.pow(1.08, level - 1)).round());

/// Mỗi tầng quái khỏe hơn 18% và đánh đau thêm một phần mười sức gốc, nên
/// phải nâng gần hai cấp máy mới theo kịp một tầng.
double floorHealth(int floor) => math.pow(1.18, floor - 1).toDouble();
double floorDamage(int floor) => 1 + .1 * (floor - 1);

/// Máu quái bù cho sức của món ghép.
const comboHealth = 1.35;

/// Chạy tiếp mang theo hết món nên quái mỗi chặng trâu hơn hẳn.
double legHealth(int leg) => math.pow(4, leg).toDouble();

/// Chuỗi đang chạy: hạ trùm xong đi luôn tầng sau với đồ đang mang.
class MechChain {
  const MechChain({
    required this.floor,
    required this.leg,
    required this.rig,
    required this.gifts,
    required this.armor,
    required this.full,
  });

  /// Chặng kế tiếp sau khi thắng [run]. [full] là chuỗi còn được thưởng đủ.
  factory MechChain.after(PilotRun run, {required bool full}) => MechChain(
    floor: run.floor + 1,
    leg: run.leg + 1,
    rig: run.rig,
    gifts: [...run.gifts],
    armor: math.min(100, (run.armor / run.maxArmor * 100).ceil() + repair),
    full: full,
  );
  static const repair = 40;

  /// Tầng sắp đánh và số chặng đã thắng.
  final int floor, leg;
  final Rig rig;
  final List<MechGift> gifts;

  /// Phần trăm giáp lúc vào chặng.
  final int armor;
  final bool full;

  Set<MechCombo> get combos => {
    for (final c in MechCombo.values)
      if (gifts.contains(c.first) && gifts.contains(c.second)) c,
  };

  Map<String, dynamic> toJson() => {
    'floor': floor,
    'leg': leg,
    'rig': rig.name,
    'gifts': [for (final g in gifts) g.name],
    'armor': armor,
    'full': full,
  };

  /// Chuỗi lưu hỏng thì bỏ, không làm hỏng cả bản lưu.
  static MechChain? read(Object? data) {
    if (data is! Map<String, dynamic>) return null;
    try {
      final chain = MechChain(
        floor: data['floor'] as int,
        leg: data['leg'] as int,
        rig: Rig.values.byName(data['rig'] as String),
        gifts: [
          for (final g in data['gifts'] as List)
            MechGift.values.byName(g as String),
        ],
        armor: data['armor'] as int,
        full: data['full'] as bool,
      );
      final valid =
          chain.leg >= 1 &&
          chain.floor > chain.leg &&
          chain.armor >= 1 &&
          chain.armor <= 100;
      return valid ? chain : null;
    } on Object {
      return null;
    }
  }
}

/// Bốn máy chiến đấu, chung một cấp. Ba máy sau mở bằng lõi trùm.
enum Rig {
  gun('Máy súng', 'Bắn thẳng, đều tay', force: 1),
  ray('Máy tia', 'Tia xuyên cả cột', core: BossKind.eye, force: 1.12),
  mortar(
    'Máy cối',
    'Tự ném vào chỗ đông nhất',
    core: BossKind.giant,
    force: 5.2,
  ),
  fire(
    'Máy lửa',
    'Lửa xòe rộng, gần thì đau hơn',
    core: BossKind.hound,
    force: 1.8,
  );

  const Rig(this.label, this.tip, {this.core, required this.force});
  final String label, tip;

  /// Trùm phải hạ để có lõi mở máy. Null là có sẵn.
  final BossKind? core;

  /// Hệ số sức để bốn máy ngang nhau.
  final double force;
  static const price = 300;
}

/// Luật riêng của tầng, từ Tầng 3.
enum FloorRule {
  none('', ''),
  swarm('Bầy đàn', 'Nhiều bầy nhỏ và quái chạy nhanh.'),
  air('Không quân', 'Nhiều quái bay.', Rig.gun),
  armor('Bọc thép', 'Nhiều quái dày giáp.', Rig.ray),
  hail('Mưa đá', 'Đá rơi có vệt báo trước, nhớ né.'),
  gates('Nhiều cổng', 'Cổng nâng cấp ra dày hơn, quái trâu hơn.', Rig.mortar),
  elite('Đầu đàn', 'Có cảnh quái đầu đàn.', Rig.fire);

  const FloorRule(this.label, this.tip, [this.suits]);
  final String label, tip;

  /// Máy hợp nhất với luật này, đo bằng PilotBot. Null là máy nào cũng như
  /// nhau.
  final Rig? suits;

  static FloorRule of(int floor) =>
      floor < 3 ? none : values[1 + (floor - 3) % 6];

  /// Loài ra nhiều hơn ở giây [t].
  List<Prey> theme(double t) => switch (this) {
    swarm => const [Prey.swarm, Prey.swarm, Prey.runner],
    air => const [Prey.flying, Prey.flying, Prey.moth],
    armor => [Prey.shielder, if (t > 20) Prey.breaker, if (t > 40) Prey.heavy],
    _ => const [],
  };
}

class PilotRun {
  PilotRun({
    required this.floor,
    required this.level,
    required int seed,
    this.rig = Rig.gun,
    this.leg = 0,
    this.rank,
    FloorRule? rule,
  }) : rule = rule ?? FloorRule.of(floor),
       _rng = SeededRng(seed ^ (floor * 7919)),
       maxArmor = mechArmor(level).toDouble(),
       armor = mechArmor(level).toDouble() {
    script = Scene.pick(this.rule, _rng);
  }
  late final List<Scene> script;
  double _spot = pilotWidth / 2;
  int _since = 0, boxes = 0;
  int get rewardKills => kills + (rank == null ? 20 : 10) * boxes;

  factory PilotRun.hunt({
    required int rank,
    required int level,
    required int seed,
    Rig rig = Rig.gun,
  }) {
    RangeError.checkValueInInterval(rank, 1, 10, 'rank');
    return PilotRun(
      floor: rank * 4,
      level: level,
      seed: seed,
      rig: rig,
      rule: FloorRule.none,
      rank: rank,
    )..gifts.addAll([MechGift.power, MechGift.barrel, MechGift.rate]);
  }
  final int? rank;
  int felled = 0, _passedTicks = 0, _intermission = 0;
  int get arena => rank == null ? floor : math.min(4, felled + 1);
  int get roadSeconds => rank == null ? bossSecond : 16;
  double get totalSeconds => (_passedTicks + tick) / pilotHz;
  bool get resting => _intermission > 0;
  void _nextArena() {
    _passedTicks += tick;
    tick = _since = 0;
    _spot = x;
    bossAt = null;
    armed = raging = false;
    shield = 0;
    armor = math.min(maxArmor, armor + maxArmor * (rank! >= 7 ? .15 : .3));
    combo = 0;
    comboAt = -1000;
    hurtAt = firedAt = cannonAt = -100;
    sparks.clear();
    _load = 0;
  }

  /// Chặng kế tiếp của một chuỗi: mang theo món và phần giáp còn lại.
  factory PilotRun.follow(
    MechChain chain, {
    required int level,
    required int seed,
  }) {
    final run = PilotRun(
      floor: chain.floor,
      level: level,
      seed: seed,
      rig: chain.rig,
      leg: chain.leg,
    )..gifts.addAll(chain.gifts);
    return run..armor = run.maxArmor * chain.armor / 100;
  }
  final int floor, level;

  /// Số chặng đã thắng trước ván này trong cùng một chuỗi.
  final int leg;
  final Rig rig;
  final FloorRule rule;

  /// Trùm cuối ván, theo khu của tầng.
  BossKind get bossKind => BossKind.at(arena - 1);
  final double maxArmor;
  final SeededRng _rng;

  int tick = 0, kills = 0, charge = 0, surge = 0, surges = 0;
  double armor, shield = 0;
  bool won = false, lost = false;

  double x = pilotWidth / 2, velocity = 0;
  double _target = pilotWidth / 2;
  double get target => _target;
  set target(double value) => _target = value.clamp(_left, _right);
  static const _left = .75, _right = pilotWidth - .75;

  final prey = <PreyUnit>[];
  final shots = <PilotShot>[];
  final spits = <Spit>[];
  final cells = <PowerCell>[];
  final hazards = <Hazard>[];
  final gates = <GiftGate>[];
  final bombs = <Bomb>[];
  final sparks = <Spark>[];
  final gifts = <MechGift>[];
  int firedAt = -100, hurtAt = -100;

  /// Số quái hạ liền nhau, chỉ để hiện chữ.
  int combo = 0, comboAt = -1000;
  int? bossAt;
  int _id = 0;
  bool armed = false, raging = false;
  double get rageAt => rank == 10
      ? 1
      : (rank ?? 0) >= 4
      ? .75
      : .5;
  bool podAlive(int side) =>
      prey.any((q) => q.kind == Prey.pod && q.lane == side && q.hp > 0);

  bool get over => won || lost;
  double get seconds => tick / pilotHz;
  int count(MechGift g) => gifts.where((e) => e == g).length;
  bool has(MechCombo c) => gifts.contains(c.first) && gifts.contains(c.second);

  /// Món ghép sẽ có ngay nếu nhận thêm [g].
  MechCombo? completes(MechGift g) {
    final c = MechCombo.of(g);
    return !gifts.contains(g) && gifts.contains(c.partner(g)) ? c : null;
  }

  /// Nhịp và cột của phát Đại pháo gần nhất, để vẽ.
  int cannonAt = -100;
  double cannonX = 0;

  /// Hình của máy lớn dần trong ván.
  int get stage => switch (gifts.length) {
    < 3 => 1,
    < 6 => 2,
    _ => 3,
  };
  PreyUnit? get boss => prey.where((e) => e.boss).firstOrNull;
  double get damage => mechPower(level) * (1 + .3 * count(MechGift.power));

  bool _every(double seconds, [double shift = 0]) {
    final period = (seconds * pilotHz).round();
    return tick % period == (shift * pilotHz).round() % period;
  }

  void _spark(
    SparkKind kind,
    double x,
    double y, {
    double radius = 1,
    double toX = 0,
    double toY = 0,
    MechGift? gift,
    MechCombo? combo,
  }) => sparks.add((
    kind: kind,
    tick: tick,
    x: x,
    y: y,
    radius: radius,
    toX: toX,
    toY: toY,
    gift: gift,
    combo: combo,
  ));

  void step() {
    if (over) return;
    if (resting) {
      settle();
      if (--_intermission == 0) _nextArena();
      return;
    }
    tick++;
    _drive();
    _arrive();
    _advance();
    _collect();
    _fire();
    _fly();
    sparks.removeWhere((s) => tick - s.tick > sparkTicks);
    if (armor <= 0) lost = true;
  }

  /// Sau khi ngã ngũ chỉ còn hiệu ứng chạy nốt, trận không đổi nữa.
  void settle() {
    tick++;
    sparks.removeWhere((s) => tick - s.tick > sparkTicks);
  }

  /// Số nhịp một hiệu ứng còn được giữ lại để vẽ.
  static const sparkTicks = 44;

  void _drive() {
    const top = 14.0;
    final want = ((_target - x) * 14).clamp(-top, top);
    velocity += (want - velocity) * .35;
    x = (x + velocity / pilotHz).clamp(_left, _right);
  }

  void _spawn(Prey kind, double x, [double behind = 0]) => prey.add(
    PreyUnit(
      _id++,
      kind,
      x.clamp(.6, pilotWidth - .6),
      _entry - behind,
      _health(kind),
    ),
  );

  double _health(Prey kind) =>
      kind.hp *
      floorHealth(floor) *
      comboHealth *
      legHealth(leg) *
      switch (rule) {
        FloorRule.gates => 1.4,
        FloorRule.swarm => 1.35,
        _ => 1,
      } *
      (.68 * math.pow(1.7, rank == null ? seconds / sceneSeconds : felled));

  double _column() => .8 + _rng.nextDouble() * 5.4;

  void _arrive() {
    if (bossAt != null) {
      if (_every(4)) {
        for (var i = 0; i < 4; i++) {
          _spawn(Prey.swarm, _column(), _rng.nextDouble());
        }
      }
      return;
    }
    if (tick >= roadSeconds * pilotHz) {
      bossAt = tick;
      prey.add(
        PreyUnit(
          _id++,
          Prey.queen,
          pilotWidth / 2,
          -3,
          Prey.queen.hp *
              floorHealth(floor) *
              comboHealth *
              legHealth(leg) *
              (rank == null
                  ? (floor == 1 ? 1 : 1.2)
                  : .8 * math.pow(1.5, felled)),
        ),
      );
      return;
    }
    _road();
  }

  MechGift _loot() {
    final pool = [...MechGift.values];
    if (armor > maxArmor * .8) pool.remove(MechGift.heal);
    for (final g in [MechGift.pierce, MechGift.frost]) {
      if (count(g) >= 2) pool.remove(g);
    }
    return pool[_rng.nextInt(pool.length)];
  }

  void _offer() {
    final pool = [...MechGift.values];
    _rng.shuffle(pool);
    // Không mời thứ gần như vô dụng lúc này.
    if (armor > maxArmor * .8 && completes(MechGift.heal) == null) {
      pool.remove(MechGift.heal);
    }
    for (final g in [MechGift.pierce, MechGift.frost]) {
      if (count(g) >= 2) pool.remove(g);
    }
    // Có một nửa cặp thì nửa kia ra nhiều hơn.
    final half = pool.where((g) => completes(g) != null).firstOrNull;
    if (half != null && _rng.nextInt(2) == 0) {
      pool
        ..remove(half)
        ..insert(_rng.nextInt(2), half);
    }
    gates.add(GiftGate(pool[0], pool[1]));
  }

  void _advance() {
    // Trứng và bộ phận mới sinh bắt đầu di chuyển ở nhịp sau.
    for (int i = 0, n = prey.length; i < n; i++) {
      final e = prey[i];
      if (e.kind == Prey.pod) continue;
      if (e.kind == Prey.egg) {
        _hatch(e);
        continue;
      }
      var speed = e.kind.speed;
      if (e.slow > 0) {
        e.slow--;
        speed *= .55;
      }
      if (e.kind == Prey.thief) {
        speed = _flee(e);
      } else if (e.boss) {
        speed = _queen(e);
        if (raging &&
            bossKind == BossKind.queen &&
            (tick - bossAt!) % (8 * pilotHz) == 0) {
          _lay(e);
        }
      } else if (e.kind.flies) {
        e.x = (e.lane + math.sin(tick / 32 + e.id) * .6).clamp(
          .5,
          pilotWidth - .5,
        );
      }
      if (e.kind == Prey.moth &&
          (tick + e.id * 34) % (3 * pilotHz) == 0 &&
          e.y > 0 &&
          e.y < 8) {
        spits.add(Spit(e.x, e.y + .4, 0, 3.2));
      }
      e.y += speed / pilotHz;
      final dx = e.x - x, dy = e.y - mechRow, reach = e.radius + .42;
      final wall = e.y > _line;
      if (!wall && dx * dx + dy * dy >= reach * reach) continue;
      if (wall && e.kind.prop) {
        e.hp = 0;
        continue;
      }
      if (e.steel && e.elite) {
        _hurt(maxArmor * .4 / floorDamage(floor));
      } else if (e.kind.damage > 0) {
        _hurt(e.kind.damage * (wall ? 1.5 : 1.2));
      }
      if (e.boss) {
        e.y -= 2;
      } else {
        e.hp = 0;
        _spark(SparkKind.splat, e.x, e.y, radius: e.radius);
      }
    }
    prey.removeWhere((e) => e.hp <= 0);
    for (final s in spits) {
      s.x += s.vx / pilotHz;
      s.y += s.vy / pilotHz;
      final dx = s.x - x, dy = s.y - mechRow;
      if (dx * dx + dy * dy < .265) {
        _hurt(11);
        s.gone = true;
        _spark(SparkKind.struck, x, mechRow);
      }
    }
    for (final h in hazards) {
      if (h.struck || !h.live(tick)) continue;
      if ((h.at(tick) - x).abs() >= h.width / 2 + .4) continue;
      h.struck = true;
      _hurt(
        h.rock
            ? 6
            : bossKind == BossKind.hound
            ? 12
            : raging && bossKind == BossKind.eye
            ? 11
            : 16,
      );
      _spark(SparkKind.struck, x, mechRow);
    }
    hazards.removeWhere((h) => tick >= h.to);
    spits.removeWhere(
      (s) => s.gone || s.y > pilotHeight || s.x < -.5 || s.x > pilotWidth + .5,
    );
  }

  double _queen(PreyUnit e) {
    final since = tick - bossAt!;
    e.x = pilotWidth / 2 + math.sin(since / 76) * 1.5;
    _guard(e);
    if (bossKind != BossKind.queen) {
      if (e.y > 2) _bossMove(e, since);
    } else if (e.y > 2 && _every(2)) {
      switch ((tick ~/ (2 * pilotHz)) % 3) {
        case 0:
          for (var i = -3; i <= 3; i++) {
            spits.add(Spit(e.x, e.y + 1.2, i * .75, 3));
          }
        case 1:
          for (var i = -1; i <= 1; i++) {
            spits.add(Spit(e.x + i * .7, e.y + 1.2, (x - e.x) * .28, 3.4));
          }
        default:
          for (var i = 0; i < 4; i++) {
            spits.add(
              Spit(.9 + i * 1.75 + _rng.nextDouble() * .4, e.y + .2, 0, 3),
            );
          }
      }
      _spark(SparkKind.roar, e.x, e.y);
    }
    if (e.y < 2.6) return 1.4;
    // Quá 48 giây chưa hạ được thì trùm tiến xuống, ván không kéo dài mãi.
    return since > 48 * pilotHz ? .9 : 0;
  }

  /// Cứ 4 giây một chiêu lớn có vệt báo, xen giữa là một loạt đạn thưa.
  void _bossMove(PreyUnit e, int since) {
    if (_every(4)) {
      _threaten(e);
      _spark(SparkKind.roar, e.x, e.y);
    } else if (_every(4, 2)) {
      for (var i = -2; i <= 2; i++) {
        spits.add(Spit(e.x + i * .3, e.y + 1.2, i * .85, 3));
      }
      _spark(SparkKind.roar, e.x, e.y);
    }
  }

  void _threaten(PreyUnit e) {
    void add(
      double x,
      double width, {
      required double wait,
      required double last,
      double sweep = 0,
      double delay = 0,
    }) => hazards.add(
      Hazard(
        bossKind,
        x,
        width,
        shown: tick + (delay * pilotHz).round(),
        from: tick + ((delay + wait) * pilotHz).round(),
        to: tick + ((delay + wait + last) * pilotHz).round(),
        sweep: sweep,
      ),
    );
    switch (bossKind) {
      // Tia quét từ một mép vào quá giữa, chừa phần bàn bên kia.
      case BossKind.eye:
        final left = x < pilotWidth / 2;
        add(
          left ? .3 : pilotWidth - .3,
          .9,
          wait: 1.1,
          last: 1.2,
          sweep: left ? 3.7 : -3.7,
        );
        if (raging) {
          add(
            left ? pilotWidth - .3 : .3,
            .9,
            wait: 1,
            last: 1.1,
            delay: 1.8,
            sweep: left ? -3.7 : 3.7,
          );
        }
      // Hai tay đập hai bên, chừa một khe.
      case BossKind.giant:
        final gap = 1.3 + _rng.nextDouble() * 4.4;
        const half = 1.0;
        add((gap - half) / 2, gap - half, wait: 1.3, last: .25);
        add(
          (gap + half + pilotWidth) / 2,
          pilotWidth - gap - half,
          wait: 1.3,
          last: .25,
        );
        // Ba luồng lửa rơi lần lượt, luồng nào cũng nhắm gần chỗ máy đứng.
        if (raging) {
          add(
            gap > pilotWidth / 2 ? 1.2 : 5.8,
            1.7,
            wait: 1.3,
            last: 1.2,
            delay: .6,
          );
        }
      case BossKind.hound:
        final columns = [1.2, 3.5, 5.8];
        _rng.shuffle(columns);
        if (raging) columns.addAll([columns[1], columns[0]]);
        for (final (i, c) in columns.indexed) {
          add(c, 1.5, wait: .9, last: .4, delay: i * (raging ? .6 : .8));
        }
      case BossKind.queen:
        break;
    }
  }

  void _collect() {
    for (final c in cells) {
      c.y += 3 / pilotHz;
      if ((c.x - x).abs() >= .75 || (c.y - 12.1).abs() >= .6) continue;
      c.gone = true;
      armor = math.min(maxArmor, armor + 2);
      _spark(SparkKind.pickup, x, mechRow);
      if (++charge < 5) continue;
      charge = 0;
      surge = 6 * pilotHz;
      surges++;
    }
    cells.removeWhere((c) => c.gone || c.y > pilotHeight);
    if (surge > 0) surge--;
    for (final g in gates) {
      g.y += 2.1 / pilotHz;
      if (g.taken != null || g.y < 12.1) continue;
      g.taken = x < pilotWidth / 2 ? 0 : 1;
      final gift = g.taken == 0 ? g.left : g.right;
      _take(gift, x, mechRow);
      if (g.full(g.taken!)) _take(gift, x, mechRow);
    }
    gates.removeWhere((g) => g.y > pilotHeight + 1);
  }

  void _take(MechGift gift, double x, double y) {
    final combo = completes(gift);
    gifts.add(gift);
    if (gift == MechGift.heal) {
      armor = math.min(maxArmor, armor + maxArmor * .35);
    }
    if (gift == MechGift.shield) shield += 40;
    _spark(SparkKind.gift, x, y, gift: gift);
    if (combo != null) _spark(SparkKind.combo, x, y, combo: combo);
  }

  // Phần lẻ của nhịp bắn, để cộng tốc bắn không bị làm tròn mất.
  double _load = 0;

  void _fire() {
    final power = damage, main = power * _charge();
    switch (rig) {
      case Rig.gun:
        _gun(main * 1.3);
      case Rig.ray:
        _ray(main);
      case Rig.mortar:
        _mortar(main);
      case Rig.fire:
        _flame(main);
    }
    _combine(power);
    final drones = count(MechGift.drone);
    if (drones > 0 && _every(7 / 30)) {
      for (var i = 0; i < flock; i++) {
        shots.add(
          PilotShot(
            x + droneAt(i),
            11.6,
            0,
            -14,
            power * .55 * (1 + .6 * math.max(0, drones - 2)),
          ),
        );
      }
    }
    final rockets = count(MechGift.rocket);
    if (rockets > 0 && _every(1.5) && prey.any((e) => !e.steel && e.y > 0)) {
      for (var i = 0; i <= rockets; i++) {
        final side = i.isEven ? 1 : -1;
        shots.add(
          PilotShot(
            x + side * .5,
            11.4,
            side * (2.0 + i),
            -5,
            power * 3.2,
            rocket: true,
          ),
        );
      }
    }
    final bolts = count(MechGift.bolt);
    if (bolts > 0 && _every(2)) {
      final near = prey.where((e) => !e.steel && e.y > .2).toList()
        ..sort((a, b) => b.y.compareTo(a.y));
      var fromX = x, fromY = 11.0;
      for (final e in near.take(2 + 2 * bolts)) {
        _spark(SparkKind.bolt, fromX, fromY, toX: e.x, toY: e.y);
        _hit(e, power * 2.4);
        fromX = e.x;
        fromY = e.y;
      }
    }
  }

  /// Số máy bay con đang bay kèm và chỗ của từng chiếc so với máy.
  int get flock =>
      has(MechCombo.squad) ? 4 : math.min(2, count(MechGift.drone));
  static double droneAt(int i) => const [1.15, -1.15, 1.95, -1.95][i];

  /// Nửa bề rộng phát Đại pháo.
  static const cannonHalf = .9;

  /// Ba món ghép tự đánh theo nhịp. Tên lửa sấm nằm ở chỗ tên lửa nổ, Phi đội
  /// ở số máy bay con.
  void _combine(double power) {
    if (has(MechCombo.hail) && _every(5)) {
      for (final e in prey) {
        if (e.hp <= 0 || e.y < .2) continue;
        _spark(SparkKind.ice, e.x, e.y, radius: e.radius);
        e.slow = math.max(e.slow, 150);
        _hit(e, power * 1.8);
      }
    }
    if (has(MechCombo.cannon) && _every(4)) {
      cannonAt = tick;
      cannonX = x;
      for (final e in prey) {
        if (e.hp <= 0 || e.y < 0 || e.y > mechRow) continue;
        if ((e.x - x).abs() > cannonHalf + e.radius * .6) continue;
        _hit(e, power * 15);
      }
    }
    if (has(MechCombo.living) && _every(1)) {
      armor = math.min(maxArmor, armor + maxArmor * .003);
      if (shield < 40) shield = math.min(40, shield + 2);
    }
  }

  /// Sét nảy từ chỗ tên lửa nổ sang hai con gần nhất.
  void _leap(PreyUnit from, double damage) {
    double far(PreyUnit e) => (e.x - from.x).abs() + (e.y - from.y).abs();
    final near =
        prey
            .where(
              (e) =>
                  !e.steel && e.hp > 0 && e != from && e.y > -.2 && far(e) < 2,
            )
            .toList()
          ..sort((a, b) => far(a).compareTo(far(b)));
    for (final e in near.take(2)) {
      _spark(SparkKind.bolt, from.x, from.y, toX: e.x, toY: e.y);
      _hit(e, damage);
    }
  }

  double get _quick => (1 + .25 * count(MechGift.rate)) * (surge > 0 ? 2 : 1);

  void _gun(double power) {
    _load += 8.1 / pilotHz * _quick;
    if (_load >= 1) {
      _load -= 1;
      firedAt = tick;
      final n = 2 + count(MechGift.barrel);
      final gap = n <= 3 ? .3 : .22, fan = n <= 3 ? .05 : .22;
      for (var i = 0; i < n; i++) {
        final o = i - (n - 1) / 2;
        shots.add(
          PilotShot(
            x + o * gap,
            11.1,
            o * fan,
            -15,
            power * 2 / (n * .45 + 1.1),
            pierce: count(MechGift.pierce),
          ),
        );
      }
    }
  }

  void _chill(PreyUnit e) {
    final frost = count(MechGift.frost);
    if (frost > 0) e.slow = 40 + 40 * frost;
  }

  /// Nửa bề rộng của tia.
  double get rayHalf => .28 + .09 * (2 + count(MechGift.barrel));

  /// Tia liên tục, xuyên cả cột. Con đứng sau chịu nhẹ dần.
  void _ray(double power) {
    if (tick % 6 != 0) return;
    firedAt = tick;
    final hit =
        prey
            .where(
              (e) =>
                  e.hp > 0 &&
                  e.y > -.3 &&
                  e.y < 11.6 &&
                  (e.x - x).abs() < rayHalf + e.radius,
            )
            .toList()
          ..sort((a, b) => b.y.compareTo(a.y));
    final keep = .8 + .08 * count(MechGift.pierce);
    var part = Rig.ray.force * _quick * (1 + .13 * count(MechGift.barrel));
    for (final e in hit) {
      if (e.steel) break;
      // Quái bay lượn ra vào mép tia nên chịu nhẹ hơn.
      _hit(e, power * part * (e.kind.flies ? .75 : 1));
      _chill(e);
      part *= keep;
    }
  }

  /// Bề rộng vụ nổ của quả cối.
  double get bombReach => 1.25 + .15 * count(MechGift.pierce);

  /// Tầm ném hai bên. Hẹp hơn nửa bàn nên đứng yên là lọt quái ở mép.
  static const mortarReach = 1.1;

  /// Cối tự ném vào chỗ đông nhất trong tầm quanh máy.
  void _mortar(double power) {
    _load += _quick / pilotHz;
    if (_load >= 1) {
      _load -= 1;
      final live = prey.where((e) => !e.steel && e.hp > 0 && e.y > .2).toList();
      for (var i = 0; i < 2 + count(MechGift.barrel); i++) {
        final aim = _crowd(live, power);
        if (aim == null) break;
        firedAt = tick;
        bombs.add(
          Bomb(
            x,
            aim.x,
            aim.y + (aim.boss ? 0 : aim.kind.speed * .5),
            aim: aim.kind.flies ? aim : null,
            from: tick,
            at: tick + 30 + i * 4,
          ),
        );
      }
    }
    for (final b in bombs) {
      if (b.aim case final aim? when aim.hp > 0) b.x = aim.x;
      if (b.at != tick) continue;
      _spark(SparkKind.blast, b.x, b.y, radius: bombReach);
      for (final e in prey) {
        final dx = e.x - b.x, dy = e.y - b.y, r = bombReach + e.radius * .5;
        if (e.hp <= 0 || dx * dx + dy * dy >= r * r) continue;
        _hit(e, power * Rig.mortar.force);
        _chill(e);
      }
    }
    bombs.removeWhere((b) => b.at <= tick);
  }

  PreyUnit? _crowd(List<PreyUnit> live, double power) {
    PreyUnit? best;
    var score = 0.0;
    for (final e in live) {
      if ((e.x - x).abs() > mortarReach) continue;
      var v = 0.0;
      for (final q in live) {
        if ((q.x - e.x).abs() < 1.3 && (q.y - e.y).abs() < 1.3) {
          v += math.min(q.hp, power * Rig.mortar.force);
        }
      }
      final taken = bombs.where(
        (b) => (b.x - e.x).abs() < 1 && (b.y - e.y).abs() < 1,
      );
      v = v * (1 + e.y / 16) / (1 + taken.length);
      if (v > score) {
        score = v;
        best = e;
      }
    }
    return best;
  }

  /// Nửa bề rộng ngọn lửa ở quãng [far], từ 0 sát máy tới 1 ngoài cùng.
  double flameHalf(double far) =>
      .35 + far * (.85 + .2 * count(MechGift.barrel));

  /// Hàng xa nhất lửa với tới.
  static const flameTop = 1.6;

  /// Ba luồng lửa xòe, càng gần càng đau.
  void _flame(double power) {
    if (tick % 6 != 0) return;
    firedAt = tick;
    final part =
        Rig.fire.force *
        _quick *
        (1 + .1 * count(MechGift.barrel)) *
        (1 + .12 * count(MechGift.pierce));
    for (final e in prey) {
      if (e.hp <= 0 || e.y < flameTop || e.y > mechRow) continue;
      final far = (mechRow - e.y) / (mechRow - flameTop);
      if ((e.x - x).abs() > flameHalf(far) + e.radius * .6) continue;
      _hit(e, power * part * (1.55 - far));
      _chill(e);
    }
  }

  void _fly() {
    final frost = count(MechGift.frost);
    for (final s in shots) {
      if (s.rocket) _steer(s);
      s.x += s.vx / pilotHz;
      s.y += s.vy / pilotHz;
      if (s.y < -.6) continue;
      for (final e in prey) {
        if (e.hp <= 0 || !s.rocket && s.struck.contains(e.id)) continue;
        final dx = e.x - s.x, dy = e.y - s.y, reach = e.radius + .12;
        if (dx * dx + dy * dy >= reach * reach) continue;
        if (e.steel) {
          if (s.rocket) continue;
          s.gone = true;
        } else if (s.rocket) {
          _spark(SparkKind.blast, s.x, s.y);
          for (final q in prey) {
            final qx = q.x - s.x, qy = q.y - s.y;
            if (qx * qx + qy * qy < 1.5) {
              _hit(q, s.damage * (q == e ? 1 : .5));
            }
          }
          if (has(MechCombo.thunder)) _leap(e, s.damage);
          s.gone = true;
        } else {
          _hit(e, s.damage);
          if (frost > 0) e.slow = 40 + 40 * frost;
          s.struck.add(e.id);
          if (s.pierce-- <= 0) {
            s.gone = true;
          } else {
            s.damage *= .7;
          }
        }
        break;
      }
    }
    shots.removeWhere(
      (s) =>
          s.gone || s.y < -1 || s.y > 14 || s.x < -.6 || s.x > pilotWidth + .6,
    );
    if (prey.any((e) => e.boss && e.hp <= 0)) {
      felled++;
      won = rank == null || felled == 4;
      for (final e in prey.where((e) => e.boss)) {
        for (var i = 0; i < 8; i++) {
          _spark(
            SparkKind.blast,
            e.x + _rng.nextDouble() * 3 - 1.5,
            e.y + _rng.nextDouble() * 2 - 1,
            radius: 1.6,
          );
        }
      }
      if (!won) {
        _intermission = sparkTicks;
        prey.clear();
        hazards.clear();
        shots.clear();
        bombs.clear();
        spits.clear();
        cells.clear();
        gates.clear();
      }
    }
    prey.removeWhere((e) => e.hp <= 0);
  }

  /// Tên lửa tìm con khỏe nhất, bằng nhau thì con gần tường hơn.
  void _steer(PilotShot s) {
    if (s.aim == null || s.aim!.hp <= 0) {
      PreyUnit? best;
      for (final e in prey) {
        if (e.steel || e.hp <= 0 || e.y <= .1) continue;
        if (best == null ||
            e.maxHp > best.maxHp ||
            e.maxHp == best.maxHp && e.y > best.y) {
          best = e;
        }
      }
      s.aim = best;
    }
    final aim = s.aim;
    if (aim == null) return;
    final dx = aim.x - s.x, dy = aim.y - s.y;
    final d = math.sqrt(dx * dx + dy * dy) + .01;
    s.vx += (dx / d * 12 - s.vx) * .073;
    s.vy += (dy / d * 12 - s.vy) * .073;
  }

  void _hit(PreyUnit e, double amount) {
    if (e.steel || e.hp <= 0) return;
    if (e.boss && (podAlive(-1) || podAlive(1))) amount *= .55;
    e.hp -= amount;
    e.hitAt = tick;
    if (e.hp > 0) return;
    if (e.kind.prop) {
      _broke(e);
      return;
    }
    kills++;
    combo = tick - comboAt < pilotHz ? combo + 1 : 1;
    comboAt = tick;
    _spark(SparkKind.splat, e.x, e.y, radius: e.radius);
    final big = e.kind.hp > 40;
    if (big && kills % 4 == 0 || kills % 11 == 0) {
      cells.add(PowerCell(e.x, e.y));
    }
  }

  void _hurt(double base) {
    hurtAt = tick;
    final amount = base * floorDamage(floor);
    final blocked = math.min(shield, amount);
    shield -= blocked;
    armor = math.max(0, armor - (amount - blocked));
  }
}

/// Ba ván đầu trong ngày nhận đủ thưởng, sau đó còn một phần ba.
mixin DailyRuns {
  static const fullRuns = 3;
  String day = '';
  int runs = 0;

  static String dayOf(DateTime t) =>
      '${t.year}-${'${t.month}'.padLeft(2, '0')}-${'${t.day}'.padLeft(2, '0')}';

  /// Chỉ sang ngày mới hơn mới có lượt mới. Lùi đồng hồ thì không được thêm.
  bool _later(DateTime now) => dayOf(now).compareTo(day) > 0;
  int left(DateTime now) =>
      _later(now) ? fullRuns : math.max(0, fullRuns - runs);

  /// Ghi một ván đã chơi xong. Trả về true khi ván này được thưởng đủ.
  bool spend(DateTime now) {
    final full = left(now) > 0;
    if (_later(now)) {
      day = dayOf(now);
      runs = 0;
    }
    runs++;
    return full;
  }
}

/// Tầng, cấp máy và số ván đã nhận thưởng trong ngày.
class Hangar with DailyRuns {
  Hangar({this.floor = 1, this.level = 1});
  int floor, level;

  /// Máy đã mở bằng lõi trùm và máy đang dùng.
  final opened = <Rig>{};
  Rig rig = Rig.gun;
  bool owns(Rig r) => r.core == null || opened.contains(r);

  /// Chuỗi đang dở và số chặng thắng liền nhiều nhất.
  MechChain? chain;
  int streak = 0;
  int hunt = 0, hunted = 0;
  bool get canHunt => floor > 4;
  int get nextHunt => math.min(10, hunt + 1);
  static int recommended(int rank) => 1 + ((4 * rank - 1) * 1.7).round();
  static BossKind huntCore(int rank) => BossKind.at((rank - 1) % 4);

  static int winBonus(int floor) => 40 + 2 * floor;

  static int reward({
    required int floor,
    required int kills,
    required bool first,
    required bool full,
  }) {
    final base =
        kills * (100 + 6 * (floor - 1)) ~/ 400 + (first ? winBonus(floor) : 0);
    return full ? base : base ~/ 3;
  }

  bool get fresh =>
      hunt == 0 &&
      hunted == 0 &&
      floor == 1 &&
      level == 1 &&
      runs == 0 &&
      opened.isEmpty;
  Map<String, dynamic> toJson() => {
    'floor': floor,
    'level': level,
    if (opened.isNotEmpty) 'rigs': [for (final r in opened) r.name],
    if (rig != Rig.gun) 'rig': rig.name,
    if (runs > 0) ...{'day': day, 'runs': runs},
    if (hunt > 0) 'hunt': hunt,
    if (hunted > 0) 'hunted': hunted,
    if (streak > 0) 'streak': streak,
    'chain': ?chain?.toJson(),
  };
  void read(Map<String, dynamic> data) {
    floor = data['floor'] as int;
    level = data['level'] as int;
    day = data['day'] as String? ?? '';
    runs = data['runs'] as int? ?? 0;
    if (floor < 1 || level < 1 || runs < 0) {
      throw const FormatException('Sai máy chiến đấu');
    }
    opened.addAll(
      ((data['rigs'] as List?) ?? const []).cast<String>().map(
        Rig.values.byName,
      ),
    );
    rig = Rig.values.byName(data['rig'] as String? ?? Rig.gun.name);
    if (!owns(rig)) throw const FormatException('Chưa mở máy');
    int number(String key, int max) =>
        data[key] is int ? (data[key] as int).clamp(0, max) : 0;
    hunt = number('hunt', 10);
    hunted = hunt == 10 ? 0 : number('hunted', 3);
    streak = data['streak'] as int? ?? 0;
    if (streak < 0) throw const FormatException('Sai chuỗi tầng');
    final saved = MechChain.read(data['chain']);
    if (saved != null && saved.floor <= floor && owns(saved.rig)) {
      chain = saved;
    }
  }
}

/// Người máy lái để đo độ khó: -1 đứng yên, 0 tay mơ, 1 bình thường, 2 giỏi.
/// Dùng đúng một thứ như người chơi: chỗ ngón tay đang ở.
class PilotBot {
  PilotBot(this.run, this.skill, int seed) : _rng = SeededRng(seed);
  final PilotRun run;
  final int skill;
  final SeededRng _rng;

  static const _rank = [
    MechGift.barrel,
    MechGift.power,
    MechGift.rate,
    MechGift.rocket,
    MechGift.drone,
    MechGift.pierce,
    MechGift.bolt,
    MechGift.shield,
    MechGift.frost,
    MechGift.heal,
  ];

  void think() {
    if (skill < 0 || run.tick % const [30, 16, 6][skill] != 0) return;
    final goal = _goal();
    var to = goal == null || goal.y < .3 ? run.x : goal.x;
    final cell = run.cells.where((c) => c.y > 7).firstOrNull;
    if (skill > 0 && cell != null && (goal == null || goal.y < 10)) {
      to = cell.x;
    }
    final gate = run.gates
        .where((g) => g.taken == null && g.y > const [6, 5.5, 7][skill])
        .firstOrNull;
    final charging = run.gates
        .where((g) => g.taken == null && g.y >= .3)
        .firstOrNull;
    if (skill > 0 &&
        charging != null &&
        !run.prey.any((e) => !e.kind.prop && e.y > (skill == 2 ? 8 : 6.5))) {
      to = _side(charging);
    } else if (gate != null) {
      final side = _side(gate);
      if ((to - 3.5) * (side - 3.5) <= 0) to = side;
    }
    if (skill > 0 && _danger(to) > 0) {
      var best = double.infinity;
      final from = to;
      for (var c = .8; c <= 6.2; c += .2) {
        final v =
            _danger(c) * 4 + (c - from).abs() * .5 + (c - run.x).abs() * .4;
        if (v < best) {
          best = v;
          to = c;
        }
      }
    }
    run.target = to + (_rng.nextDouble() - .5) * const [1.1, .4, .1][skill];
  }

  double _side(GiftGate g) {
    const left = 1.9, right = 5.1;
    if (skill == 0) return g.left.index.isEven ? left : right;
    if (run.armor < run.maxArmor * .45) {
      if (g.left == MechGift.heal) return left;
      if (g.right == MechGift.heal) return right;
    }
    final a = run.completes(g.left), b = run.completes(g.right);
    if ((a == null) != (b == null)) return a != null ? left : right;
    return _rank.indexOf(g.left) < _rank.indexOf(g.right) ? left : right;
  }

  PreyUnit? _goal() {
    PreyUnit? best;
    var score = double.negativeInfinity;
    for (final e in run.prey) {
      if (e.steel || e.y < .3) continue;
      final far = (e.x - run.x).abs();
      final v = skill == 0
          ? -far
          : e.kind.prop
          ? switch (e.kind) {
              Prey.egg => 2.0,
              Prey.pod => .95,
              Prey.crate || Prey.thief => e.y < 10 ? 2.2 : 0.0,
              Prey.drum =>
                skill == 1
                    ? .1
                    : .25 *
                          run.prey
                              .where(
                                (q) =>
                                    !q.kind.prop &&
                                    math.pow(q.x - e.x, 2) +
                                            math.pow(q.y - e.y, 2) <
                                        1.9 * 1.9,
                              )
                              .length,
              _ => 0.0,
            }
          : e.boss
          ? .8
          : e.kind.damage /
                    ((12.4 - e.y) / e.kind.speed + .8) *
                    (1 + e.maxHp / 400) -
                far * .35;
      if (v > score) {
        score = v;
        best = e;
      }
    }
    return best;
  }

  double _danger(double c) {
    var v = 0.0;
    for (final h in run.hazards) {
      if (run.tick < h.shown || h.struck) continue;
      if (h.from - run.tick < .8 * pilotHz && h.covers(c, run.tick)) v += 1.5;
    }
    for (final s in run.spits) {
      final wait = (mechRow - s.y) / s.vy;
      if (wait < 0 || wait > 1.4) continue;
      if ((s.x + s.vx * wait - c).abs() < .75) v += 1;
    }
    for (final e in run.prey) {
      if (e.steel && e.y > 8.6 && (e.x - c).abs() < e.radius + .55) v += 3;
      if (!e.kind.prop &&
          !e.boss &&
          e.y > 10.4 &&
          e.hp > run.damage * 4 &&
          (e.x - c).abs() < e.radius + .5) {
        v += 1.2;
      }
    }
    return v;
  }
}
