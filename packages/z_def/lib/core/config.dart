import 'dart:convert';
import 'dart:math';

import 'bosses.dart';
import 'challenge.dart';
import 'lanes.dart';
export 'bosses.dart';
export 'challenge.dart';
export 'lanes.dart';

const hz = 30;
const columns = 7;
const wallRow = 14;
const slots = [1, 2, 3, 5, 6, 7];
// Các ô hàng 14 giữ mã cột giai đoạn 1. Mỗi hàng lên trên cộng thêm 7.
int slotColumn(int slot) => (slot - 1) % columns + 1;
int slotRow(int slot) => wallRow - (slot - 1) ~/ columns;
int slotAt(int column, int row) => column + (wallRow - row) * columns;
const wallHp = 1000;
const overloadCost = 50;
const moveCost = 25;
const splash = 1.2;

enum Element {
  cay('Cơ khí'),
  dat('Đạn nặng'),
  nuoc('Chất lỏng'),
  gio('Khí nén'),
  anhSang('Laser'),
  sam('Điện'),
  lua('Lửa'),
  doc('Độc');

  const Element(this.label);
  final String label;
}

enum TowerType {
  gun('Súng liên thanh', Element.cay, 50, 3, 8, 8, 6),
  cannon('Đại bác', Element.dat, 100, 5, 10, 50, 60),
  ice('Súng băng', Element.nuoc, 75, 3, 5, 0, 0),
  antiAir('Quạt lốc', Element.gio, 90, 5, 12, 35, 24),
  beam('Tia laser', Element.anhSang, 125, 1, 13, 20, 1),
  coil('Cột điện', Element.sam, 85, 3, 7, 25, 45),
  mortar('Súng cối lửa', Element.lua, 110, 7, 7, 120, 90),
  spore('Máy phun độc', Element.doc, 85, 5, 10, 9, 30),
  vine('Cáp móc', Element.cay, 55, 5, 9, 24, 120),
  swamp('Bể axit', Element.nuoc, 75, 3, 3, 14, 30),
  seer('Tháp mắt thần', Element.anhSang, 90, 7, 13, 30, 30),
  jar('Máy thả bình độc', Element.doc, 80, 5, 9, 75, 90),
  kennel('Chuồng chó máy', Element.lua, 110, 5, 10, 42, 75);

  const TowerType(
    this.label,
    this.element,
    this.cost,
    this.width,
    this.depth,
    this.damage,
    this.period,
  );
  final String label;
  final Element element;
  final int cost, width, depth, damage, period;

  bool get hitsAir =>
      this != cannon &&
      this != mortar &&
      this != ice &&
      this != swamp &&
      this != jar &&
      this != kennel;

  /// Với tới mọi cột dù đứng ở ô nào.
  bool get everyColumn => this == mortar || this == seer;
  int get firstRow => this == mortar
      ? 1
      : this == swamp
      ? 11
      : wallRow - depth;
  int get lastRow => this == mortar ? 7 : wallRow - 1;
  bool covers(int slot, int column, int row) =>
      (everyColumn || (column - slot).abs() <= width ~/ 2) &&
      row >= firstRow &&
      row <= lastRow;
}

const towerUnlock = {
  TowerType.gun: 0,
  TowerType.cannon: 0,
  TowerType.ice: 1,
  TowerType.antiAir: 3,
  TowerType.beam: 4,
  TowerType.coil: 10,
  TowerType.mortar: 15,
  TowerType.spore: 60,
  TowerType.vine: 85,
  TowerType.swamp: 115,
  TowerType.seer: 20,
  TowerType.jar: 30,
  TowerType.kennel: 40,
};

enum RobotType {
  soldier(60, 7, 5),
  runner(35, 13, 3),
  heavy(400, 4, 15, armor: 5),
  swarm(15, 8, 2),
  flying(50, 9, 6),
  breaker(150, 5, 0),
  engineer(90, 6, 5),
  shielder(110, 5, 5),
  digger(140, 7, 5),
  nest(60, 0, 0),
  larva(35, 9, 3),
  moth(50, 9, 6),
  worm(400, 4, 15);

  bool get flies => this == flying || this == moth;
  bool get gardenPest => index >= nest.index;

  bool get specialist => this == engineer || this == shielder || this == digger;
  String get scout => switch (this) {
    engineer =>
      'Hồi 8 máu mỗi giây trong 1 ô. Dùng Đạn cháy hoặc ưu tiên Nguy hiểm.',
    shielder => 'Tạo 30 màng nhầy mỗi 6 giây trong 1 ô. Dùng Laser phá màng hoặc Xung điện.',
    digger => 'Đào từ hàng 10 tới hàng 3. Đặt Súng băng sát tường thép.',
    nest => 'Mỗi 6 giây nở 3 Ấu thể, đủ 6 lứa thì tự vỡ. Dùng Súng cối lửa phá ổ sớm.',
    larva =>
      'Sau 8 giây thành Chó đột biến hoặc Gã khổng lồ. Dùng Máy phun độc.',
    moth =>
      'Phấn làm tháp trong 2 ô đánh chậm 30% trong 3 giây. Dùng Quạt lốc.',
    worm => 'Mỗi đốt trong 5 đốt đều phá tường. Phun độc dọc cột.',
    _ => '',
  };

  String get label => switch (this) {
    soldier => 'Chó đột biến',
    runner => 'Kẻ chạy điên',
    heavy => 'Gã khổng lồ',
    swarm => 'Bầy ký sinh',
    flying => 'Mắt bay',
    breaker => 'Quái húc tường',
    engineer => 'Quái hồi máu',
    shielder => 'Quái màng nhầy',
    digger => 'Quái đào đất',
    nest => 'Ổ trứng',
    larva => 'Ấu thể',
    moth => 'Dơi phấn độc',
    worm => 'Giun khổng lồ',
  };

  const RobotType(this.hp, this.speedTenths, this.dps, {this.armor = 0});
  final int hp, speedTenths, dps, armor;
}

enum Priority {
  nearest('Gần nhất'),
  strongest('Mạnh nhất'),
  weakest('Yếu nhất'),
  danger('Nguy hiểm'),
  focus('Tập trung'),
  air('Mắt bay');

  const Priority(this.label);
  final String label;
}

typedef Spawn = ({int tick, int column, RobotType type});

int chapterOf(int level) => (level - 1) ~/ 5 + 1;
int stageOf(int level) => (level - 1) % 5 + 1;

enum Rule {
  fast('Quái nhanh hơn 10%'),
  lowStart('Đầu trận 100 năng lượng'),
  weakWall('Tường thép yếu hơn 10%'),
  noRest('Không nghỉ giữa đợt'),
  hidden('Không báo trước hướng tấn công'),
  shield('20% quái có màng nhầy 40'),
  lowIncome('Nhận 3 năng lượng mỗi giây'),
  fourSlots('Dùng được 4 trong 6 ô tháp');

  const Rule(this.label);
  final String label;
}

/// Biến thể chương xa, từ Chương 12. Bậc mạnh tăng mỗi vòng từ Chương 52.
enum Variant {
  ban,
  slots,
  health,
  damage,
  speed,
  shield,
  power,
  wall;

  static int countFor(int chapter) => chapter < 12
      ? 0
      : chapter < 22
      ? 1
      : chapter < 32
      ? 2
      : chapter < 42
      ? 3
      : 4;
  static int surgeFor(int chapter) => chapter < 52 ? 0 : (chapter - 42) ~/ 10;

  int healthBonus(int surge) => 15 + 5 * surge;
  int damageCut(int surge) => min(50, 10 + 5 * surge);
  int speedBonus(int surge) => min(40, 10 + 5 * surge);
  int shieldShare(int surge) => min(60, 25 + 5 * surge);
  int shieldAmount(int surge) => 40 + 10 * surge;
  int powerCut(int surge) => min(50, 20 + 5 * surge);
  int wallCut(int surge) => min(50, 15 + 5 * surge);

  String label(int surge, {TowerType? banned}) => switch (this) {
    ban => 'Cấm ${banned?.label ?? '1 loại tháp'}',
    slots => 'Chỉ 4 ô tháp',
    health => 'Máu quái +${healthBonus(surge)}%',
    damage => 'Sát thương tháp −${damageCut(surge)}%',
    speed => 'Quái nhanh +${speedBonus(surge)}%',
    shield => '${shieldShare(surge)}% quái có màng nhầy ${shieldAmount(surge)}',
    power => 'Năng lượng mỗi giây −${powerCut(surge)}%',
    wall => 'Tường thép −${wallCut(surge)}%',
  };
}

enum Weather {
  clear('Trời đẹp', 'Không đổi chỉ số.'),
  rain('Mưa', 'Lửa −20%, Điện +20%, axit rộng thêm 1 ô.'),
  sun('Nắng gắt', 'Tia laser +20%, Chất lỏng −15%.'),
  wind('Gió mạnh', 'Quạt lốc +20%, quái bay có thể lệch cột.'),
  fog('Sương mù', 'Giảm 1 hàng tầm đánh, trừ Tia laser.');

  const Weather(this.label, this.effect);
  final String label, effect;

  double damage(TowerType t) => switch (this) {
    rain when t.element == Element.lua => .8,
    rain when t.element == Element.sam => 1.2,
    sun when t == TowerType.beam => 1.2,
    sun when t.element == Element.nuoc => .85,
    wind when t == TowerType.antiAir => 1.2,
    _ => 1,
  };
}

typedef Gate = ({int left, int right, int share});

/// Bản đồ của chương. Hàng đếm từ 1 ở trên cùng, tường ở hàng 14.
enum MapLayout implements BattleMap {
  straight('Tường thẳng', 'Một cổng, quái đi thẳng xuống.'),
  twoGates('Hai cổng', 'Vách thép giữa chia hai cổng. Mất một cổng là thua.'),
  funnel('Phễu thép', 'Khối thép dồn quái vào ba cột giữa rồi mở lại.'),
  threeGates(
    'Ba cổng nhỏ',
    'Ba cổng. Cổng giữa chỗ Z đứng ít máu nhất và không có ô tháp.',
  ),
  moat(
    'Rãnh axit',
    'Rãnh giữa bàn làm chậm quái đi đất. Có 2 ô tháp cạnh rãnh.',
  ),
  bend('Đường rẽ', 'Vách chéo đẩy quái bên trái sang cổng phải.');

  const MapLayout(this.label, this.intro);
  @override
  final String label, intro;

  @override
  List<Gate> get gates => switch (this) {
    twoGates => const [
      (left: 1, right: 3, share: 50),
      (left: 5, right: 7, share: 50),
    ],
    threeGates => const [
      (left: 1, right: 2, share: 40),
      (left: 4, right: 4, share: 20),
      (left: 6, right: 7, share: 40),
    ],
    bend => const [
      (left: 1, right: 3, share: 21),
      (left: 4, right: 7, share: 79),
    ],
    _ => const [(left: 1, right: 7, share: 100)],
  };

  @override
  bool rock(int column, int row) => switch (this) {
    twoGates => column == 4 && row >= 8 && row < wallRow,
    funnel => (column <= 2 || column >= 6) && row >= 5 && row <= 9,
    threeGates => (column == 3 || column == 5) && row >= 9 && row < wallRow,
    bend => column <= 3 && row == column + 7,
    _ => false,
  };

  @override
  String gateName(int index) => gates.length == 1
      ? 'Tường thép'
      : gates.length == 2
      ? (index == 0 ? 'Cổng trái' : 'Cổng phải')
      : const ['Cổng trái', 'Cổng giữa', 'Cổng phải'][index];

  // Rãnh ở hàng 7, quái đi đất chậm khi ở hàng 7 và 8.
  @override
  bool moatRow(int row) => this == moat && (row == 7 || row == 8);
  @override
  int get moatSlow => this == moat ? 40 : 0;
  List<int> get extraSlots =>
      this == moat ? [slotAt(2, 8), slotAt(6, 8)] : const [];
  // Đường rẽ luôn đẩy sang phải.
  @override
  int? get push => this == bend ? 1 : null;

  /// Cổng nhận sát thương ở cột này, null khi cột nằm giữa hai cổng.
  int? gateAt(int column) {
    for (final (i, g) in gates.indexed) {
      if (column >= g.left && column <= g.right) return i;
    }
    return null;
  }

  /// Các cổng gần cột nhất, theo khoảng cách tới mép cổng.
  @override
  List<int> nearestGates(int column) {
    final own = gateAt(column);
    if (own != null) return [own];
    int gap(Gate g) => column < g.left ? g.left - column : column - g.right;
    final best = gates.map(gap).reduce(min);
    return [
      for (final (i, g) in gates.indexed)
        if (gap(g) == best) i,
    ];
  }

  /// Mỗi cổng có ít nhất một ô tháp dùng được ở sát cổng.
  bool covered(List<int> usable) => gates.every(
    (g) => usable.any((s) {
      final c = slotColumn(s);
      return c >= g.left - 1 && c <= g.right + 1;
    }),
  );
}

class Scenario {
  const Scenario(
    this.waves,
    this.restSeconds,
    this.rewards, {
    this.parts = const {},
    this.beamStep = 10,
    this.name = "",
    this.hpPercent = 100,
    this.chapterName = '',
    this.story = '',
    this.rules = const [],
    this.boss = false,
    this.bossKind = BossKind.queen,
    this.bossHp = 100,
    this.leader = 0,
    this.production,
    this.limit,
    this.challenge,
    this.weather = Weather.clear,
    this.layout = MapLayout.straight,
    this.gardenRules = true,
    this.variants = const [],
    this.surge = 0,
    this.step = 0,
    this.lanes,
    this.herdShare = 0,
    this.eased = const [],
    this.addedWaves = 0,
    this.finalPower = 1,
  });

  // Chỉ ở bản đem đánh. Lịch đã tạo và dữ liệu v10 luôn giữ các đợt gốc.
  final int addedWaves;
  final double finalPower;
  double get rewardScale =>
      addedWaves == 0 ? 1 : (waves.length - addedWaves) / waves.length;
  Scenario get original => addedWaves == 0
      ? this
      : _copy(
          limit,
          challenge,
          schedule: [...waves.take(waves.length - addedWaves - 1), waves.last],
          added: 0,
          power: 1,
        );

  Scenario campaign(int level, {double? power}) {
    final chapter = chapterOf(level);
    if (chapter < 4 || addedWaves != 0 || waves.length < 2) return this;
    List<Spawn> mirror(List<Spawn> wave) => [
      for (final r in wave) (tick: r.tick, column: 8 - r.column, type: r.type),
    ];
    return _copy(
      limit,
      challenge,
      schedule: [
        ...waves.take(waves.length - 1),
        mirror(waves[waves.length - 2]),
        mirror(waves.last),
        waves.last,
      ],
      added: 2,
      power:
          power ??
          (chapter < 12
              ? 2
              : chapter <= 60
              ? 6
              : 3.4),
    );
  }

  double wavePower(int wave) => addedWaves == 0
      ? 1
      : 1 + (finalPower - 1) * (wave - waves.length + 3).clamp(0, 3) / 3;

  /// Bản đồ nhiều đường của bài thường. Có thì thay cho [layout].
  final LaneMap? lanes;
  BattleMap get map => lanes ?? layout;

  /// Tỷ lệ phần trăm quái đủ điều kiện mang luật của khu.
  final int herdShare;

  /// Luật đã bỏ sau nhiều lượt thua, mã theo [hardships].
  final List<String> eased;
  final Weather weather;
  final MapLayout layout;
  final bool gardenRules;
  final Challenge? challenge;
  final TowerLimit? limit;
  final List<Variant> variants;
  // surge: bậc mạnh của biến thể. step: bậc mạnh của biến đổi robot.
  final int surge, step;
  bool has(Variant v) => variants.contains(v);
  int get robotHp {
    final hp = has(Variant.health)
        ? hpPercent * (100 + Variant.health.healthBonus(surge)) ~/ 100
        : hpPercent;
    // Tháp giữa bàn đỡ kém hơn tháp sát tường nên bù bằng máu quái.
    if (lanes case final m?) {
      return hp * m.kind.health ~/ 100 * (fourSlots ? 88 : 100) ~/ 100;
    }
    return hp;
  }

  double get damageScale =>
      has(Variant.damage) ? (100 - Variant.damage.damageCut(surge)) / 100 : 1;
  double get speedTenths =>
      (rules.contains(Rule.fast) ? 11 : 10) *
      (has(Variant.speed) ? (100 + Variant.speed.speedBonus(surge)) / 100 : 1);
  bool get fourSlots => rules.contains(Rule.fourSlots) || has(Variant.slots);
  String variantLabel(Variant v) => v.label(surge, banned: limit?.banned);

  /// Các luật khó có thể bỏ khi kẹt, theo thứ tự hiện trên màn trinh sát.
  Map<String, String> get hardships => {
    if (limit != null && !has(Variant.ban)) 'limit': limit!.label,
    for (final v in variants) 'variant.${v.name}': variantLabel(v),
    for (final r in rules) 'rule.${r.name}': r.label,
  };

  /// Bài sau khi bỏ các luật trong [codes]. Bài đã bỏ luật tối đa 2 sao.
  Scenario ease(Iterable<String> codes) {
    final gone = codes
        .where((c) => c == 'mission' || hardships.containsKey(c))
        .toSet();
    if (gone.isEmpty) return this;
    final ban = gone.contains('variant.${Variant.ban.name}');
    return _copy(
      ban || gone.contains('limit') ? null : limit,
      challenge,
      rules: rules.where((r) => !gone.contains('rule.${r.name}')).toList(),
      variants: variants
          .where((v) => !gone.contains('variant.${v.name}'))
          .toList(),
      eased: [...eased, ...gone],
    );
  }

  /// Số cổng nhiều nhất của bản đồ nhiều đường mà bài này đỡ nổi.
  int get laneGates =>
      maxLaneGates(fourSlots: fourSlots, limit: limit, challenge: challenge);
  static int maxLaneGates({
    required bool fourSlots,
    TowerLimit? limit,
    Challenge? challenge,
  }) =>
      fourSlots ||
          challenge?.id == ChallengeId.threeTowers ||
          (limit?.cap(5) ?? 5) <= 3
      ? 2
      : 4;

  Scenario withLanes(LaneMap value) => _copy(limit, challenge, lanes: value);
  Scenario withoutLimit() => _copy(null, challenge);
  Scenario withChallenge(Challenge? value) => _copy(limit, value);
  Scenario forReplay(String? value, [String? map, int? share]) => _copy(
    limit,
    challenge,
    share: share,
    replayWeather: Weather.values.byName(value ?? 'clear'),
    replayLayout: MapLayout.values.byName(map ?? 'straight'),
    garden: value != null,
  );
  Scenario _copy(
    TowerLimit? limit,
    Challenge? challenge, {
    List<List<Spawn>>? schedule,
    int? added,
    double? power,
    int? share,
    Weather? replayWeather,
    MapLayout? replayLayout,
    bool? garden,
    LaneMap? lanes,
    List<Rule>? rules,
    List<Variant>? variants,
    List<String>? eased,
  }) => Scenario(
    schedule ?? waves,
    restSeconds,
    rewards,
    parts: parts,
    beamStep: beamStep,
    name: name,
    hpPercent: hpPercent,
    chapterName: chapterName,
    story: story,
    rules: rules ?? this.rules,
    boss: boss,
    bossKind: bossKind,
    bossHp: bossHp,
    leader: leader,
    production: production,
    limit: limit,
    challenge: challenge,
    weather: replayWeather ?? weather,
    layout: replayLayout ?? layout,
    gardenRules: garden ?? gardenRules,
    variants: variants ?? this.variants,
    surge: surge,
    step: step,
    lanes: lanes ?? this.lanes,
    herdShare: share ?? herdShare,
    eased: eased ?? this.eased,
    addedWaves: added ?? addedWaves,
    finalPower: power ?? finalPower,
  );
  final bool boss;

  /// Chốt lúc tạo bài. Bài tạo trước 2.17.0 giữ Nữ chúa và máu cũ.
  final BossKind bossKind;
  final int bossHp;

  /// Quái đầu đàn giữa đợt cuối, máu gấp mấy lần Gã khổng lồ. 0 là không có.
  /// Bài tạo trước 2.18.0 không có con này.
  final int leader;
  int get baseLeaderHealth => RobotType.heavy.hp * robotHp ~/ 100 * leader;
  int get leaderHealth => (baseLeaderHealth * finalPower).round();

  /// Máu trùm trước khi chia cho các bộ phận.
  int get actHealth => (bossHealth * 1.52).round();
  int get bossHealth => 30 * robotHp * bossHp ~/ 100;
  final RobotType? production;
  final String chapterName, story;
  final List<Rule> rules;
  String? direction(int index) {
    if (chapterName.isEmpty || rules.contains(Rule.hidden)) return null;
    final first = waves[index].first.column;
    return first < 4
        ? 'trái'
        : first > 4
        ? 'phải'
        : 'giữa';
  }

  final Map<RobotType, int> parts;
  final int beamStep, hpPercent;
  final String name;
  Set<RobotType> get enemies => {
    for (final w in waves)
      for (final r in w) r.type,
  };

  final List<List<Spawn>> waves;
  final int restSeconds;
  final Map<RobotType, int> rewards;

  factory Scenario.parse(String source) {
    final data = jsonDecode(source) as Map<String, dynamic>;
    final waves = <List<Spawn>>[];
    for (final groups in data['waves'] as List) {
      final wave = <Spawn>[];
      for (final group in groups as List) {
        // Giây bắt đầu, cột (Chạy tự chọn), loại, số nhóm, khoảng cách (0,1 giây).
        if (group case [int start, int col, String name, int count, int gap]
            when start >= 0 &&
                col >= 1 &&
                col <= columns &&
                count > 0 &&
                gap >= 0) {
          final type = RobotType.values.byName(name);
          for (var i = 0; i < count; i++) {
            final tick = start * hz + i * gap * hz ~/ 10;
            for (var j = 0; j < (type == RobotType.swarm ? 10 : 1); j++) {
              final spawn = (tick: tick + j * 4, column: col, type: type);
              wave.add(spawn);
            }
          }
        } else {
          throw const FormatException('Nhóm quái không hợp lệ');
        }
      }
      if (wave.isEmpty) throw const FormatException('Đợt trống');
      waves.add(wave);
    }
    if (waves.isEmpty) throw const FormatException('Thiếu đợt');
    return Scenario(
      waves,
      data['restSeconds'] as int,
      {
        for (final entry in (data['rewards'] as Map).entries)
          RobotType.values.byName(entry.key as String): entry.value as int,
      },
      parts: {
        for (final e in (data['parts'] as Map? ?? {}).entries)
          RobotType.values.byName(e.key as String): e.value as int,
      },
      beamStep: data['beamStep'] as int? ?? 10,
      name: data['name'] as String? ?? '',
      boss: data['boss'] == true,
      hpPercent: data['hpPercent'] as int? ?? 100,
    );
  }
}

enum TowerGroup {
  kinetic('Cơ động', [
    TowerType.gun,
    TowerType.antiAir,
    TowerType.vine,
    TowerType.kennel,
  ]),
  explosive('Thuốc nổ', [
    TowerType.cannon,
    TowerType.mortar,
    TowerType.spore,
    TowerType.jar,
  ]),
  energy('Điện lạnh', [
    TowerType.ice,
    TowerType.beam,
    TowerType.coil,
    TowerType.swamp,
    TowerType.seer,
  ]);

  const TowerGroup(this.label, this.members);
  final String label;
  final List<TowerType> members;
}

class TowerLimit {
  const TowerLimit.ban(TowerType type)
    : banned = type,
      group = null,
      classic = false;
  const TowerLimit.only(TowerGroup value, {this.classic = false})
    : group = value,
      banned = null;
  const TowerLimit.three() : group = null, banned = null, classic = false;
  final bool classic;
  final TowerType? banned;
  final TowerGroup? group;
  String get label => banned != null
      ? 'Cấm ${banned!.label}'
      : group != null
      ? 'Nhóm ${group!.label} + 1 tháp tự chọn'
      : 'Mang tối đa 3 tháp';
  int cap(int normal) {
    final allowed = group == null
        ? (banned == null ? 3 : normal)
        : group!.members.length + (classic ? 0 : 1);
    return normal < allowed ? normal : allowed;
  }

  bool allows(Iterable<TowerType> towers) =>
      towers.isNotEmpty &&
      !towers.contains(banned) &&
      towers.length <= cap(5) &&
      (group == null ||
          towers.where((t) => !group!.members.contains(t)).length <= 1);

  Set<TowerType> suggest(
    Iterable<TowerType> opened,
    int slots, {
    bool air = false,
  }) {
    final result = <TowerType>{};
    for (final t in [
      if (air) TowerType.antiAir,
      TowerType.gun,
      TowerType.cannon,
      TowerType.coil,
      TowerType.antiAir,
      ...opened,
    ]) {
      if (result.length < slots &&
          opened.contains(t) &&
          allows({...result, t})) {
        result.add(t);
      }
    }
    return result;
  }

  String get code => banned?.name ?? group?.name ?? 'three';
  factory TowerLimit.parse(String code) {
    if (code == 'three') return const TowerLimit.three();
    for (final g in TowerGroup.values) {
      if (g.name == code) return TowerLimit.only(g);
    }
    return TowerLimit.ban(TowerType.values.byName(code));
  }
}
