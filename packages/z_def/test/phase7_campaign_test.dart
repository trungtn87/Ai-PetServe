import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/replay.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/rng.dart';

import 'helpers.dart';

const gun = TowerType.gun,
    cannon = TowerType.cannon,
    ice = TowerType.ice,
    aa = TowerType.antiAir,
    beam = TowerType.beam,
    coil = TowerType.coil,
    mortar = TowerType.mortar;
final bot = ChapterBot(catalog);
final templates = loadTemplates(classic: true), levels = loadChapter();
const preferred = [gun, cannon, aa, coil, ice, beam, mortar];
const directions = [
  Apex.rapid,
  Apex.doubleShot,
  Apex.homing,
  Apex.arc,
  Apex.linger,
  Apex.focus,
  Apex.range,
];

/// Ba tháp của giai đoạn 10. Tháp giai đoạn 17 đo riêng ở phase17.
final older = TowerType.values.skip(7).take(3);
const mods = {
  gun: 'chain',
  cannon: 'cluster',
  aa: 'twin',
  coil: 'capacitor',
  ice: 'brittle',
  beam: 'split',
  mortar: 'penetrator',
  TowerType.spore: 'toxin',
  TowerType.vine: 'knot',
  TowerType.swamp: 'silt',
  TowerType.seer: 'lens',
  TowerType.jar: 'glue',
  TowerType.kennel: 'fangs',
};

void spend(Progress p, {bool expanded = false}) {
  final paths = [
    ...directions,
    if (expanded) ...[Apex.cap, Apex.bind, Apex.marsh],
  ];
  final priority = [...preferred, if (expanded) ...older];
  final plan = [
    for (final id in [
      'battery',
      'generator',
      'turret',
      'wall',
      'repair',
      'recovery',
      'strike',
    ])
      catalog.firstWhere((u) => u.id == id),
    for (final t in priority) ...[
      catalog.firstWhere((u) => u.id == mods[t]),
      ...catalog.where((u) => u.id == t.name),
    ],
    ...catalog.where((u) => (u.tower?.index ?? 0) < (expanded ? 10 : 7)),
  ];
  while (true) {
    for (final a in paths) {
      if (!p.apex.containsKey(a.owner)) p.choose(a);
    }
    if (p.apex.length == paths.where((a) => p.owns(a.owner)).length &&
        p.apex.length >= 7) {
      final options = <TowerType?>[...priority.where(p.owns), null]
        ..sort((a, b) => p.refinement(a).compareTo(p.refinement(b)));
      if (p.refine(options.first)) continue;
    }
    if (!plan.any((u) => u.buy(p))) return;
  }
}

Loadout kit(Progress p, List<TowerType> types) => Loadout(
  towers: types,
  skills: [Skill.strike, Skill.repair],
  modules: {
    for (final t in types)
      if (p.modules.containsKey(mods[t])) t: mods[t]!,
  },
);

List<TowerType> build(Progress p, Scenario s, int attempt, int n) {
  final main = templates[(chapterOf(n) - 2) % 10].main;
  final air = main.contains(RobotType.flying);
  final crowd = main.contains(RobotType.swarm);
  final allowed = p.opened;
  final limit = s.limit;
  final types = <TowerType>{};
  final order = attempt == 1
      ? [...preferred]
      : [
          if (air) aa,
          gun,
          if (crowd || attempt == 3) coil,
          cannon,
          aa,
          coil,
          ice,
          beam,
          mortar,
        ];
  if (attempt == 1) SeededRng(n * 127).shuffle(order);
  for (final t in order) {
    if (allowed.contains(t) &&
        types.length < p.towerLimit &&
        (limit?.allows({...types, t}) ?? true)) {
      types.add(t);
    }
  }
  if (attempt == 1) return types.take(4).toList();
  final choices = types.toList();
  final target = attempt == 2
      ? [gun, gun, cannon, cannon, aa, aa, gun, gun]
      : [
          if (air) aa else gun,
          if (air) aa else gun,
          coil,
          coil,
          gun,
          gun,
          cannon,
          cannon,
        ];
  return [
    for (final (i, t) in target.indexed)
      types.contains(t) ? t : choices[i % choices.length],
  ];
}

// Chơi đều: xoay bốn tháp và module theo seed, Không kích + EMP.
// Sau khi thua, đổi sang hai cách xếp theo trinh sát và mang Sửa tường.
Loadout rotate(Progress p, List<TowerType> types, int n) {
  final rng = SeededRng(n);
  final chosen = <TowerType, String>{};
  for (final t in types) {
    final options = Module.values.reversed
        .where((m) => m.owner == t && p.modules.containsKey(m.name))
        .toList();
    if (options.isNotEmpty) {
      chosen[t] = options[rng.nextInt(options.length)].name;
    }
  }
  return Loadout(
    towers: types,
    skills: [Skill.strike, Skill.emp],
    modules: chosen,
  );
}

Game play(Progress p, Scenario s, int n, int k) {
  final order = build(p, s, k, n);
  return bot.play(
    s,
    p,
    k == 1 ? rotate(p, order, n) : kit(p, order),
    number: n,
    novice: k == 1,
    upgrades: true,
    formation: k == 1 ? null : order,
  );
}

void main() {
  test('Giai đoạn 7 · Chơi đều 12–60, bot giỏi từng bài giới hạn, phát lại', () {
    // Đi tiếp từ trận thắng bài 5, không phân bổ lại ngân sách Chương 1.
    final last = ChapterReport(levels).experts.last.game;
    final p = Progress.decode(last.progress.encode());
    p.finish(
      level: 5,
      earnedStars: last.stars,
      killsReward: last.partsFromKills,
      waves: last.durations.length,
    );
    int first = 0, triples = 0, restricted = 0, maxExpert = 0;
    int skilledFirst = 0, skilledTriples = 0;
    final table = StringBuffer(
      'Chương | Sao theo lượt | Lượt giỏi khi giới hạn | Bậc Súng máy / Tường | Dư',
    );
    final row = <List<int>>[], expert = <int>[];
    for (var n = 6; n <= 300; n++) {
      final c = chapterOf(n);
      final s = templates[(c - 2) % 10].generate(
        n,
        levels.last,
        opened: p.opened,
      );
      // Thưởng biến thể đọc từ bài đã tạo, như trong game.
      if (n > 5) p.generated[n] = s;
      spend(p);
      // Đối chứng cùng tiến trình, không cộng thưởng hay cập nhật lịch sử.
      final skilled = play(p, s, n, 2);
      if (c >= 12 && skilled.stars > 0) skilledFirst++;
      if (c >= 12 && skilled.stars == 3) skilledTriples++;
      if (s.limit != null) {
        restricted++;
        final tries = skilled.stars > 0 ? 1 : 2;
        if (tries == 2) {
          expect(play(p, s, n, 3).stars, greaterThan(0), reason: 'Giỏi $n');
        }
        if (tries > maxExpert) maxExpert = tries;
        expert.add(tries);
      }
      final log = <int>[];
      for (var k = c < 12 ? 2 : 1; k <= 3; k++) {
        final g = play(p, s, n, k);
        p.finish(
          level: n,
          earnedStars: g.stars,
          killsReward: g.partsFromKills,
          waves: g.durations.length,
          stats: g.matchStats,
          day: DateTime(2026, 12, 22),
        );
        log.add(g.stars);
        if (k == 1 && g.stars > 0) first++;
        if (k == 1 && g.stars == 3) triples++;
        spend(p);
        if (g.stars > 0) {
          final r = replay(s, record(g));
          expect(
            [record(r), r.wall, r.energy, r.matchStats.toJson()],
            [record(g), g.wall, g.energy, g.matchStats.toJson()],
          );
          break;
        }
      }
      expect(log.last, greaterThan(0), reason: '$n $log');
      row.add(log);
      if (stageOf(n) == 5) {
        table.write(
          '\n$c | $row | $expert | ${p.refinement(gun)}/${p.wallRank} | ${p.parts}',
        );
        row.clear();
        expert.clear();
      }
    }
    // ignore: avoid_print
    print(
      '$table\nThắng đầu $first/245 · 3★ đầu $triples/245 · Giỏi $restricted/$restricted trong ≤ $maxExpert lượt\n'
      'Đối chứng giỏi cùng tiến trình · Thắng đầu $skilledFirst/245 · 3★ đầu $skilledTriples/245',
    );
    expect(p.stars, hasLength(300));
    expect(p.apex, hasLength(7));
    expect(p.refined, hasLength(7));
    expect(p.wallRank, greaterThan(0));
    expect(first * 100, inInclusiveRange(40 * 245, 70 * 245));
    expect(triples * 2, lessThanOrEqualTo(245));
  }, timeout: const Timeout(Duration(minutes: 8)));
}
