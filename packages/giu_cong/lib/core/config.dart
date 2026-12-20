/// Số liệu của Giữ Cổng, đọc từ `assets/config.json`.
///
/// Lõi mô phỏng là Dart thuần: tệp này và mọi tệp trong `lib/core/`
/// không được import Flutter.
library;

enum TowerType { pulse, slow, cannon }

enum RobotType { normal, fast, armored }

enum Lane { a, b }

extension LaneName on Lane {
  /// Tên ngắn như trong tệp map: `A` hoặc `B`.
  String get code => this == Lane.a ? 'A' : 'B';

  Lane get other => this == Lane.a ? Lane.b : Lane.a;

  static Lane parse(String value) {
    switch (value) {
      case 'A':
        return Lane.a;
      case 'B':
        return Lane.b;
    }
    throw FormatException('Cánh không hợp lệ: $value');
  }
}

TowerType parseTowerType(String value) {
  for (final type in TowerType.values) {
    if (type.name == value) return type;
  }
  throw FormatException('Loại tháp không hợp lệ: $value');
}

RobotType parseRobotType(String value) {
  for (final type in RobotType.values) {
    if (type.name == value) return type;
  }
  throw FormatException('Loại robot không hợp lệ: $value');
}

class TowerSpec {
  const TowerSpec({
    required this.type,
    required this.name,
    required this.cost,
    required this.range,
    this.damage = 0,
    this.period = 0,
    this.splash = 0,
    this.slowFactor = 0,
  });

  final TowerType type;
  final String name;
  final int cost;

  /// Tầm bắn, tính bằng ô, đo từ tâm ô xây.
  final double range;
  final double damage;

  /// Giây giữa hai phát.
  final double period;

  /// Bán kính nổ lan (Pháo), tính bằng ô.
  final double splash;

  /// Phần tốc độ bị giảm khi robot trong vùng Chậm (0,35 là giảm 35%).
  final double slowFactor;

  bool get attacks => damage > 0 && period > 0;

  double get dps => attacks ? damage / period : 0;

  factory TowerSpec.fromJson(TowerType type, Map<String, Object?> json) {
    return TowerSpec(
      type: type,
      name: json['name']! as String,
      cost: (json['cost']! as num).toInt(),
      range: (json['range']! as num).toDouble(),
      damage: (json['damage'] as num?)?.toDouble() ?? 0,
      period: (json['period'] as num?)?.toDouble() ?? 0,
      splash: (json['splash'] as num?)?.toDouble() ?? 0,
      slowFactor: (json['slowFactor'] as num?)?.toDouble() ?? 0,
    );
  }
}

class RobotSpec {
  const RobotSpec({
    required this.type,
    required this.name,
    required this.hp,
    required this.speed,
    required this.cost,
    required this.leak,
    this.armor = 0,
  });

  final RobotType type;
  final String name;
  final double hp;

  /// Ô mỗi giây.
  final double speed;

  /// Điểm ngân sách AI.
  final int cost;

  /// Máu lõi mất khi robot này lọt.
  final int leak;

  /// Sát thương bị chặn mỗi phát.
  final double armor;

  /// Áp lực mỗi điểm = máu × tốc độ ÷ điểm.
  double get pressurePerPoint => hp * speed / cost;

  factory RobotSpec.fromJson(RobotType type, Map<String, Object?> json) {
    return RobotSpec(
      type: type,
      name: json['name']! as String,
      hp: (json['hp']! as num).toDouble(),
      speed: (json['speed']! as num).toDouble(),
      cost: (json['cost']! as num).toInt(),
      leak: (json['leak']! as num).toInt(),
      armor: (json['armor'] as num?)?.toDouble() ?? 0,
    );
  }
}

class GameConfig {
  const GameConfig({
    required this.label,
    required this.tickRate,
    required this.coreHp,
    required this.startEnergy,
    required this.waveRewards,
    required this.prepSeconds,
    required this.aiBudgets,
    required this.slotCount,
    required this.spawnGap,
    required this.spawnJitterTicks,
    required this.towers,
    required this.robots,
    required this.aiLeakPenalty,
    required this.aiSlowWeight,
    required this.aiSplitMargin,
  });

  final String label;
  final int tickRate;
  final int coreHp;
  final int startEnergy;

  /// Điện thưởng sau đợt 1, 2, ...
  final List<int> waveRewards;
  final List<int> prepSeconds;

  /// Điểm AI được tiêu ở từng đợt. Số phần tử là số đợt.
  final List<int> aiBudgets;
  final int slotCount;

  /// Giây giữa hai robot ra cùng một cửa.
  final double spawnGap;

  /// Độ lệch tối đa (nhịp) lúc robot ra cửa, lấy từ seed.
  final int spawnJitterTicks;
  final Map<TowerType, TowerSpec> towers;
  final Map<RobotType, RobotSpec> robots;

  /// AI: độ chắc của cánh bị trừ bao nhiêu cho mỗi robot đã lọt ở cánh đó.
  final double aiLeakPenalty;

  /// AI: mỗi tháp Chậm phủ cánh được tính như bấy nhiêu sát thương/giây.
  final double aiSlowWeight;

  /// AI: hai cánh chênh nhau dưới tỉ lệ này thì coi là đều.
  final double aiSplitMargin;

  int get waveCount => aiBudgets.length;

  double get dt => 1 / tickRate;

  TowerSpec tower(TowerType type) => towers[type]!;

  RobotSpec robot(RobotType type) => robots[type]!;

  int get cheapestTower =>
      towers.values.map((t) => t.cost).reduce((a, b) => a < b ? a : b);

  factory GameConfig.fromJson(Map<String, Object?> json) {
    final towersJson = json['towers']! as Map<String, Object?>;
    final robotsJson = json['robots']! as Map<String, Object?>;
    final ai = json['ai']! as Map<String, Object?>;
    List<int> ints(String key) =>
        (json[key]! as List).map((v) => (v as num).toInt()).toList();
    return GameConfig(
      label: json['label']! as String,
      tickRate: (json['tickRate']! as num).toInt(),
      coreHp: (json['coreHp']! as num).toInt(),
      startEnergy: (json['startEnergy']! as num).toInt(),
      waveRewards: ints('waveRewards'),
      prepSeconds: ints('prepSeconds'),
      aiBudgets: ints('aiBudgets'),
      slotCount: (json['slotCount']! as num).toInt(),
      spawnGap: (json['spawnGap']! as num).toDouble(),
      spawnJitterTicks: (json['spawnJitterTicks']! as num).toInt(),
      towers: {
        for (final type in TowerType.values)
          type: TowerSpec.fromJson(
            type,
            towersJson[type.name]! as Map<String, Object?>,
          ),
      },
      robots: {
        for (final type in RobotType.values)
          type: RobotSpec.fromJson(
            type,
            robotsJson[type.name]! as Map<String, Object?>,
          ),
      },
      aiLeakPenalty: (ai['leakPenalty']! as num).toDouble(),
      aiSlowWeight: (ai['slowWeight']! as num).toDouble(),
      aiSplitMargin: (ai['splitMargin']! as num).toDouble(),
    );
  }
}
