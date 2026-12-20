import 'dart:convert';
import 'dart:io';

import 'package:giu_cong/core/core.dart';

/// Thư mục gói, chạy được cả khi test gọi từ gốc repo.
String packageRoot() {
  for (final candidate in ['.', 'packages/giu_cong']) {
    if (File('$candidate/assets/config.json').existsSync()) return candidate;
  }
  throw StateError('Không tìm thấy packages/giu_cong');
}

Map<String, Object?> configJson() =>
    jsonDecode(File('${packageRoot()}/assets/config.json').readAsStringSync()) as Map<String, Object?>;

GameConfig loadConfig({Map<String, Object?> Function(Map<String, Object?>)? patch}) {
  var json = configJson();
  if (patch != null) json = patch(json);
  return GameConfig.fromJson(json);
}

List<GameMap> loadMaps() => [
      for (final f in mapFiles) parseMap(File('${packageRoot()}/assets/maps/$f').readAsStringSync()),
    ];

/// Config không lệch nhịp lúc ra cửa, để dựng tình huống tay.
GameConfig exactConfig() => loadConfig(patch: (j) => {...j, 'spawnJitterTicks': 0});

WavePlan plan(String id, Lane? aim, Map<Lane, List<SpawnGroup>> lanes) =>
    WavePlan(id: id, kind: aim == null ? PlanKind.split : PlanKind.focus, aim: aim, label: id, lanes: lanes);

/// Map thử: cánh A đi thẳng cột 1, cánh B đi thẳng cột 6, mỗi cánh về một ô lõi.
GameMap straightMap({List<List<WavePlan>>? waves}) {
  List<Cell> column(int c) => [for (var r = 0; r < 10; r++) Cell(c, r)];
  BuildSlot slot(String id, int c, int r) =>
      BuildSlot(id: id, cell: Cell(c, r), role: SlotRoleCode.fromCell(Cell(c, r), 8, 10));
  return GameMap(
    id: 'thu',
    name: 'Thử',
    order: 9,
    cols: 8,
    rows: 10,
    gates: {Lane.a: const Cell(1, 0), Lane.b: const Cell(6, 0)},
    core: [const Cell(1, 9), const Cell(6, 9)],
    paths: {Lane.a: column(1), Lane.b: column(6)},
    slots: [
      slot('a1', 2, 4),
      slot('a2', 0, 6),
      slot('b1', 5, 4),
      slot('b2', 7, 6),
      slot('m1', 3, 2),
      slot('m2', 4, 7),
      slot('a3', 0, 1),
      slot('b3', 7, 1),
    ],
    waves: waves ??
        [
          [plan('w1', Lane.a, {Lane.a: const [SpawnGroup(RobotType.normal, 1)]})],
          [
            plan('w2-A', Lane.a, {Lane.a: const [SpawnGroup(RobotType.normal, 2)]}),
            plan('w2-B', Lane.b, {Lane.b: const [SpawnGroup(RobotType.normal, 2)]}),
          ],
          [
            plan('w3-A', Lane.a, {Lane.a: const [SpawnGroup(RobotType.fast, 2)]}),
            plan('w3-B', Lane.b, {Lane.b: const [SpawnGroup(RobotType.fast, 2)]}),
          ],
        ],
    winHint: '',
    weakAgainst: const [],
  );
}

/// Đưa ván vào giao tranh với robot đặt tay, không có robot nào chờ ra cửa.
Robot putRobot(Game game, RobotType type, Lane lane, double dist, {int id = 0}) {
  final robot = Robot(id: id, type: type, lane: lane, hp: game.config.robot(type).hp)..dist = dist;
  game.robots.add(robot);
  return robot;
}

void forceBattle(Game game) {
  game.phase = GamePhase.battle;
}
