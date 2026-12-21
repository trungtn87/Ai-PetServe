import 'dart:convert';

const hz = 30;
const columns = 7;
const wallRow = 14;
const slots = [1, 2, 3, 5, 6, 7];
const wallHp = 1000;
const minWaveTicks = 40 * hz;
const maxWaveTicks = 70 * hz;
const overloadCost = 50;
const moveCost = 25;
const splash = 1.2;

enum TowerType {
  gun('Súng máy', 50, 3, 8, 8, 6),
  cannon('Pháo', 100, 5, 10, 50, 60),
  ice('Băng', 75, 3, 5, 0, 0);

  const TowerType(
    this.label,
    this.cost,
    this.width,
    this.depth,
    this.damage,
    this.period,
  );
  final String label;
  final int cost, width, depth, damage, period;

  bool covers(int slot, int column, int row) =>
      (column - slot).abs() <= width ~/ 2 &&
      row >= wallRow - depth &&
      row < wallRow;
}

enum RobotType {
  soldier(60, 7, 5),
  runner(35, 13, 3),
  heavy(400, 4, 15, armor: 5),
  swarm(15, 8, 2);

  const RobotType(this.hp, this.speedTenths, this.dps, {this.armor = 0});
  final int hp, speedTenths, dps, armor;
}

enum Priority {
  nearest('Gần nhất'),
  strongest('Mạnh nhất'),
  weakest('Yếu nhất'),
  danger('Nguy hiểm'),
  focus('Tập trung');

  const Priority(this.label);
  final String label;
}

typedef Spawn = ({int tick, int column, RobotType type});

class Scenario {
  const Scenario(this.waves, this.restSeconds, this.rewards);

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
              wave.add((tick: tick + j * 4, column: col, type: type));
            }
          }
        } else {
          throw const FormatException('Nhóm robot không hợp lệ');
        }
      }
      if (wave.isEmpty) throw const FormatException('Đợt trống');
      waves.add(wave);
    }
    if (waves.length != 4) throw const FormatException('Cần bốn đợt');
    return Scenario(waves, data['restSeconds'] as int, {
      for (final type in RobotType.values)
        type: data['rewards'][type.name] as int,
    });
  }
}
