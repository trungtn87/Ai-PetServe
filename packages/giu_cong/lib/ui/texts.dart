import '../core/ai_planner.dart';
import '../core/config.dart';
import '../core/game_map.dart';

/// "Cánh A: 4 thường, 2 nhanh · Cánh B: 4 thường"
String describeLanes(WavePlan plan, GameConfig config) {
  final parts = <String>[];
  for (final lane in Lane.values) {
    final groups = plan.lanes[lane] ?? const <SpawnGroup>[];
    if (groups.isEmpty) continue;
    final counts = <RobotType, int>{};
    for (final g in groups) {
      counts[g.type] = (counts[g.type] ?? 0) + g.count;
    }
    final text = [
      for (final type in RobotType.values)
        if ((counts[type] ?? 0) > 0) '${counts[type]} ${config.robot(type).name}',
    ].join(', ');
    parts.add('Cánh ${lane.code}: $text');
  }
  return parts.join(' · ');
}

/// Tên phương án in đậm phần cánh, theo mẫu "dồn cánh TRÁI".
String planHeadline(WavePlan plan) => plan.label;

/// Vì sao AI chọn phương án này, nói theo phía người chơi.
String planReason(PlanChoice choice, int wave) {
  if (wave <= 1) return 'Đợt đầu AI chỉ có một phương án.';
  final aim = choice.plan.aim;
  if (aim == null) return 'Vì hai cánh của bạn chắc ngang nhau.';
  return 'Vì cánh ${aim.other.code} của bạn chắc hơn cánh ${aim.code}.';
}

String towerBlurb(TowerSpec spec) => switch (spec.type) {
      TowerType.pulse => '${_n(spec.damage)} sát thương · tầm ${_n(spec.range)}',
      TowerType.slow => 'Giảm tốc ${(spec.slowFactor * 100).round()}% · tầm ${_n(spec.range)}',
      TowerType.cannon => '${_n(spec.damage)} sát thương · nổ lan',
    };

String _n(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1).replaceAll('.', ',');
