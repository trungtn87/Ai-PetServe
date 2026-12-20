import 'config.dart';
import 'game_map.dart';

/// Kiểm tra một map trước khi cho chơi. Trả về danh sách lỗi, rỗng là hợp lệ.
///
/// Dùng chung cho map vẽ tay và sau này cho map Gemini sinh.
List<String> validateMap(GameMap map, GameConfig config) {
  final errors = <String>[];
  bool inside(Cell cell) =>
      cell.c >= 0 && cell.c < map.cols && cell.r >= 0 && cell.r < map.rows;

  if (map.core.isEmpty) errors.add('Không có ô lõi.');
  for (final cell in map.core) {
    if (!inside(cell)) errors.add('Ô lõi $cell nằm ngoài bàn.');
  }

  final pathCells = <Cell>{};
  for (final lane in Lane.values) {
    final gate = map.gates[lane];
    final path = map.paths[lane];
    if (gate == null) {
      errors.add('Thiếu cửa ${lane.code}.');
      continue;
    }
    if (path == null || path.length < 2) {
      errors.add('Thiếu đường cánh ${lane.code}.');
      continue;
    }
    if (path.first != gate) {
      errors.add('Đường ${lane.code} không bắt đầu ở cửa ${lane.code}.');
    }
    if (!map.core.contains(path.last)) {
      errors.add('Đường ${lane.code} không kết thúc ở lõi.');
    }
    final seen = <Cell>{};
    for (var i = 0; i < path.length; i++) {
      final cell = path[i];
      if (!inside(cell)) errors.add('Đường ${lane.code}: ô $cell nằm ngoài bàn.');
      if (!seen.add(cell)) errors.add('Đường ${lane.code} đi lại ô $cell.');
      if (i > 0 && !path[i - 1].isNeighbor(cell)) {
        errors.add('Đường ${lane.code} đứt giữa ${path[i - 1]} và $cell.');
      }
      if (i < path.length - 1 && map.core.contains(cell)) {
        errors.add('Đường ${lane.code} đi qua lõi trước khi tới đích.');
      }
    }
    pathCells.addAll(path);
  }

  if (map.slots.length != config.slotCount) {
    errors.add('Cần ${config.slotCount} ô xây, map có ${map.slots.length}.');
  }
  final ids = <String>{};
  final slotCells = <Cell>{};
  for (final slot in map.slots) {
    if (!ids.add(slot.id)) errors.add('Trùng mã ô xây ${slot.id}.');
    if (!slotCells.add(slot.cell)) errors.add('Hai ô xây trùng chỗ ${slot.cell}.');
    if (!inside(slot.cell)) errors.add('Ô xây ${slot.id} nằm ngoài bàn.');
    if (pathCells.contains(slot.cell)) {
      errors.add('Ô xây ${slot.id} ${slot.cell} đè lên đường.');
    }
    if (map.core.contains(slot.cell) || map.gates.values.contains(slot.cell)) {
      errors.add('Ô xây ${slot.id} đè lên cửa hoặc lõi.');
    }
    final expected = SlotRoleCode.fromCell(slot.cell, map.cols, map.rows);
    if (slot.role != expected) {
      errors.add('Ô xây ${slot.id} ghi ${slot.role.code}, đúng ra là ${expected.code}.');
    }
  }

  if (map.waves.length != config.waveCount) {
    errors.add('Cần ${config.waveCount} đợt, map có ${map.waves.length}.');
  }
  for (var w = 0; w < map.waves.length; w++) {
    final plans = map.waves[w];
    final want = w == 0 ? 1 : 2;
    if (plans.length != want) {
      errors.add('Đợt ${w + 1} cần $want phương án, map có ${plans.length}.');
    }
    if (w >= config.waveCount) continue;
    for (final plan in plans) {
      final cost = plan.cost(config);
      if (cost != config.aiBudgets[w]) {
        errors.add(
          'Phương án ${plan.id} tiêu $cost điểm, ngân sách đợt ${w + 1} là ${config.aiBudgets[w]}.',
        );
      }
      for (final groups in plan.lanes.values) {
        for (final g in groups) {
          if (g.count <= 0) errors.add('Phương án ${plan.id} có nhóm rỗng.');
        }
      }
    }
  }
  return errors;
}
