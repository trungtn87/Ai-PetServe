import 'config.dart';
import 'game_map.dart';

/// Tháp đang đứng trên bàn, như AI nhìn thấy.
class TowerView {
  const TowerView(this.slot, this.type);

  final BuildSlot slot;
  final TowerType type;
}

/// Độ chắc từng cánh và phương án AI chọn.
class PlanChoice {
  const PlanChoice({
    required this.plan,
    required this.strengthA,
    required this.strengthB,
  });

  final WavePlan plan;
  final double strengthA;
  final double strengthB;

  double strength(Lane lane) => lane == Lane.a ? strengthA : strengthB;
}

/// Tháp có phủ ít nhất một ô của đường cánh [lane] không.
bool towerCoversLane(GameMap map, GameConfig config, BuildSlot slot, TowerType type, Lane lane) {
  final spec = config.tower(type);
  return map.geometry[lane]!.cellsInRange(slot.center, spec.range) > 0;
}

/// Độ chắc của một cánh: sát thương mỗi giây của các tháp phủ cánh,
/// cộng phần của tháp Chậm, trừ theo số robot đã lọt ở cánh đó ở đợt trước.
double laneStrength(
  GameMap map,
  GameConfig config,
  List<TowerView> towers,
  Lane lane,
  int leakedOnLane,
) {
  var total = 0.0;
  for (final tower in towers) {
    if (!towerCoversLane(map, config, tower.slot, tower.type, lane)) continue;
    final spec = config.tower(tower.type);
    total += spec.attacks ? spec.dps : config.aiSlowWeight;
  }
  return total - config.aiLeakPenalty * leakedOnLane;
}

/// AI chọn một trong các phương án soạn sẵn của đợt kế, theo luật:
/// hai cánh gần đều thì chọn phương án chia hai cánh (nếu có),
/// không thì chọn phương án nhắm vào cánh yếu hơn. Bằng nhau coi cánh A yếu hơn.
PlanChoice choosePlan({
  required GameMap map,
  required GameConfig config,
  required List<TowerView> towers,
  required Map<Lane, int> leakedLastWave,
  required List<WavePlan> options,
}) {
  final a = laneStrength(map, config, towers, Lane.a, leakedLastWave[Lane.a] ?? 0);
  final b = laneStrength(map, config, towers, Lane.b, leakedLastWave[Lane.b] ?? 0);
  WavePlan pick;
  final top = [a.abs(), b.abs(), 1.0].reduce((x, y) => x > y ? x : y);
  final even = (a - b).abs() <= config.aiSplitMargin * top;
  final weaker = b < a ? Lane.b : Lane.a;
  WavePlan? byAim(Lane? aim) {
    for (final plan in options) {
      if (plan.aim == aim) return plan;
    }
    return null;
  }

  if (even) {
    pick = byAim(null) ?? byAim(weaker) ?? options.first;
  } else {
    pick = byAim(weaker) ?? byAim(null) ?? options.first;
  }
  return PlanChoice(plan: pick, strengthA: a, strengthB: b);
}
