import 'dart:math';

import 'config.dart';
import 'command.dart';
import 'herds.dart';
export 'herds.dart';
import 'evolution.dart';
import 'catalog.dart';
import 'rng.dart';
import 'pilot.dart' show Rig;
import 'progress.dart';

part 'element_combat.dart';
part 'garden.dart';
part 'missions.dart';
part 'fusion.dart';
part 'herd_battle.dart';
part 'gadgets.dart';
part 'challenge_result.dart';
part 'boss_battle.dart';
part 'mother.dart';
part 'boss_acts.dart';
part 'overtime.dart';
part 'core_battle.dart';
part 'deputy.dart';
part 'commander.dart';
part 'area.dart';
part 'specialists.dart';
part 'tactics.dart';
part 'zone_machine.dart';

enum Phase { prepare, battle, choice, rest, won, lost }

enum Order {
  start,
  build,
  sell,
  upgrade,
  move,
  aim,
  overload,
  strike,
  repair,
  emp,
  tactic,
  surge,
  more,
  call,
  steer,
  switchModule,
  fuse,
  machine,
}

typedef Command = ({
  int tick,
  Order order,
  int column,
  int argument,
  int? target,
});
typedef _SpawnPlan = ({
  int tick,
  int column,
  RobotType type,
  int group,
  int shield,
  Mutation? mutation,
});

typedef ForecastSpawn = ({int tick, int column, RobotType type, Herd? herd});

/// Dự báo theo đúng thứ tự sau khi xê dịch nhịp. Dùng luồng riêng,
/// kể cả lượt chọn cánh yếu khi nhiều cột cùng sức.
List<List<(RobotType, Herd?)>> scoutWaves(
  Scenario scenario,
  int level,
  MutationPlan plan, {
  int seed = 1,
}) {
  final rng = SeededRng(seed);
  final waves = <List<(RobotType, Herd?)>>[];
  for (final (index, raw) in scenario.waves.indexed) {
    if (scenario.herdShare == 0) {
      waves.add([for (final r in raw) (r.type, null)]);
      continue;
    }
    final sorted = <_SpawnPlan>[];
    Game._schedule(sorted, scenario, plan, waveIndex: index, rng: rng);
    final row = <(RobotType, Herd?)>[];
    for (final (i, r) in sorted.indexed) {
      row.add(
        Herd.choose(
          chapterOf(level),
          scenario.herdShare,
          index + 1,
          i + 1,
          r.type,
        ),
      );
      if (_usesWeakColumn(scenario, r)) rng.nextUint32();
    }
    waves.add(row);
  }
  return waves;
}

bool _usesWeakColumn(Scenario s, _SpawnPlan r) =>
    r.mutation == Mutation.flank ||
    (r.mutation != Mutation.scatter &&
        s.chapterName.isEmpty &&
        r.type == RobotType.runner);

class DamageLabel {
  DamageLabel(this.target, this.tick, this.amount, this.modifier);
  int modifier;
  final Robot target;
  final int tick;
  int amount;
}

typedef Shot = ({
  Fusion? fusion,
  double intensity,
  int tick,
  int from,
  int column,
  double x,
  double y,
  double radius,
  TowerType type,
});

// Tọa độ dọc tính bằng 1/1500 ô để cả tốc độ chậm 40% cũng chính xác.
const surgeCost = 250.0, surgePower = 2.5;

/// Quái đầu đàn đi chậm hơn Gã khổng lồ để kịp dồn đòn.
const leaderPace = 2 / 3;
const units = hz * 10 * 5;
const end = (wallRow - 1) * units;

class Robot {
  Robot(
    this.id,
    this.type,
    this.column, {
    this.herd,
    this.group = 0,
    this.born = 0,
    this.mutation,
    this.child = false,
    this.summoned = false,
    this.leader = false,
    int? health,
    int hpPercent = 100,
    this.step = 0,
  }) : maxHp = health ?? (type.hp * hpPercent / 100).round(),
       hp = health ?? (type.hp * hpPercent / 100).round(),
       shield = mutation == Mutation.shield ? 60000 + 10000 * step : 0;
  final Herd? herd;
  late final int originalHp = maxHp;
  late int iceBlock = herd == Herd.crab ? maxHp * 800 : 0;
  bool deathSeen = false;
  int meals = 0, wakeAt = 0, rolling = 0;
  bool revived = false, secondLink = false, enraged = false;
  Robot? partner;
  bool get prone => wakeAt > 0;
  bool get hiddenGhost => herd == Herd.ghost && wallLane > 9 && markTicks == 0;
  bool visibleTo(TowerType type) =>
      !prone &&
      (!hiddenGhost ||
          type == TowerType.seer ||
          type == TowerType.beam ||
          type == TowerType.coil);
  final Mutation? mutation;
  // Bậc mạnh của biến đổi ở chương xa, từ Chương 22.
  final int step;
  final bool child, summoned;

  /// Quái đầu đàn của đợt cuối.
  final bool leader;
  final int born;
  int get baseArmor => type.armor + (mutation == Mutation.armor ? 3 + step : 0);
  int gustUntil = 0;
  int frostTicks = 0, frost = 0;
  Tower? frostSource;
  int cracked = 0;
  int get armor =>
      max(0, openArmor - cracked - (shredded && burnTicks > 0 ? 3 : 0));
  int get openArmor => markTicks == 0 ? baseArmor : max(0, baseArmor - gap);
  bool shredded = false, charged = false;
  int netHits = 0, groundTicks = 0;

  /// Bị Tháp mắt thần soi: chịu thêm [mark] phần trăm từ mọi tháp khác.
  int mark = 0, markTicks = 0, gap = 0;
  Tower? marker;
  int get exposed => markTicks == 0
      ? 0
      : mark + (marker!.apex == Apex.verdict && hp * 2 <= maxHp ? 20 : 0);
  bool get airborne => type.flies && groundTicks == 0;
  bool wet = false;
  int smoke = 0, smokeTicks = 0, mud = 0, supportClock = 0;
  // Hàng tính từ tường. Hàng 14 ở cửa vào, hàng 1 là tường.
  int get wallLane => wallRow - distance ~/ units;
  bool get submerged =>
      !surfaced && type == RobotType.digger && wallLane <= 10 && wallLane > 3;
  int maxHp;
  final int group;
  int poisonTicks = 0, poisonClock = 0, bound = 0;
  late final poison = <({Tower source, double power})>[];
  bool surfaced = false;

  /// Tháp hạ con này, chỉ để vẽ vụ nổ đúng màu.
  TowerType? slayer;
  Robot? ahead;
  bool get head => type == RobotType.worm && ahead == null;
  int age = 0;
  int pollenAt = -100;
  // Cùng đơn vị phần nghìn máu với sát thương tích lũy.
  int shield;
  int burnTicks = 0, burnClock = 0, vulnerability = 0, slowLeft = 0;
  int burnRank = 0, brittleRank = 0;
  Tower? burning, chilling;
  bool get canRepair => burnTicks == 0;
  final int id;
  int column;
  RobotType type;
  int flashUntil = -2;
  int hp, distance = 0, frozen = 0;
  // Phần sát thương lẻ giữ theo phần nghìn máu.
  int fraction = 0, movementRemainder = 0;
  bool slowed = false, touched = false;
  int get row => min(wallRow - 1, distance ~/ units + 1);
  double get y => distance / units;
  // Cổng nhận sát thương, chốt lần đầu chạm tường.
  int? gate;
  // Đường đi trên bản đồ nhiều đường. [travel] cùng đơn vị với [distance],
  // còn hàng và cột suy ra từ quãng đã đi. Quái bay và bản đồ rộng để null.
  List<Cell>? path;
  MissionRole? role;
  int biteTicks = 0;
  int travel = 0;
  // Vị trí ngang để vẽ, null khi quái đi theo cột.
  double? side;
  // Quái bay trên bản đồ nhiều đường: cột vào và cột cổng nó nhắm tới.
  double get x => side ?? column.toDouble();
  int launch = 0;
  int? landing;

  /// Bay chéo thẳng về cổng, tới sát tường thì đã ở đúng cột cổng.
  void glide() {
    final to = landing!;
    final part = min(1.0, distance / (end - units));
    side = launch + (to - launch) * part;
    column = side!.round();
  }

  int get goal => path == null ? end : path!.length * units;

  /// Quãng còn lại tới cổng. Trên bản đồ rộng bằng số hàng còn lại.
  int get remaining =>
      path == null ? end - distance : path!.length * units - travel;

  void follow(int value) {
    if (role == MissionRole.hive) return;
    final cells = path!;
    travel = min(cells.length * units, value);
    if (travel < units ~/ 2) {
      distance = travel;
      column = cells.first.column;
      side = column.toDouble();
      return;
    }
    final along = travel - units ~/ 2;
    final i = min(cells.length - 1, along ~/ units), part = along - i * units;
    final cell = cells[i];
    final next = i + 1 < cells.length ? cells[i + 1] : null;
    final middle = cell.row * units - units ~/ 2;
    if (next == null || next.row > cell.row) {
      distance = middle + part;
      column = cell.column;
      side = column.toDouble();
    } else {
      distance = middle;
      column = part * 2 < units ? cell.column : next.column;
      side = cell.column + (next.column - cell.column) * part / units;
    }
  }

  /// Bắt đầu ngay chỗ [other] đang đứng, đi tiếp cùng đường.
  void trail(Robot other) {
    if (other.path == null) {
      distance = other.distance;
      return;
    }
    path = other.path;
    follow(other.travel);
  }

  // Cột cũ và nhịp lúc rẽ, để giao diện vẽ quái trượt sang cột mới.
  int shiftFrom = 0, shiftTick = -100;
}

class Tower {
  Tower(
    this.slot,
    this.type, {
    this.fusion,
    this.enhancements,
    this.resistance = 0,
    this.apex,
    this.refinement = 0,
    this.level = 1,
    this.ammo = 1,
    this.module,
    this.rank = 0,
    this.scale = 1,
    this.weather = Weather.clear,
    this.open = false,
    this.battleModules = false,
    this.core,
  }) : priority = switch (type) {
         TowerType.antiAir => Priority.air,
         TowerType.seer => Priority.strongest,
         _ => Priority.nearest,
       };
  // Bản đồ nhiều đường: ô giữa bàn bắn được cả phía dưới ô.
  final bool open, battleModules;
  bool get inner => open && slotRow(slot) < wallRow && !type.everyColumn;
  int get _behind => depth ~/ 3;
  // Biến thể giảm sát thương tháp. 1 khi bài không có biến thể này.
  final double scale;
  Fusion? fusion;
  TowerType? absorbed;
  Tower? gift;
  bool isGift = false, consumed = false;
  int stored = 0, pulse = 0, sinceAttack = 0;
  int mergedAt = -100, mergedFrom = 0;
  bool get paired => absorbed != null || fusion != null;
  bool get doubled => absorbed == type;
  bool get readyToFuse => battleLevel == 3 && offline == 0 && !paired;

  final Enhancements? enhancements;
  final int resistance;
  final Weather weather;

  /// Lõi trùm lắp trong tháp và nhịp đếm của nó.
  final TowerCore? core;
  int coreBeat = 0;
  int venom = 0, speedCarry = 0, pollen = 0;
  bool get fog => weather == Weather.fog && type != TowerType.beam;
  String get label =>
      fusion?.label ??
      (isGift ? 'Quà · ${type.giftName}' : pairedName(type, absorbed));
  bool has(Trait trait) => enhancements?.skills.contains(trait) ?? false;
  bool get skipsAttack =>
      venom > 0 && venom.isEven || pollen > 0 && pollen % 10 < 3;
  double get speedFactor => 1 + (enhancements?.speed ?? 0) / 100;
  double get rate => period == 0
      ? 0
      : min(
          hz.toDouble(),
          hz * (apex == Apex.rapid ? 1.4 : 1) * speedFactor / period,
        );
  double get displayDamage =>
      type.damage * factor * (type == TowerType.beam ? speedFactor : 1);
  double get reach => bottom - top + 1 + extraRange / units;
  int get extraRange =>
      (enhancements?.range ?? 0) * units ~/ 10 +
      (has(Trait.reach) ? depth * units ~/ 20 : 0);
  int affinity(Robot r) {
    if (r is BossPart) return 0;
    final own = r.type.modifier(type.element);
    return fusion == null
        ? own
        : max(own, r.type.modifier(fusion!.other.element));
  }

  Apex? apex;
  final int refinement;
  int rapidRemainder = 0, sweepClock = 0;
  int level, ammo;
  int rank;
  Module? module;
  int iceTicks = 0;
  int battleLevel = 1, charge = 0;
  int get appearance => (level - 1) ~/ 3;
  String get nextEffect => battleLevel == 1
      ? switch (type) {
          TowerType.ice => '+10 điểm % làm chậm',
          TowerType.seer => '+5 điểm % mức soi',
          _ => '+25% sát thương',
        }
      : switch (type) {
          TowerType.gun => 'Bắn cùng lúc 2 mục tiêu',
          TowerType.cannon => 'Lan rộng thêm 0,4 ô',
          TowerType.ice => 'Rộng thêm 1 cột',
          TowerType.antiAir => 'Thêm 1 lốc mỗi loạt',
          TowerType.beam => 'Tích nhiệt ×1,5',
          TowerType.coil => 'Nảy thêm 2 quái ngoài vùng',
          TowerType.mortar => 'Thêm 1 cầu lửa mỗi loạt',
          TowerType.spore || TowerType.vine => 'Thêm 2 cột tầm đánh',
          TowerType.swamp => 'Axit rộng thêm 1 cột',
          TowerType.seer => 'Soi cùng lúc 2 con',
          TowerType.jar => 'Mỗi lượt thả 2 bình',
          TowerType.kennel => 'Giữ chân thêm 1 quái',
        };
  // Tháp ghép và tháp chưa nghiên cứu module giữ giá cũ.
  double get _thirdPrice => battleModules ? 1.2 : 1.5;
  double? get upgradeCost => switch (battleLevel) {
    1 => type.cost.toDouble(),
    2 => _thirdPrice * type.cost,
    _ => null,
  };

  /// Siêu tháp: mạnh gấp [surgePower] tới hết trận.
  bool surged = false;
  String get surgeEffect => switch (type) {
    TowerType.ice => 'Làm chậm thêm 20 điểm % tới hết trận',
    TowerType.seer => 'Sát thương ×2,5 và soi thêm 30 điểm % tới hết trận',
    _ => 'Sát thương ×2,5 tới hết trận',
  };
  double get refund =>
      type.cost * (battleLevel == 3 ? 1 + _thirdPrice / 2 : battleLevel / 2);
  int get mudStrength {
    final slow =
        30 +
        (module == Module.bog ? 3 * rank : 0) +
        (apex == Apex.mire ? 15 : 0);
    return (slow * (has(Trait.chill) ? 1.05 : 1)).round();
  }

  /// Mức soi của Tháp mắt thần, phần trăm sát thương cộng thêm.
  int get sight =>
      min(
        90,
        24 +
            level +
            2 * (ammo - 1) +
            refinement +
            (module == Module.lens ? 1 + 3 * rank : 0) +
            (battleLevel >= 2 ? 5 : 0) +
            (has(Trait.mark) ? 2 : 0),
      ) +
      (surged ? 30 : 0) +
      (doubled ? 12 : 0);

  /// Số bình để dành của Máy thả bình độc.
  int get stock => apex == Apex.stock ? 6 : 3;

  /// Số quái chó máy giữ được và thời gian giữ.
  int get jaws => 3 + (apex == Apex.pack ? 2 : 0) + (battleLevel == 3 ? 1 : 0);
  double get gripSeconds =>
      3 *
      (module == Module.packCell ? 1 + .15 * rank : 1) *
      (has(Trait.grip) ? 1.1 : 1);

  double get bindSeconds =>
      1.5 *
      (module == Module.knot ? 1 + .1 * rank : 1) *
      (apex == Apex.bind ? 1.4 : 1);

  int get width => type == TowerType.ice
      ? (level >= 6 ? 5 : 3) + (battleLevel == 3 ? 1 : 0)
      : type.width +
            (type == TowerType.swamp
                ? (weather == Weather.rain ? 1 : 0) +
                      (apex == Apex.marsh ? 2 : 0) +
                      (battleLevel == 3 ? 1 : 0)
                : (type == TowerType.spore || type == TowerType.vine) &&
                      battleLevel == 3
                ? 2
                : 0);
  // Với bề rộng chẵn, ưu tiên thêm cột về phía giữa bàn.
  int get left =>
      type.everyColumn ? 1 : column - (width - (column < 4 ? 1 : 0)) ~/ 2;
  int get right => left + width - 1;
  // Ô giữa bàn (Rãnh axit) dời tầm lên theo hàng của ô, vẫn bắn tới hàng
  // ngay dưới ô. Súng cối lửa và các ô trên tường giữ tầm cũ.
  int get forward => type.everyColumn || slotRow(slot) >= wallRow - 1
      ? 0
      : wallRow - 1 - slotRow(slot);
  int get top => max(
    1,
    (inner
            ? slotRow(slot) - depth + 1 + _behind
            : (type == TowerType.mortar ? 1 : wallRow - depth) - forward) +
        (fog ? 1 : 0),
  );
  int get bottom => inner
      ? min(wallRow - 1, slotRow(slot) + _behind)
      : (apex == Apex.range ? 10 : type.lastRow) - forward;
  int firedAt = -100;
  int comboUntil = 0;
  int get depth =>
      type.depth +
      (module == Module.spores ? rank : 0) +
      ((type == TowerType.gun || type == TowerType.ice) ? ammo - 1 : 0);
  int get period => switch (type) {
    TowerType.cannon when apex == Apex.heavy =>
      ((type.period - 3 * (ammo - 1)) * 5 / 4).round(),
    TowerType.spore when fusion == Fusion.toxicCloud => 4 * hz,
    TowerType.cannon ||
    TowerType.mortar ||
    TowerType.spore ||
    TowerType.vine => type.period - 3 * (ammo - 1),
    TowerType.antiAir || TowerType.coil => type.period - (ammo - 1),
    TowerType.jar =>
      (type.period - 3 * (ammo - 1)) * (apex == Apex.stock ? 7 : 10) ~/ 10,
    TowerType.kennel => type.period - 6 * (ammo - 1),
    TowerType.gun when fusion == Fusion.thornPoison => boost > 0 ? 2 : 4,
    TowerType.gun when boost > 0 => type.period ~/ 2,
    _ => type.period,
  };
  int nextReload() {
    final base = _reload();
    final speed = enhancements?.speed ?? 0;
    if (speed == 0 || base <= 1) return base;
    speedCarry += 100 * base;
    final ticks = speedCarry ~/ (100 + speed);
    speedCarry %= 100 + speed;
    return max(1, ticks);
  }

  int _reload() {
    if (apex != Apex.rapid) return period;
    // Phân bổ phần lẻ giữa các loạt để giữ đúng tốc bắn ×1,4.
    rapidRemainder += period * 5;
    final ticks = rapidRemainder ~/ 7;
    rapidRemainder %= 7;
    return ticks;
  }

  // Luật 12 thưởng một lần từ lúc xây nếu đã nghiên cứu module.
  double get modulePower =>
      (battleModules && fusion == null ? 1.6 : 1.0) *
      switch (module) {
        Module.toxin || Module.silt => 1 + rank * .1,
        Module.barb => 1 + rank * .2,
        _ => 1.0,
      };
  double get factor => factorWith(modulePower);
  double factorWith(double power) =>
      (1 + (level - 1) * .1) *
      (battleLevel >= 2 ? 1.25 : 1) *
      (1 + refinement * .03) *
      switch (apex) {
        Apex.heavy => 1.5,
        Apex.homing => 1.2,
        Apex.cap => 1.35,
        Apex.whip => 2.0,
        Apex.mauler => 1.6,
        _ => 1.0,
      } *
      scale *
      weather.damage(type) *
      (type == TowerType.swamp ? 1 + .1 * (ammo - 1) : 1) *
      power *
      (1 + (enhancements?.damage ?? 0) / 100) *
      (doubled
          ? 1.7
          : fusion == null
          ? 1
          : absorbed == null
          ? 1.6
          : fusion!.power) *
      (surged ? surgePower : 1);
  int slot;
  int get column => slotColumn(slot);
  final TowerType type;
  Priority priority;
  int? focus;
  int webUntil = 0;
  int reload = 0, offline = 0, cooldown = 0, boost = 0;
  int damage = 0, slowTicks = 0;
  final exposure = <int, ({int ticks, int power, int normal})>{};
  int damageFraction = 0;
  void credit(int value) {
    damageFraction += value;
    damage += damageFraction ~/ 1000;
    damageFraction %= 1000;
  }

  bool sold = false;

  bool covers(Robot r) =>
      r.visibleTo(type) &&
      (!r.submerged || type == TowerType.swamp && r.type == RobotType.digger) &&
      (type != TowerType.swamp || r.distance < end) &&
      (!r.airborne || type.hitsAir) &&
      r.column >= left &&
      r.column <= right &&
      (r.row >= top ||
          extraRange > 0 && r.distance + extraRange >= (top - 1) * units) &&
      (r.row <= bottom ||
          type == TowerType.mortar && r.distance < bottom * units + extraRange);
  Robot? target(Iterable<Robot> robots) {
    Robot? best;
    for (final r in robots) {
      if (r.hp <= 0 || !covers(r)) continue;
      if (priority == Priority.focus && r.id == focus) return r;
      if (best == null || _prefer(r, best)) best = r;
    }
    return best;
  }

  int? targetSide(Iterable<Robot> robots) {
    Robot? best;
    for (final r in robots) {
      if (r.hp > 0 &&
          !r.submerged &&
          (r.column - column).abs() == 1 &&
          (best == null || _prefer(r, best))) {
        best = r;
      }
    }
    return best?.column;
  }

  bool _prefer(Robot a, Robot b) {
    if (type == TowerType.vine && priority == Priority.nearest) {
      int urgency(Robot r) =>
          r is BossPart ? (r.core ? 100 : 0) : r.type.speedTenths;
      if (urgency(a) != urgency(b)) return urgency(a) > urgency(b);
    }
    int danger(Robot r) => r is BossPart
        ? (r.core ? 60 : 0)
        : r.type == RobotType.engineer
        ? 110
        : r.type == RobotType.breaker
        ? 100
        : r.type.dps * (r.leader ? 3 : 1);
    final rank = switch (priority) {
      Priority.strongest => a.hp - b.hp,
      Priority.weakest => b.hp - a.hp,
      Priority.danger => danger(a) - danger(b),
      Priority.air => (a.type.flies ? 1 : 0) - (b.type.flies ? 1 : 0),
      _ => 0,
    };
    return rank != 0 ? rank > 0 : a.remaining < b.remaining;
  }
}

/// Cột và hàng đếm từ 1. Tick toàn ván gồm cả nghỉ, trừ chuẩn bị và tạm dừng.
class Game {
  Game(
    Scenario scenario, {
    required this.seed,
    this.effects = false,
    this.legacyRules = false,
    this.freeFusion = false,
    this.zoneMachines = false,
    this.missions = false,
    this.bossActs = false,
    Set<Doctrine> doctrines = const {},
    this.battleModules = false,
    this.synergies = true,
    this.tacticSeed,
    this.level = 0,
    List<Mutation>? mutations,
    Loadout? loadout,
    Progress? progress,
  }) : doctrines = chapterOf(level) >= 6
           ? Set.unmodifiable(doctrines.take(2))
           : const {},
       scenario = freeFusion ? scenario : scenario.original,
       mutations = List.unmodifiable(
         mutations ?? progress?.evolution.at(level) ?? const <Mutation>[],
       ),
       _rng = SeededRng(seed),
       loadout = loadout ?? Loadout.trial,
       progress = progress == null
           ? Progress()
           : Progress.decode(
               progress.encode(includeLevels: false),
               battleCopy: true,
             ) {
    if (this.loadout.fusion == null
        ? !(scenario.limit?.allows(this.loadout.towers) ?? true)
        : !this.loadout.legal(this.progress, scenario.limit)) {
      throw ArgumentError('Sai giới hạn tháp');
    }
    if (challenge case final c?
        when !c.accepts(this.loadout.towers, this.loadout.fusion)) {
      _failure = switch (c.id) {
        ChallengeId.threeTowers =>
          'Đã mang ${this.loadout.size} tháp, tối đa 3',
        ChallengeId.noMain => 'Đã mang ${Challenge.towerLabel(c.main!)}',
        ChallengeId.feared => 'Thiếu tháp gây sát thương ${c.element!.label}',
        _ => null,
      };
    }
  }

  // Chỉ nhận bản chép riêng của khu. Không mã hóa lại sau mỗi đợt máy thử.
  Game._area(Area area, this.scenario, this.seed, this.effects)
    : progress = area._progress,
      loadout = area.loadout,
      mutations = area.mutations,
      level = 60,
      battleModules = true,
      freeFusion = true,
      zoneMachines = false,
      missions = false,
      bossActs = false,
      doctrines = const {},
      synergies = true,
      tacticSeed = null,
      legacyRules = false,
      _rng = SeededRng(seed);

  bool get _unstoppable => false;
  bool get _fusionPhase =>
      chapterOf(level) >= 4 && (phase == Phase.rest || fighting);

  final int level;
  final Set<Doctrine> doctrines;
  final bool legacyRules, battleModules, freeFusion, zoneMachines, bossActs;
  final bool missions;
  // Giữ kết quả để xem sau Đánh tiếp, chỉ chạy luật ở các đợt chính.
  late final Mission? objective = () {
    if (!missions || legacyRules) return null;
    final kind = scenario.missionFor(level);
    if (kind == null) return null;
    final lanes = scenario.lanes!.lanes;
    return Mission(
      kind,
      lanes[level % lanes.length],
      scenario.waves.length,
      maxWall,
      chapterOf(level),
    );
  }();
  Mission? get mission => extra == 0 ? objective : null;
  late final MachineState? machine = zoneMachines && chapterOf(level) >= 6
      ? MachineState(this, ZoneMachine.at(chapterOf(level))!)
      : null;
  final _giftFires = <(int, int), ({Tower source, int until, double rate})>{};
  bool get gardenRules => !legacyRules && scenario.gardenRules;
  late final _gardenRng = SeededRng(seed ^ (level * 8191) ^ 0xd01);
  late final _windRng = SeededRng(seed ^ (level * 313) ^ 0x51d);
  final clouds = <SporeCloud>[];

  /// Bình độc đang chờ và chó máy đang ở ngoài chuồng.
  final jars = <Jar>[];
  final dogs = <Dog>[];
  bool get elements => level > 0 && !legacyRules;
  late final queenMoves = legacyRules ? <QueenMove>[] : QueenMove.at(level);

  final int? tacticSeed;
  Mother? mother;

  /// Trùm của trận, chốt trong bài.
  BossKind get bossKind => scenario.bossKind;
  final _reinforcements = <Robot>[];
  int summonParts = 0;
  final samples = <Mutation, int>{};
  late final _researchRng = SeededRng(seed ^ 0x51c);
  List<Tactic> choices = const [], eligible = const [];
  Tactic? tactic;
  Skill? refreshSkill;
  late RobotType focusType;
  List<ForecastSpawn> forecast = const [];
  int _barrier = 0, _powerSeconds = 0;
  int get barrier => (_barrier + hz - 1) ~/ hz;
  bool _freeOverload = false;
  int get overloadPrice => _freeOverload
      ? 0
      : doctrines.contains(Doctrine.burst)
      ? (overloadCost * 1.1).round()
      : overloadCost;
  double get splashRadius =>
      splash * (1 + .1 * progress.rank(Mutation.scatter));
  int get movePrice => progress.rank(Mutation.flank) == 3 ? 10 : moveCost;

  String? _failure;
  int? _queenKilled;
  int _skillDamage = 0;

  int? _quietSince;
  int get rage {
    if (_quietSince == null) return 0;
    return ((tick - _quietSince!) ~/ (30 * hz) - 1).clamp(0, 30);
  }

  int get waveHealth =>
      (scenario.robotHp *
              (extra > 0
                  ? extraHealth
                  : scenario.wavePower(wave) * (mission == null ? 1 : .9)))
          .round();

  void _hurtWall(int damage, [Robot? r]) {
    if (_quietSince != null) damage <<= rage;
    final absorbed = min(damage, _barrier);
    _barrier -= absorbed;
    _gates[r == null ? 0 : _gateFor(r)] -= damage - absorbed;
    if (damage > absorbed && challenge?.id == ChallengeId.untouched) {
      _failure ??=
          'Quái gây sát thương lên tường lúc ${ChallengeResult._clock(tick)}';
    }
  }

  final List<Mutation> mutations;
  late final plan = MutationPlan(scenario, mutations);
  final _killTicks = <RobotType, int>{};

  MatchStats get matchStats {
    final result = MatchStats(
      missionGood: mission?.good == true,
      rewardScale: scenario.rewardScale,
      slowTicks: history.fold<int>(0, (sum, t) => sum + t.slowTicks),
      overloads: overloads,
    );
    for (final t in history) {
      if (t.fusion case final f?) {
        result.fused[f.name] =
            (result.fused[f.name] ?? 0) + t.damage * 1000 + t.damageFraction;
        continue;
      }
      result.damage[t.type] =
          (result.damage[t.type] ?? 0) + t.damage * 1000 + t.damageFraction;
      if (t.isGift) continue;
      result.built[t.type] = (result.built[t.type] ?? 0) + 1;
    }
    for (final c in commands) {
      if (c.order == Order.build) {
        final col = slotColumn(c.column);
        result.placements[col] = (result.placements[col] ?? 0) + 1;
      }
      for (final skill in Skill.values) {
        if (skill.name == c.order.name) {
          result.casts[skill] = (result.casts[skill] ?? 0) + 1;
        }
      }
    }
    result.samples.addAll(samples);
    result.kills.addAll(kills);
    result.killTicks.addAll(_killTicks);
    return result;
  }

  final Progress progress;
  final Loadout loadout;
  Tower preview(int slot, TowerType type, {Fusion? fusion}) {
    if (fusion != null) {
      return Tower(
        slot,
        fusion.base,
        fusion: fusion,
        core: progress.fitted[fusion.base],
        level: 10,
        ammo: 5,
        refinement: progress.refinement(fusion.base),
        scale: scenario.damageScale,
        weather: scenario.weather,
        open: scenario.lanes != null,
        resistance: progress.resistance[fusion.name] ?? 0,
        apex: switch (fusion) {
          Fusion.toxicCloud => Apex.cap,
          Fusion.toxicSwamp => Apex.marsh,
          Fusion.thornPoison => Apex.rapid,
          Fusion.lava => Apex.flame,
          Fusion.grove => Apex.doubleShot,
          Fusion.light => Apex.focus,
          Fusion.rain => Apex.arc,
          Fusion.stormEye => Apex.halo,
          Fusion.fireMine => Apex.stock,
          Fusion.venomPack => Apex.pack,
          _ => Apex.homing,
        },
      );
    }
    final id = battleModules ? null : loadout.modules[type];
    final rank = progress.modules[id] ?? 0;
    final module = rank > 0 ? Module.values.byName(id!) : null;
    return Tower(
      slot,
      type,
      level: progress.level(type),
      enhancements: progress.sockets == 0 ? null : Enhancements(progress, type),
      resistance: progress.resistance[type.name] ?? 0,
      apex: progress.apex[type],
      refinement: progress.refinement(type),
      ammo: progress.rounds(type),
      battleModules: battleModules && progress.researched(type).isNotEmpty,
      module: module,
      rank: rank,
      scale: scenario.damageScale,
      weather: scenario.weather,
      open: scenario.lanes != null,
      core: progress.fitted[type],
    );
  }

  late final int maxWall =
      (wallHp + 100 * progress.passive(Passive.wall)) *
      (100 + 2 * progress.wallRank) ~/
      100 *
      (scenario.rules.contains(Rule.weakWall) ? 90 : 100) ~/
      100 *
      (100 -
          (scenario.has(Variant.wall)
              ? Variant.wall.wallCut(scenario.surge)
              : 0)) ~/
      100;
  late final int slow = progress.slow;
  double get income {
    final base =
        (scenario.rules.contains(Rule.lowIncome) ? 3 : 4) +
        .5 * progress.passive(Passive.generator);
    return scenario.has(Variant.power)
        ? base * (100 - Variant.power.powerCut(scenario.surge)) / 100
        : base;
  }

  final cooldowns = <Skill, int>{};
  int cooldown(Skill skill) => cooldowns[skill] ?? 0;
  int get airCooldown => cooldown(Skill.strike);
  ActiveStats stats(Skill skill) {
    final base = progress.stats(skill);
    if (!doctrines.contains(Doctrine.mechanic)) return base;
    return (
      power: base.power,
      cooldownTicks: (base.cooldownTicks * 1.3).round(),
    );
  }

  int? get secondRow => strikeRow == null || progress.skills[Skill.strike] != 5
      ? null
      : strikeRow == 13
      ? 12
      : strikeRow! + 1;
  int _flash = 0;

  bool cast(Skill skill, [int row = 0]) => switch (skill) {
    Skill.strike => strike(row),
    Skill.repair => issue(Order.repair),
    Skill.emp => issue(Order.emp),
  };

  bool _ready(Skill skill) {
    if (!fighting || !loadout.skills.contains(skill) || cooldown(skill) > 0) {
      return false;
    }
    cooldowns[skill] = stats(skill).cooldownTicks;
    return true;
  }

  late final List<int> positions = List.unmodifiable(<int>[
    if (scenario.lanes case final m?) ...[
      ...m.slots.take(scenario.fourSlots ? 4 : 6),
      ...m.slots.skip(6).take(progress.passives[Passive.turret] ?? 0),
    ] else ...[
      if (scenario.fourSlots) ...[2, 3, 5, 6] else ...slots,
      for (final c in const [2, 6].take(progress.passives[Passive.turret] ?? 0))
        slotAt(c, 13),
      ...scenario.layout.extraSlots,
    ],
  ]);

  /// Sao và lý do đã chốt lúc thắng, trước khi đánh tiếp.
  ({int stars, List<String> reasons})? victory;

  /// Đang tính đòn của lõi, để lõi không tự gọi lại.
  bool _coring = false;
  final coreFlashes = <CoreFlash>[];

  /// Đợt thêm đang đánh hoặc vừa qua. 0 là chưa đánh tiếp.
  int extra = 0;
  WallMech? mech;

  int get stars => victory != null
      ? victory!.stars
      : phase == Phase.won
      ? starsFor(
          _health,
          maxWall * hz,
          challengePassed: challenge == null
              ? null
              : challengeMet && scenario.eased.isEmpty,
        ).clamp(0, scenario.eased.isEmpty ? 3 : 2)
      : 0;

  /// Thứ tự ghế máy chỉ huy xây: giữa hai cánh trước, sát mép sau, ô giữa bàn cuối cùng.
  late final List<int> seats = scenario.lanes != null
      ? positions
      : [
          for (final c in const [2, 6, 3, 5, 1, 7])
            if (positions.contains(c)) c,
          ...positions.where((s) => slotRow(s) < wallRow),
        ];

  int partsFromKills = 0;
  final _swarmKills = <int, int>{};
  double get totalDamage =>
      history.fold(0.0, (n, t) => n + t.damage + t.damageFraction / 1000);
  int contribution(Tower t) => totalDamage == 0
      ? 0
      : ((t.damage + t.damageFraction / 1000) * 100 / totalDamage).round();

  String get lossHint {
    if (mission case final m? when m.failed) return m.kind.hint;
    final suggestPierce =
        contacts.containsKey(RobotType.heavy) &&
        (!battleModules ||
            loadout.towers.contains(TowerType.gun) &&
                (progress.modules['pierce'] ?? 0) > 0);
    const pierceHint =
        'Nâng Súng liên thanh lên cấp 3 rồi đổi sang Đạn xuyên giáp.';
    if (contacts.containsKey(RobotType.breaker) &&
        !towers.any((t) => t.priority == Priority.danger)) {
      return 'Quái húc tường đã tới đích. Chọn ưu tiên Nguy hiểm để chặn sớm.';
    }
    if (contacts.containsKey(RobotType.flying) &&
        !towers.any((t) => t.type == TowerType.antiAir)) {
      return 'Mắt bay đã áp sát tường thép. Hãy bổ sung Quạt lốc.';
    }
    if (suggestPierce && !towers.any((t) => t.module == Module.pierce)) {
      return battleModules
          ? 'Gã khổng lồ đã tới tường thép. $pierceHint'
          : 'Gã khổng lồ đã tới tường thép. Gắn Đạn xuyên giáp để xuyên giáp.';
    }
    if (scenario.lanes != null &&
        towers.isNotEmpty &&
        !towers.any((t) => t.inner)) {
      return 'Đặt tháp vào ô giữa bàn, cạnh khúc cua, để bắn quái được lâu hơn.';
    }
    if (energy >= 150 &&
        towers.isNotEmpty &&
        towers.length < positions.length) {
      return 'Còn dư ${energy.round()} năng lượng và ${positions.length - towers.length} ô trống. Xây thêm tháp ngay khi đủ năng lượng.';
    }
    if (towers.length > 1 &&
        (towers.every((t) => t.column < 4) ||
            towers.every((t) => t.column > 4))) {
      return 'Dời bớt tháp sang cánh còn trống.';
    }
    if (towers.isEmpty && energy >= TowerType.gun.cost) {
      return 'Còn năng lượng chưa dùng. Hãy đặt tháp ở hai cánh trước khi bắt đầu.';
    }
    if (energy >= overloadCost) {
      return 'Bạn còn đủ năng lượng để Bùng sức. Giữ tháp khi quái áp sát.';
    }
    if (contacts.containsKey(RobotType.flying)) {
      return 'Đặt thêm Quạt lốc để chặn Mắt bay.';
    }
    if (suggestPierce) {
      return battleModules
          ? pierceHint
          : 'Gắn Đạn xuyên giáp để xuyên giáp Gã khổng lồ.';
    }
    if (contacts.containsKey(RobotType.breaker)) {
      return 'Hãy ưu tiên Quái húc tường ngay khi chúng vào tầm.';
    }
    return 'Hãy phân bố tháp đều hai cánh để giảm khoảng trống.';
  }

  final Scenario scenario;
  final int seed;
  final bool effects, synergies;
  late final combos = synergies
      ? Combo.available(loadout.towers, battleModules ? null : loadout.modules)
      : <Combo>{};
  final bonus = <Combo, int>{};
  void _credit(Combo pair, Tower t, int amount) {
    if (amount <= 0) return;
    bonus[pair] = (bonus[pair] ?? 0) + amount;
    t.comboUntil = tick + hz ~/ 2;
  }

  final SeededRng _rng;
  final towers = <Tower>[], history = <Tower>[];
  final robots = <Robot>[];
  final _slugs = <Robot>[], _crabs = <Robot>[], _eaters = <Robot>[];
  Robot? _unpaired;
  final encountered = <Herd>{};
  final commands = <Command>[];
  final numbers = <DamageLabel>[];
  bool stoneAt(int c, int row) =>
      _fires[(c, row)]?.source.fusion == Fusion.grove;
  Iterable<(int, int)> get fireCells => _fires.entries
      .where((e) => e.value.until > tick)
      .map((e) => e.key)
      .followedBy(_giftFires.keys);
  final shots = <Shot>[];
  final traces = <({int tick, int column, double y})>[];
  final durations = <int>[];
  final kills = <RobotType, int>{};
  final contacts = <RobotType, int>{};
  int get killed => kills.values.fold(0, (a, b) => a + b);
  int get touched => contacts.values.fold(0, (a, b) => a + b);
  double spent = 0;
  int overloads = 0;

  void _spend(num cost) {
    energy -= cost;
    spent += cost;
  }

  final _pending = <_SpawnPlan>[];
  int _next = 0, _robotId = 0;
  BattleMap get layout => scenario.map;
  late final _mapRng = SeededRng(seed ^ (level * 4099) ^ 0x3a9);
  // Máu từng cổng theo phần của bản đồ, cổng cuối nhận phần lẻ.
  late final List<int> gateMax = () {
    final total = maxWall * hz;
    final shares = layout.gates.map((g) => total * g.share ~/ 100).toList();
    shares[shares.length - 1] += total - shares.fold(0, (a, b) => a + b);
    return List<int>.unmodifiable(shares);
  }();
  late final List<int> _gates = [...gateMax];
  // Tỉ lệ của cổng còn ít máu nhất, quy về thang máu cả tường.
  int get _health {
    if (_gates.length == 1) return _gates.single;
    var low = _gates[0] * (maxWall * hz) ~/ gateMax[0];
    for (var i = 1; i < _gates.length; i++) {
      low = min(low, _gates[i] * (maxWall * hz) ~/ gateMax[i]);
    }
    return low;
  }

  int get weakestGate {
    var best = 0;
    for (var i = 1; i < _gates.length; i++) {
      if (_gates[i] * gateMax[best] < _gates[best] * gateMax[i]) best = i;
    }
    return best;
  }

  List<int> get gateWalls => [
    for (final g in _gates) max(0, (g + hz - 1) ~/ hz),
  ];
  List<int> get gateMaxWalls => [for (final g in gateMax) g ~/ hz];

  /// Hồi máu theo thang cả tường vào cổng đang yếu nhất.
  void _heal(int amount) {
    final i = weakestGate;
    final total = maxWall * hz;
    _gates[i] = min(gateMax[i], _gates[i] + amount * gateMax[i] ~/ total);
  }

  int _gateFor(Robot r) {
    if (r.gate case final g?) return g;
    final options = layout.nearestGates(r.column);
    return r.gate = options.length == 1
        ? options.single
        : options[_mapRng.nextInt(options.length)];
  }

  int tick = 0, waveTick = 0, wave = 0, rest = 0;
  int? strikeRow;
  late double energy =
      (scenario.rules.contains(Rule.lowStart) ? 100.0 : 150.0) +
      25 * progress.passive(Passive.battery) +
      (doctrines.contains(Doctrine.capital) ? 70 : 0);
  int movesLeft = 0;
  bool get freeMove => movesLeft > 0;
  Phase phase = Phase.prepare;

  bool get over => phase == Phase.won || phase == Phase.lost;
  bool get fighting => phase == Phase.battle;
  int get wall => max(0, (_health + hz - 1) ~/ hz);
  Tower? at(int column) => towers.where((t) => t.slot == column).firstOrNull;

  bool start() => issue(Order.start);
  bool build(int column, TowerType type) =>
      issue(Order.build, column, type.index);
  bool get canBuildFusion =>
      !freeFusion &&
      loadout.fusion != null &&
      !towers.any((t) => t.fusion != null);
  bool buildFusion(int slot) =>
      issue(Order.build, slot, TowerType.values.length);
  bool move(int from, int to) => issue(Order.move, from, to);
  bool upgrade(int column) => issue(Order.upgrade, column);
  // Giữ nguyên bộ mang vào trận để phát lại từ đúng lựa chọn ban đầu.
  final equipped = <TowerType, Module>{};
  Module? nextModule(TowerType type) {
    if (!battleModules) return null;
    if (equipped[type] case final m?) return m;
    return progress
            .researched(type)
            .where((m) => m.name == loadout.modules[type])
            .firstOrNull ??
        progress.preferredModule(type);
  }

  void _equip(Tower tower, Module module) {
    tower.module = module;
    tower.rank = progress.modules[module.name]!;
    tower.charge = tower.iceTicks = 0;
    equipped[tower.type] = module;
  }

  bool canSwitch(Tower t, Module m) =>
      battleModules &&
      (t.fusion == null || t.absorbed != null && freeFusion) &&
      t.battleLevel == 3 &&
      t.offline == 0 &&
      t.module != null &&
      t.module != m &&
      m.owner == t.type &&
      (progress.modules[m.name] ?? 0) > 0;

  bool switchModule(int slot, Module m) =>
      issue(Order.switchModule, slot, m.index);

  bool sell(int column) => issue(Order.sell, column);
  bool aim(int column, Priority priority, [int? target]) =>
      issue(Order.aim, column, priority.index, target);
  bool overload(int column) => issue(Order.overload, column);
  bool surge(int column) => issue(Order.surge, column);

  /// Tháp đã thành Siêu tháp, mỗi trận một lần kể cả khi bán nó đi.
  Tower? champion;

  /// Đợt cuối của bài chiến dịch từ Chương 4, còn lượt lên Siêu tháp.
  bool get surgeOpen =>
      fighting &&
      champion == null &&
      !legacyRules &&
      chapterOf(level) >= 4 &&
      wave == scenario.waves.length;

  /// Tháp đáng lên Siêu tháp nhất: gây nhiều sát thương nhất trận.
  Tower? get surgePick {
    Tower? best;
    for (final t in towers) {
      if (t.battleLevel == 3 &&
          t.offline == 0 &&
          (best == null || t.damage > best.damage)) {
        best = t;
      }
    }
    return best;
  }

  bool canSurge(Tower t) =>
      surgeOpen && t.battleLevel == 3 && t.offline == 0 && energy >= surgeCost;
  bool strike(int row) => issue(Order.strike, 0, row);

  /// Chỉ ghi lệnh hợp lệ. Bot, giao diện và bản phát lại đi cùng đường.
  bool issue(Order order, [int column = 0, int argument = 0, int? target]) {
    if (over != (order == Order.more) ||
        (phase == Phase.choice) != (order == Order.tactic)) {
      return false;
    }
    final tower = at(column);
    switch (order) {
      case Order.machine:
        if (column != 0 ||
            argument != 0 ||
            target != null ||
            !(machine?._activate() ?? false)) {
          return false;
        }
        _resolveDefeats();
      case Order.tactic:
        if (argument < 0 ||
            argument >= Tactic.values.length ||
            !choices.contains(Tactic.values[argument])) {
          return false;
        }
        _select(Tactic.values[argument]);
      case Order.more:
        if (!canExtend) return false;
        _extend();
      case Order.call:
        if (!_summon()) return false;
      case Order.steer:
        if (mech?.active != true ||
            column < 1 ||
            column > columns ||
            column == mech!.aim) {
          return false;
        }
        mech!.aim = column;
      case Order.start:
        if (fighting) return false;
        _begin();
      case Order.build:
        if (!positions.contains(column) || tower != null) return false;
        if (argument < 0 || argument > TowerType.values.length) return false;
        final fused = argument == TowerType.values.length;
        final recipe = fused ? loadout.fusion : null;
        if (fused && !canBuildFusion) return false;
        final type = recipe?.base ?? TowerType.values[argument];
        if ((!fused && !loadout.towers.contains(type)) || energy < type.cost) {
          return false;
        }
        _spend(type.cost);
        final built = preview(column, type, fusion: recipe);
        towers.add(built);
        history.add(built);
      case Order.upgrade:
        final cost = tower?.upgradeCost;
        if (tower == null ||
            cost == null ||
            energy < cost ||
            tower.offline > 0) {
          return false;
        }
        _spend(cost);
        tower.battleLevel++;
        tower.offline = hz;
        if (battleModules && tower.battleLevel == 3 && tower.fusion == null) {
          final m = nextModule(tower.type);
          if (m != null) _equip(tower, m);
        }
      case Order.switchModule:
        if (tower == null || argument < 0 || argument >= Module.values.length) {
          return false;
        }
        final m = Module.values[argument];
        if (!canSwitch(tower, m)) return false;
        _equip(tower, m);
        tower.offline = max(tower.offline, hz);
      case Order.fuse:
        final other = at(argument);
        if (tower == null || other == null || !canFuse(tower, other)) {
          return false;
        }
        _merge(tower, other);
      case Order.sell:
        if (tower == null) return false;
        energy += tower.refund;
        tower.sold = true;
        _scrap(tower);
        if (tower.gift case final gift?) _scrap(gift);
        towers.remove(tower);
      case Order.move:
        if (tower == null ||
            !positions.contains(argument) ||
            column == argument) {
          return false;
        }
        final other = at(argument);
        if (fighting) {
          if (other != null || energy < movePrice || tower.offline > 0) {
            return false;
          }
          _spend(movePrice);
          tower.offline = 2 * hz;
        } else if (phase == Phase.rest && freeMove) {
          movesLeft--;
          other?.slot = column;
        } else {
          return false;
        }
        tower.exposure.clear();
        other?.exposure.clear();
        tower.slot = argument;
        tower.gift?.slot = tower.slot;
        if (other != null) other.gift?.slot = other.slot;
      case Order.aim:
        if (tower == null || tower.type == TowerType.ice) return false;
        final priority = Priority.values[argument];
        if (priority == Priority.air && tower.type != TowerType.antiAir) {
          return false;
        }
        if (priority == Priority.focus &&
            !robots.any((r) => r.id == target && r.hp > 0)) {
          return false;
        }
        tower.priority = priority;
        tower.focus = priority == Priority.focus ? target : null;
      case Order.overload:
        if (!fighting ||
            tower == null ||
            (tower.type == TowerType.antiAir &&
                !robots.any((r) => r.type.flies && tower.covers(r))) ||
            tower.cooldown > 0 ||
            tower.offline > 0 ||
            energy < overloadPrice) {
          return false;
        }
        if (tower.type != TowerType.gun && !robots.any(tower.covers)) {
          return false;
        }
        _spend(overloadPrice);
        _freeOverload = false;
        overloads++;
        tower.cooldown = (doctrines.contains(Doctrine.burst) ? 13 : 20) * hz;
        switch (tower.type) {
          case TowerType.antiAir:
            for (final r
                in robots
                    .where((r) => r.type.flies && tower.covers(r))
                    .take(5)) {
              _missile(tower, r);
            }
            _resolveDefeats();
          case TowerType.beam:
            tower.boost = 6 * hz;
          case TowerType.gun:
            tower.boost = 6 * hz;
            tower.reload = min(tower.reload, 3);
          case TowerType.spore:
          case TowerType.vine:
          case TowerType.swamp:
          case TowerType.coil:
          case TowerType.mortar:
            _fire(tower);
            _resolveDefeats();
          case TowerType.cannon:
            for (var i = 0; i < 3; i++) {
              _fire(tower);
            }
            _resolveDefeats();
          case TowerType.ice:
            for (final r in robots.where(tower.covers)) {
              r.frozen = max(r.frozen, 2 * hz);
            }
          case TowerType.seer:
            for (final r in robots.where(tower.covers)) {
              _mark(tower, r, tower.sight, 4 * hz);
            }
          case TowerType.jar:
            _scatter(tower);
          case TowerType.kennel:
            _unleash(tower);
        }
      case Order.surge:
        if (tower == null || !canSurge(tower)) return false;
        _spend(surgeCost);
        champion = tower..surged = true;
      case Order.repair:
        if (_health >= maxWall * hz || !_ready(Skill.repair)) return false;
        _heal(maxWall * hz * stats(Skill.repair).power ~/ 100);
      case Order.emp:
        if (robots.isEmpty || !_ready(Skill.emp)) return false;
        for (final r in robots) {
          if (r.prone) continue;
          r.shield = 0;
          r.charged = false;
          r.frozen = max(r.frozen, stats(Skill.emp).power);
        }
      case Order.strike:
        if (argument < 1 || argument >= wallRow || !_ready(Skill.strike)) {
          return false;
        }
        _flash = 10;
        strikeRow = argument;
        for (final r in robots.where(
          (r) => r.row == argument || r.row == secondRow,
        )) {
          _hit(r, stats(Skill.strike).power);
        }
        _resolveDefeats();
    }
    _checkOrder(order);
    commands.add((
      tick: tick,
      order: order,
      column: column,
      argument: argument,
      target: target,
    ));
    return true;
  }

  void _begin() {
    clouds.clear();
    _quietSince = null;
    _giftFires.clear();
    waveTick = 0;
    rest = 0;
    movesLeft = 0;
    _barrier += 40 * hz * progress.rank(Mutation.shield);
    phase = Phase.battle;
    _next = 0;
    if (extra > 0) {
      // Đợt thêm là đợt cuối ra dày hơn, thêm quái đầu đàn như cũ.
      wave--;
      _prepareWave(wave);
    } else if (wave != 2 || forecast.isEmpty) {
      _prepareWave(wave);
    }
    wave++;
    if (mission?.kind == MissionKind.hive && wave.isEven && wave <= 6) {
      mission!._spawn(this);
    }
    _leading = scenario.leader > 0 && wave == scenario.waves.length;
    if (scenario.boss && wave == scenario.waves.length) _deploy();
  }

  void _prepareWave(int index) {
    _pending.clear();
    _swarmKills.clear();
    _schedule(
      _pending,
      scenario,
      plan,
      waveIndex: index,
      rng: _rng,
      extra: extra,
    );
  }

  static void _schedule(
    List<_SpawnPlan> pending,
    Scenario scenario,
    MutationPlan plan, {
    required int waveIndex,
    required SeededRng rng,
    int extra = 0,
  }) {
    final index = waveIndex;
    var swarmIndex = 0;
    for (final (i, spawn) in scenario.waves[index].indexed) {
      pending.add((
        // Trước khi xáo nhịp, mỗi cụm Đàn là 10 con liên tiếp.
        shield: max(
          scenario.rules.contains(Rule.shield) && i % 5 == 0 ? 40000 : 0,
          scenario.has(Variant.shield) &&
                  i * Variant.shield.shieldShare(scenario.surge) % 100 <
                      Variant.shield.shieldShare(scenario.surge)
              ? Variant.shield.shieldAmount(scenario.surge) * 1000
              : 0,
        ),
        mutation: plan.waves[index][i],
        group: spawn.type == RobotType.swarm ? swarmIndex++ ~/ 10 : 0,
        tick:
            (extra > 0 ? spawn.tick * Extra.pace ~/ 100 : spawn.tick) +
            rng.nextInt(4),
        column: spawn.column,
        type: spawn.type,
      ));
    }
    pending.sort((a, b) {
      final time = a.tick.compareTo(b.tick);
      if (time != 0) return time;
      final lane = a.column.compareTo(b.column);
      return lane != 0 ? lane : a.type.index.compareTo(b.type.index);
    });
  }

  int _spread(int original, Iterable<int> nearby) {
    final lanes = nearby.toList();
    int crowd(int c) => lanes.where((x) => (c - x).abs() <= 1).length;
    var best = original;
    for (var c = 1; c <= columns; c++) {
      if (crowd(c) < crowd(best)) best = c;
    }
    return best;
  }

  int _entry(_SpawnPlan spawn) => switch (spawn.mutation) {
    Mutation.scatter => _spread(
      spawn.column,
      robots.where((r) => r.y <= splash).map((r) => r.column),
    ),
    _ => _usesWeakColumn(scenario, spawn) ? _weakColumn() : spawn.column,
  };

  int _weakColumn() {
    if (scenario.lanes case final m?) return _weakLane(m);
    final weakest = <int>[];
    var low = 1 << 30;
    for (var c = 1; c <= columns; c++) {
      var power = 0;
      for (final t in towers) {
        if (t.offline == 0 && t.type.covers(t.column, c, wallRow - 1)) {
          power += (_wallPower(t) * t.factor * 100).round();
        }
      }
      if (power < low) {
        low = power;
        weakest.clear();
      }
      if (power == low) weakest.add(c);
    }
    return weakest[_rng.nextInt(weakest.length)];
  }

  /// Đường có tháp yếu nhất ở cổng, trả về một cột vào của đường đó.
  int _weakLane(LaneMap map) {
    final power = [
      for (final lane in map.lanes)
        towers.fold<int>(0, (sum, t) {
          final c = lane.last.column;
          if (t.offline > 0 ||
              c < t.left ||
              c > t.right ||
              t.bottom < wallRow - 2) {
            return sum;
          }
          return sum + (_wallPower(t) * t.factor * 100).round();
        }),
    ];
    final low = power.reduce(min);
    final weakest = [
      for (final (i, p) in power.indexed)
        if (p == low) i,
    ];
    return map.columnOf(weakest[_rng.nextInt(weakest.length)]);
  }

  double _wallPower(Tower t) => switch (t.type) {
    TowerType.ice => 0,
    TowerType.beam => t.boost > 0 ? 60 : 20,
    TowerType.antiAir => t.type.damage * .3 * hz / t.period,
    TowerType.kennel => 40,
    _ => t.type.damage * hz / t.period,
  };

  /// Quái đầu đàn chưa ra sân.
  bool _leading = false;
  Robot? leader;

  /// Ra giữa đợt cuối, sau một nửa số quái của đợt.
  void _lead() {
    _leading = false;
    _enter(
      leader = Robot(
        _robotId++,
        RobotType.heavy,
        switch (scenario.lanes) {
          final m? => m.columnOf(level % m.lanes.length),
          _ => 4,
        },
        born: tick,
        leader: true,
        health: scenario.leaderHealth,
      ),
    );
  }

  void _touchWall(Robot r) {
    if (r.touched) return;
    r.touched = true;
    if (r is BossPart) return;
    contacts.update(r.type, (n) => n + 1, ifAbsent: () => 1);
    if (r.herd == Herd.bomb) {
      _hurtWall(40 * hz, r);
      r.hp = 0;
      _onFallen(r);
    } else if (r.type == RobotType.breaker) {
      _hurtWall(100 * hz, r);
      r.hp = 0;
      if (scenario.herdShare > 0) _onFallen(r);
    }
  }

  int _chill(Robot r) {
    if (r.airborne || r.submerged) return 0;
    Tower? source;
    for (final t in towers) {
      if (t.type == TowerType.ice &&
          t.offline == 0 &&
          !t.skipsAttack &&
          t.covers(r)) {
        if (source == null ||
            t.battleLevel > source.battleLevel ||
            t.surged && !source.surged) {
          source = t;
        }
      }
    }
    if (source != null) {
      if (effects) _trace(source, r);
      r.chilling = source;
      r.brittleRank = source.module == Module.brittle ? source.rank : 0;
      r.slowLeft =
          progress.iceHold * (source.has(Trait.hold) ? 110 : 100) ~/ 100;
    } else if (r.slowLeft > 0) {
      source = r.chilling;
      r.slowLeft--;
    }
    if (source == null) return 0;
    r.wet = true;
    r.slowed = true;
    if (r.distance != end) source.slowTicks++;
    final brittle = battleModules
        ? r.brittleRank
        : (source.module == Module.brittle ? source.rank : 0);
    if (brittle > 0) {
      r.vulnerability =
          ([0, 15, 25, 35][brittle] * (source.has(Trait.brittle) ? 1.08 : 1))
              .round();
    }
    final strength =
        min(
          75,
          (slow * (source.has(Trait.chill) ? 1.05 : 1)).round() +
              (source.battleLevel >= 2 ? 10 : 0),
        ) +
        (source.surged ? 20 : 0);
    // Giữ trần 75 + 20 của Siêu tháp cũ. Vượt 100% sẽ khiến
    // quái đi lùi sau khi tan băng.
    return source.doubled ? min(95, strength + 12) : strength;
  }

  void step() {
    if (phase == Phase.prepare || phase == Phase.choice || over) return;
    if (phase == Phase.rest) {
      tick++;
      if (--rest == 0) _begin();
      return;
    }
    final rushing = _unstoppable;
    final task = mission;
    task?._move(this);
    _factoryStep();
    _support();
    while (_next < _pending.length &&
        _pending[_next].tick <= waveTick &&
        (extra == 0 || robots.length < Extra.crowd)) {
      final spawn = _pending[_next++];
      final (base, herd) = Herd.choose(
        chapterOf(level),
        scenario.herdShare,
        wave,
        _next,
        spawn.type,
      );
      _enter(
        Robot(
          _robotId++,
          base,
          wave == 3 && forecast.isNotEmpty
              ? forecast[_next - 1].column
              : _entry(spawn),
          herd: herd,
          mutation: spawn.mutation,
          born: tick,
          group: spawn.group,
          hpPercent: waveHealth,
          step: scenario.step,
        )..shield += spawn.shield,
      );
    }
    if (freeFusion && _next == _pending.length) _quietSince ??= tick;
    if (scenario.herdShare > 0) _herdStep();
    if (_leading && _next * 2 >= _pending.length) _lead();
    for (final t in towers) {
      if (t.offline == 0 &&
          t.module == Module.freeze &&
          !t.skipsAttack &&
          ++t.iceTicks >=
              (t.has(Trait.iceCycle) ? (8 * hz / 1.05).ceil() : 8 * hz)) {
        t.iceTicks = 0;
        for (final r in robots.where(t.covers)) {
          r.frozen = max(
            r.frozen,
            ((15 + 15 * t.rank) * (t.has(Trait.freeze) ? 1.1 : 1)).round(),
          );
        }
      }
    }
    machine?._step();
    if (freeFusion) _chargeGifts();
    if (_fires.isNotEmpty) _burnCells();
    if (clouds.isNotEmpty) _drift();
    if (dogs.isNotEmpty) _hunt();
    if (loadout.towers.contains(TowerType.swamp) ||
        loadout.fusion == Fusion.toxicSwamp) {
      _mud();
    }
    for (final r in robots) {
      if (r.hp <= 0) continue;
      if (r.poisonTicks > 0) _poisonTick(r);
      if (r.hp <= 0) continue;
      if (r.type.gardenPest || scenario.weather == Weather.wind && r.airborne) {
        _age(r);
      }
      if (r.groundTicks > 0) r.groundTicks--;
      if (r.markTicks > 0) r.markTicks--;
      if (r.burnTicks > 0) {
        final t = r.burning!;
        r.burnTicks--;
        if (++r.burnClock == hz) {
          r.burnClock = 0;
          _apply(
            r,
            t.fusion == Fusion.twister
                ? 8000
                : [0, 5, 8, 12][battleModules ? r.burnRank : t.rank] * 1000,
            t,
          );
          if (r.hp == 0) continue;
        }
      }
      if (r is BossPart) {
        if (!r.core) {
          r.distance = mother!.core.distance;
          continue;
        }
        if (mother!.stopped) continue;
        if (mother!.pause > 0) {
          mother!.pause--;
          continue;
        }
      }
      var smoke = max(r.mud, r.smokeTicks > 0 ? r.smoke : 0);
      if (r.frostTicks > 0) {
        r.frostTicks--;
        smoke = max(smoke, r.frost);
        r.frostSource!.slowTicks++;
      }
      if (r.smokeTicks > 0) r.smokeTicks--;
      r.wet = false;
      r.slowed = !rushing && smoke > 0;
      r.vulnerability = 0;
      final biting = task?._bite(r) ?? false;
      if (!rushing && (r.frozen > 0 || r.bound > 0)) {
        if (r.bound > 0) r.bound--;
        if (r.frozen > 0 || r.slowed) r.rolling = 0;
        if (r.frozen > 0) r.frozen--;
        continue;
      }
      final chill = rushing ? 0 : _chill(r);
      if (biting || r.role == MissionRole.hive) continue;
      if (r.distance == end) {
        _touchWall(r);
        if (r.herd == Herd.bomb) continue;
        _hurtWall(r is BossPart ? 60 : r.type.dps * (r.leader ? 3 : 1), r);
        continue;
      }
      // Phần dư theo 1/2000 để giữ chính xác nửa mức chậm cả ở cấp lẻ.
      final strength = max(chill, smoke);
      // Miễn chậm giữ 50% sức chậm, ít hơn 10 điểm mỗi bậc, tối thiểu 20%.
      final reduction = r.mutation == Mutation.resist
          ? strength * 2 * max(2, 5 - r.step) ~/ 10 +
                (chill > 0 ? 20 * progress.rank(Mutation.resist) : 0)
          : strength * 2;
      final speed = r is BossPart
          ? (mother!.phase == BossPhase.exposed ? 5.0 : 2.5)
          : r.role == MissionRole.thief
          ? 12
          : r.role == MissionRole.carrier
          ? 8
          : r.type.speedTenths * (r.leader ? leaderPace : 1);
      final moat =
          layout.moatRow(r.row) &&
          !r.airborne &&
          !r.submerged &&
          r is! BossPart;
      final movement =
          (speed *
                  (scenario.herdShare > 0 ? _herdSpeed(r) : 1) *
                  5 *
                  (rushing
                      ? 400
                      : r.slowed
                      ? 200 - reduction
                      : 200) *
                  scenario.speedTenths *
                  (moat ? (100 - layout.moatSlow) / 100 : 1))
              .round() +
          r.movementRemainder;
      r.movementRemainder = movement % 2000;
      if (r.role != null) {
        task!._run(r, movement ~/ 2000);
        continue;
      }
      if (r.path != null) {
        var to = r.travel + movement ~/ 2000;
        if (r.ahead case final previous?) {
          to = min(
            to,
            previous.distance == end
                ? r.goal
                : max(0, previous.travel - units * 3 ~/ 5),
          );
        }
        r.follow(to);
        if (r.distance == end) _touchWall(r);
        continue;
      }
      r.distance = min(end, r.distance + movement ~/ 2000);
      if (r.ahead case final previous?) {
        r.distance = min(
          r.distance,
          previous.distance == end
              ? end
              : max(0, previous.distance - units * 3 ~/ 5),
        );
      }
      if (r.landing != null) r.glide();
      if (layout != MapLayout.straight) _steer(r);
      if (r.distance == end) _touchWall(r);
    }
    if (jars.isNotEmpty) _trip();
    if (progress.fitted.isNotEmpty) _coreStep();
    if (mech case final m?) _mechStep(m);
    tick++;
    waveTick++;
    if (wall == 0 || task?.failed == true) {
      phase = Phase.lost;
      return;
    }
    if (waveTick % hz == 0) {
      energy += income;
      if (_powerSeconds > 0) {
        energy += income;
        _powerSeconds--;
      }
    }
    for (final s in loadout.skills) {
      if (cooldown(s) > 0) cooldowns[s] = cooldown(s) - 1;
    }
    if (_flash > 0 && --_flash == 0) strikeRow = null;
    if (effects) {
      shots.removeWhere((e) => tick - e.tick >= 15);
      numbers.removeWhere((n) => tick - n.tick >= 20);
      traces.removeWhere((e) => tick - e.tick > 8);
    }
    for (final t in towers) {
      final skip = t.skipsAttack;
      if (t.venom > 0) t.venom--;
      if (t.pollen > 0) t.pollen--;
      if (!skip &&
          t.type != TowerType.ice &&
          t.offline == 0 &&
          t.reload == 0 &&
          _fire(t)) {
        t.reload = t.nextReload();
      }
      if (t.gift != null && !skip && t.offline == 0) _autoGift(t);
      if (!skip && t.reload > 0) t.reload--;
      if (t.offline > 0) t.offline--;
      if (t.cooldown > 0) t.cooldown--;
      if (t.boost > 0) t.boost--;
    }
    task?._afterTick(this);
    _resolveDefeats();
  }

  void _trace(Tower t, Robot r) {
    if (effects) {
      final continuous = t.type == TowerType.beam || t.type == TowerType.ice;
      if (continuous) {
        final index = shots.indexWhere(
          (e) => e.from == t.slot && e.column == r.column && e.type == t.type,
        );
        if (index >= 0) {
          if (shots[index].tick == tick && shots[index].y <= r.y) return;
          shots.removeAt(index);
        }
      }
      if (!continuous || tick - t.firedAt > 15) t.firedAt = tick;
      if (shots.length >= 48) shots.removeAt(0);
      shots.add((
        fusion: t.fusion,
        intensity: t.boost > 0
            ? 1
            : (((t.exposure[r.id]?.power ?? 0) ~/ (20 * hz)) *
                      scenario.beamStep /
                      40)
                  .clamp(0.0, 1.0),
        tick: tick,
        from: t.slot,
        radius: radius(t),
        column: r.column,
        x: r.x,
        y: r.y,
        type: t.type,
      ));
    }
  }

  bool _fire(Tower t) {
    if (t.type == TowerType.beam) return _beam(t);
    if (t.type == TowerType.seer) return _watch(t);
    if (t.type == TowerType.jar) return _drop(t);
    if (t.type == TowerType.kennel) return _run(t);
    final target = t.target(robots);
    if (target == null) return false;
    if (t.gift != null) _releaseGift(t, target);
    if (t.type == TowerType.spore ||
        t.type == TowerType.vine ||
        t.type == TowerType.swamp) {
      _gardenAttack(t, target);
    } else if (t.fusion == Fusion.twister || t.fusion == Fusion.snow) {
      _vortex(t, target);
    } else if (t.type == TowerType.antiAir) {
      _missile(t, target);
      if (t.module == Module.twin) {
        final second = t.target(robots.where((r) => r != target));
        if (second != null) _missile(t, second, 1 + .1 * (t.rank - 1));
      }
      if (t.battleLevel == 3) {
        final extra = t.target(robots);
        if (extra != null) _missile(t, extra);
      }
    } else if (t.type == TowerType.cannon || t.type == TowerType.mortar) {
      _shell(t, target);
      if (t.apex == Apex.doubleShot) {
        final second = t.target(robots.where((r) => r != target));
        if (second != null) _shell(t, second);
      }
      if (t.type == TowerType.mortar && t.battleLevel == 3) {
        final extra = t.target(robots);
        if (extra != null) _shell(t, extra);
      }
    } else if (t.type == TowerType.coil) {
      _lightning(t, target);
    } else {
      final second = t.battleLevel == 3
          ? t.target(robots.where((r) => r != target))
          : null;
      _bullet(t, target);
      if (second != null && second.hp > 0) _bullet(t, second);
    }
    return true;
  }

  void _bullet(Tower t, Robot target) {
    _trace(t, target);
    if (t.fusion == Fusion.thornPoison) _poison(target, t);
    _hit(target, t.type.damage * t.factor, t);
    if (t.apex == Apex.through) {
      Robot? behind;
      for (final r in robots) {
        if (r != target &&
            r.hp > 0 &&
            r.column == target.column &&
            r.remaining >= target.remaining &&
            t.covers(r) &&
            (behind == null || r.remaining < behind.remaining)) {
          behind = r;
        }
      }
      if (behind != null) {
        _trace(t, behind);
        _hit(behind, t.type.damage * t.factor, t);
      }
    }
    if (t.module == Module.chain) {
      final used = {target};
      var from = target;
      while (used.length <= t.rank) {
        final next = t.target(
          robots.where((r) => !used.contains(r) && _near(from, r, 2)),
        );
        if (next == null) break;
        used.add(next);
        _trace(t, next);
        _hit(next, t.type.damage * t.factor, t);
        from = next;
      }
    }
  }

  bool _near(Robot a, Robot b, double radius) {
    final dx = a.column - b.column, dy = a.y - b.y;
    return dx * dx + dy * dy <= radius * radius;
  }

  double radius(Tower t) => t.type == TowerType.mortar
      ? (t.fusion == Fusion.lava ? 1.5 : .8) * (t.has(Trait.splash) ? 1.08 : 1)
      : (splashRadius + (t.battleLevel == 3 ? .4 : 0)) *
            (t.has(Trait.splash) ? 1.08 : 1);

  final _fires = <(int, int), ({Tower source, int until})>{};
  void _burnCells() {
    _fires.removeWhere((_, fire) => fire.until <= tick);
    for (final r in robots) {
      if (r.prone || r.airborne || r.submerged) continue;
      final fire = _fires[(r.column, r.row)];
      if (fire != null) {
        if (fire.source.fusion == Fusion.grove) {
          r.smokeTicks = 2;
          r.smoke = 50;
        }
        if (fire.source.fusion == Fusion.lava) {
          r.cracked = max(r.cracked, 3);
        }
        final n = fire.until - tick;
        final rate = (10000 * scenario.weather.damage(fire.source.type))
            .round();
        _apply(r, rate * n ~/ hz - rate * (n - 1) ~/ hz, fire.source);
      }
    }
  }

  void _shell(Tower t, Robot target) {
    if (t.fusion == Fusion.lava || t.fusion == Fusion.grove) {
      _zone(t, target);
    } else if (t.apex == Apex.flame) {
      _fires[(target.column, target.row)] = (source: t, until: tick + 4 * hz);
    }
    _trace(t, target);
    final damage = t.type.damage * t.factor;
    for (final r in robots) {
      if (r.prone ||
          r.airborne ||
          r.submerged ||
          (t.type == TowerType.mortar &&
              r.distance >= t.bottom * units + t.extraRange &&
              r.row > t.bottom) ||
          !_near(r, target, radius(t))) {
        continue;
      }
      if (t.fusion == Fusion.lava) r.cracked = max(r.cracked, 3);
      _hit(r, damage, t);
      if (t.module == Module.smoke && r.hp > 0) {
        r.smokeTicks = t.has(Trait.smoke) ? 99 : 3 * hz;
        r.smoke = 10 + t.rank * 10;
        r.slowed = true;
      }
      if (t.module == Module.fire && r.hp > 0) {
        r.shredded = combos.contains(Combo.burn);
        r.burning = t;
        r.burnRank = t.rank;
        // Làm mới hiệu lực, giữ mốc sát thương mỗi giây.
        if (r.burnTicks == 0) r.burnClock = 0;
        r.burnTicks = 4 * hz;
      }
    }
    if (t.module == Module.cluster) {
      final nearby = robots
          .where(
            (r) =>
                !r.submerged && !r.airborne && r.hp > 0 && _near(r, target, 2),
          )
          .toList();
      for (var i = 0; i < 2 * t.rank + 1 && nearby.isNotEmpty; i++) {
        final r = nearby[i % nearby.length];
        _trace(t, r);
        _hit(r, damage * .2, t);
        if (r.hp <= 0) nearby.remove(r);
      }
    }
  }

  void _missile(Tower t, Robot target, [double scale = 1]) {
    if (target.hp <= 0) return;
    _trace(t, target);
    // Tên lửa đánh trực tiếp vào robot được chọn, không dự đoán vị trí.
    final air = target.type.flies;
    if (air && t.apex == Apex.net && ++target.netHits == 3) {
      target.netHits = 0;
      target.groundTicks = 3 * hz;
    }
    final damage = t.type.damage * t.factor * scale;
    _hit(target, damage * (air ? 1 : .3), t);
    if (air && t.module == Module.burst) {
      for (final r in robots) {
        if (r != target && r.type.flies && _near(r, target, 1)) {
          _hit(r, damage * (.25 + .25 * t.rank), t);
        }
      }
    }
  }

  bool _beam(Tower t) {
    if (t.apex == Apex.sweep && ++t.sweepClock == 3 * hz) {
      t.sweepClock = 0;
      final side = t.targetSide(robots);
      if (side != null) {
        for (final r in robots) {
          if (r.column == side && !r.submerged && r.hp > 0) {
            _trace(t, r);
            _hit(r, (t.boost > 0 ? 60 : t.type.damage) * t.factor, t);
          }
        }
      }
    }
    final adjacent = t.module == Module.split ? t.targetSide(robots) : null;
    final active = <int>{};
    for (final r in robots) {
      if (r.hp <= 0 ||
          r.submerged ||
          r.column != t.column && r.column != adjacent) {
        continue;
      }
      if (effects) _trace(t, r);
      active.add(r.id);
      final prev = t.exposure[r.id] ?? (ticks: 0, power: 0, normal: 0);
      final step =
          (t.apex == Apex.focus ? 2 : 1) *
          (9 + t.ammo) *
          (t.battleLevel == 3 ? 3 : 2);
      final quick = r.slowed && combos.contains(Combo.ramp);
      t.exposure[r.id] = (
        ticks: prev.ticks + 1,
        power:
            prev.power +
            (step * (quick ? 2 : 1) * (t.has(Trait.ramp) ? 1.1 : 1)).round(),
        normal: prev.normal + step,
      );
      final ratio = r.column == t.column ? 1 : [0, .5, .65, .8][t.rank];
      int damage(int power, int armor) {
        final seconds = power ~/ (20 * hz);
        final dps = t.boost > 0
            ? 60
            : min(60, 20 + seconds * scenario.beamStep);
        final rate = max(
          0,
          (dps * t.factor * ratio * t.speedFactor -
                  max(0, armor - (t.enhancements?.pierce ?? 0))) *
              1000,
        ).clamp(0, 1 << 52).round();
        final n = prev.ticks % hz;
        return rate * (n + 1) ~/ hz - rate * n ~/ hz;
      }

      final defer = _beforeArmor(r, t);
      final armor = defer ? 0 : r.armor;
      final amount = damage(prev.power, armor);
      final normal = damage(prev.normal, r.armor);
      _apply(
        r,
        amount,
        t,
        armorCost: defer ? amount - damage(prev.power, r.armor) : 0,
        ramp: amount - normal,
        burn: normal - damage(prev.normal, r.openArmor),
      );
      if (t.core != null) _coreHit(r, amount / 1000, t);
    }
    t.exposure.removeWhere((id, _) => !active.contains(id));
    return active.isNotEmpty;
  }

  void _hit(Robot r, num damage, [Tower? t, bool poison = false]) {
    if (r.prone) return;
    final pierce =
        (t?.enhancements?.pierce ?? 0) +
        (t?.module == Module.penetrator ? [0, 5, 8, 12][t!.rank] : 0) +
        (t?.module == Module.pierce ? [0, 4, 7, 10][t!.rank] : 0) +
        (t?.type == TowerType.gun ? progress.rank(Mutation.armor) : 0);
    final explosive =
        (t?.type == TowerType.cannon || t?.type == TowerType.mortar) &&
        r.slowed &&
        combos.contains(Combo.blast);
    int hit(num power, int armor) =>
        // Giáp +3 không được chặn hết đạn Súng máy cấp 1.
        max(
          r.mutation == Mutation.armor ? 1000 : 0,
          ((power - max(0, armor - pierce)) * 1000).clamp(0, 1 << 52).round(),
        );
    final normal = hit(damage, r.armor);
    final power = explosive ? damage * 1.3 : damage;
    final defer = _beforeArmor(r, t);
    final amount = !defer
        ? (explosive ? hit(power, r.armor) : normal)
        : hit(power, 0);
    _apply(
      r,
      amount,
      t,
      poison: poison,
      armorCost: !defer ? 0 : max(0, r.armor - pierce) * 1000,
      armorFloor: defer && r.mutation == Mutation.armor ? 1000 : 0,
      blast: explosive ? amount - hit(damage, defer ? 0 : r.armor) : 0,
      burn: normal - hit(damage, r.openArmor),
    );
    if (t?.core != null) _coreHit(r, damage, t!);
  }

  double _doctrineFactor(Robot r, Tower t) {
    var factor = 1.0;
    for (final d in doctrines) {
      factor *= switch (d) {
        Doctrine.slayer => r.leader || r is BossPart ? 1.30 : .95,
        Doctrine.range => r.row <= 7 ? 1.14 : .91,
        Doctrine.elite => loadout.size <= 4 ? 1.11 : .94,
        Doctrine.focus => t.surged ? 1.55 : .94,
        Doctrine.counter =>
          wall * 10 < maxWall * 6
              ? 1.35
              : wall * 10 > maxWall * 9
              ? .95
              : 1.0,
        _ => 1.0,
      };
    }
    return factor;
  }

  void _apply(
    Robot r,
    int amount,
    Tower? t, {
    bool transferred = false,
    MachineState? machineSource,
    bool poison = false,
    int armorCost = 0,
    int armorFloor = 0,
    int ramp = 0,
    int blast = 0,
    int burn = 0,
  }) {
    if (r.hp <= 0) return;
    if (r is BossPart && r.submerged) return;
    if (t != null && doctrines.isNotEmpty) {
      amount = (amount * _doctrineFactor(r, t)).round();
    }
    final modifier = elements && t != null ? t.affinity(r) : 0;
    if (t != null && elements) {
      final buffs = t.enhancements;
      final area =
          t.type == TowerType.cannon ||
          t.type == TowerType.mortar ||
          t.type == TowerType.coil ||
          t.type == TowerType.swamp ||
          t.type == TowerType.spore ||
          t.type == TowerType.jar ||
          t.module == Module.burst;
      final extra = buffs == null
          ? 0
          : buffs.bonus(r) + (area ? buffs.splash : 0);
      amount =
          (amount *
                  (1 + extra / 100) *
                  (100 + modifier) *
                  (100 - t.resistance * 10) /
                  10000)
              .clamp(0, 1 << 48)
              .round();
    }
    final original = amount;
    amount = amount * (100 + r.vulnerability) ~/ 100;
    if (scenario.herdShare > 0) {
      amount = _herdDamage(r, amount, t, machineSource);
      if (armorCost > 0) {
        amount = max(min(amount, armorFloor), amount - armorCost);
      }
    }
    if (r is BossPart) {
      amount = _bossTaken(r, amount);
    } else if (tactic == Tactic.focus && wave == 3 && r.type == focusType) {
      amount = amount * 125 ~/ 100;
    }
    final mark = t == null || t.type == TowerType.seer ? 0 : r.exposed;
    if (mark > 0) amount = amount * (100 + mark) ~/ 100;
    if (!poison && r.shield > 0) {
      final ion =
          t?.module == Module.ion && r.charged && combos.contains(Combo.ion);
      final multiplier = switch (t?.module) {
        Module.ion => (1 + t!.rank) * (ion ? 2 : 1),
        Module.chain => 2,
        _ => 1,
      };
      final absorbed = min(r.shield, amount * multiplier);
      if (ion) _credit(Combo.ion, t!, absorbed - amount * (multiplier ~/ 2));
      r.shield -= absorbed;
      if (r.shield == 0) r.charged = false;
      amount -= (absorbed + multiplier - 1) ~/ multiplier;
    }
    final dealt = min(r.hp * 1000 - r.fraction, amount);
    if (machineSource != null) machineSource.dealt += dealt;
    if (t == null && !transferred) _skillDamage += dealt;
    if (effects && !progress.reduced && dealt > 0) {
      if (tick >= r.flashUntil + 2) r.flashUntil = tick + 3;
      if (progress.showDamage) {
        final old = numbers.reversed
            .where((n) => n.target == r && tick - n.tick < 5)
            .firstOrNull;
        if (old != null) {
          old.amount += dealt;
          if (modifier != 0) old.modifier = modifier;
        } else {
          if (numbers.length >= 24) numbers.removeAt(0);
          numbers.add(DamageLabel(r, tick, dealt, modifier));
        }
      }
    }
    if (dealt > 0) _quietSince = null;
    r.fraction += dealt;
    r.hp -= r.fraction ~/ 1000;
    r.fraction %= 1000;
    if (r.hp <= 0) r.slayer = t?.type;
    // Ghi phần sát thương tăng thêm từ Giòn lạnh cho nguồn làm chậm.
    final assist =
        elements && t != null && r.vulnerability > 0 && r.chilling != null
        ? max(0, dealt - (amount * 100 ~/ (100 + r.vulnerability)))
        : 0;
    if (assist > 0) r.chilling!.credit(assist);
    // Phần sát thương tăng thêm nhờ bị soi tính cho Tháp mắt thần.
    final spotted = mark == 0 ? 0 : (dealt - assist) * mark ~/ (100 + mark);
    if (spotted > 0) r.marker!.credit(spotted);
    if (t != null) {
      if (original > 0 && (blast + ramp + burn > 0)) {
        int extra(int delta) =>
            max(0, dealt - amount * (original - delta) ~/ original);
        if (blast > 0) _credit(Combo.blast, t, extra(blast));
        if (ramp > 0) _credit(Combo.ramp, t, extra(ramp));
        if (burn > 0) _credit(Combo.burn, t, extra(burn));
      }
      t.credit(dealt - assist - spotted);
    }
    if (r is BossPart) {
      _updateMother(r, dealt);
      return;
    }
    if (r.hp == 0) {
      _defeated(r, t, acid: machineSource?.kind == ZoneMachine.acid);
    }
  }

  void _defeated(Robot r, Tower? t, {bool blast = false, bool acid = false}) {
    if (!acid &&
        r.herd == Herd.shroom &&
        !r.revived &&
        t?.type != TowerType.spore &&
        t?.type != TowerType.mortar &&
        t?.type != TowerType.jar) {
      r.wakeAt = tick + 4 * hz;
      r.poisonTicks = r.burnTicks = r.bound = r.frozen = r.slowLeft =
          r.markTicks = 0;
      r.poison.clear();
      return;
    }
    if (scenario.herdShare > 0) _onFallen(r, blast: blast);
    if (r.slowed && progress.apex[TowerType.ice] == Apex.shatter) {
      final ice =
          r.chilling ??
          towers
              .where((t) => t.type == TowerType.ice && t.offline == 0)
              .firstOrNull;
      if (ice != null) {
        for (final other in robots) {
          if (other.hp > 0 &&
              !other.airborne &&
              !other.submerged &&
              (r.column - other.column).abs() <= 1 &&
              (r.row - other.row).abs() <= 1) {
            other.chilling = ice;
            other.brittleRank = ice.module == Module.brittle ? ice.rank : 0;
            other.slowLeft = max(other.slowLeft, progress.iceHold);
            other.slowed = true;
          }
        }
      }
    }
    if (t?.fusion == Fusion.light) {
      _heal(2 * hz);
    }
    if (!legacyRules &&
        r.type == RobotType.runner &&
        r.mutation != Mutation.flank) {
      samples.update(Mutation.flank, (n) => n + 1, ifAbsent: () => 1);
    }
    if (r.mutation != null) {
      samples.update(r.mutation!, (n) => n + 1, ifAbsent: () => 1);
    }
    _killTicks[r.type] = (_killTicks[r.type] ?? 0) + tick - r.born;
    if (!r.child) {
      final bounty = scenario.rewards[r.type] ?? 0;
      energy += doctrines.contains(Doctrine.capital)
          ? (bounty * .85).round()
          : bounty;
    }
    kills.update(r.type, (n) => n + 1, ifAbsent: () => 1);
    if (r.child) return;
    if (r.type == RobotType.swarm &&
        _swarmKills.update(r.group, (n) => n + 1, ifAbsent: () => 1) != 10) {
      return;
    }
    if (r.summoned) {
      final reward = min(40 - summonParts, scenario.parts[r.type] ?? 0);
      summonParts += reward;
      partsFromKills += reward;
      return;
    }
    partsFromKills += scenario.parts[r.type] ?? 0;
  }

  void _resolveDefeats() {
    machine?._tick = -1;
    for (final r in robots) {
      if (scenario.herdShare > 0 && r.hp <= 0 && !r.prone && !r.deathSeen) {
        _onFallen(r);
      }
      if (r.hp <= 0 && r.poisonTicks > 0) _spreadPoison(r);
      while (r.ahead != null && r.ahead!.hp <= 0) {
        r.ahead = r.ahead!.ahead;
      }
    }
    List<Robot>? children;
    robots.removeWhere((r) {
      if (r.hp > 0 || r.prone) return false;
      if (r.role != null) mission?._fallen(r, tick);
      if (effects && !progress.reduced && traces.length < 24) {
        traces.add((tick: tick, column: r.column, y: r.y));
      }
      if (r.mutation == Mutation.divide &&
          !(r.touched && r.type == RobotType.breaker) &&
          _researchRng.nextInt(100) >= progress.rank(Mutation.divide) * 15) {
        for (var i = 0; i < 2; i++) {
          (children ??= <Robot>[]).add(
            Robot(
              _robotId++,
              RobotType.swarm,
              r.column,
              child: true,
              born: tick,
              health: (r.maxHp / 4).ceil(),
            )..trail(r),
          );
        }
      }
      return true;
    });
    if (children != null) {
      if (scenario.lanes case final map?) {
        for (final r in children!) {
          if (r.path == null) _land(map, r);
        }
      }
      robots.addAll(children!);
    }
    _release();
    for (final tower in towers) {
      if (tower.focus != null && !robots.any((r) => r.id == tower.focus)) {
        tower.focus = null;
        tower.priority = Priority.nearest;
      }
    }
    // Một lệnh giữa hai nhịp cũng có thể hạ robot cuối cùng.
    if (_next == _pending.length &&
        robots.isEmpty &&
        !(mission?._waiting(this) ?? false)) {
      shots.clear();
      numbers.clear();
      traces.clear();
      strikeRow = null;
      _kennel();
      durations.add(waveTick);
      if (wave == scenario.waves.length) {
        phase = Phase.won;
      } else if (wave == 2 && scenario.parts.isNotEmpty) {
        _offer();
      } else {
        _intermission();
      }
    }
  }

  void _intermission() {
    if (scenario.rules.contains(Rule.noRest)) {
      _begin();
    } else {
      phase = Phase.rest;
      rest = scenario.restSeconds * hz;
      movesLeft = 1 + progress.rank(Mutation.flank);
    }
  }
}
