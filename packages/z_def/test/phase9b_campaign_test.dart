import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';
import 'phase7_campaign_test.dart' hide main, bot;
import 'phase9_campaign_test.dart' as baseline;

Game expert(Progress p, Scenario s, int n, int attempt) {
  final c = s.challenge!;
  final order = build(p, s, attempt == 2 ? 3 : 2, n);
  const spore = TowerType.spore, vine = TowerType.vine, swamp = TowerType.swamp;
  final weak = TowerType.values
      .where((t) => t.element == c.element)
      .firstOrNull;
  final water = weak == ice;
  final enemies = s.enemies;
  final fusion =
      (water && attempt == 2 ? p.recipes.toList().reversed : p.recipes)
          .where(
            (f) =>
                f.allowed(s.limit, const []) &&
                f.name != c.main &&
                (water
                    ? f.other == ice || f.base == swamp
                    : attempt == 1 &&
                          c.id != ChallengeId.threeTowers &&
                          weak == null &&
                          (f == Fusion.toxicSwamp &&
                                  s.weather == Weather.rain ||
                              f == Fusion.toxicCloud &&
                                  enemies.contains(RobotType.moth) ||
                              f == Fusion.thornPoison &&
                                  enemies.contains(RobotType.worm))),
          )
          .firstOrNull;
  final counter =
      [
            if (water && (attempt > 1 || fusion == null)) swamp,
            if (attempt == 1 && weak == null) ...[
              if (s.weather == Weather.rain ||
                  enemies.contains(RobotType.digger))
                swamp,
              if (enemies.contains(RobotType.worm) ||
                  enemies.contains(RobotType.larva))
                spore,
              if (s.boss || enemies.contains(RobotType.runner)) vine,
            ],
          ]
          .where((t) => p.owns(t) && t.name != c.main && t != s.limit?.banned)
          .firstOrNull;
  final selected = <TowerType>{};
  for (final t in [
    if (!water && weak != null) weak,
    ?counter,
    if (attempt == 3) coil,
    ...order,
    ...preferred,
  ]) {
    if (!p.owns(t) ||
        t.name == c.main ||
        selected.length >= p.towerLimit - (fusion != null ? 1 : 0) ||
        c.id == ChallengeId.threeTowers && selected.length >= 3) {
      continue;
    }
    if (fusion?.allowed(s.limit, {...selected, t}) ??
        s.limit?.allows({...selected, t}) ??
        true) {
      selected.add(t);
    }
  }
  final replacement = [
    gun,
    coil,
    aa,
    cannon,
    beam,
    mortar,
    ice,
    spore,
    vine,
    swamp,
  ].where(selected.contains).first;
  // Đổi vị trí tháp đánh điểm yếu từ hai cánh vào giữa, rồi dùng cả bốn.
  final weakSlots = switch (attempt) {
    1 => const {0, 1},
    2 => const {2, 3},
    _ => const {0, 1, 2, 3},
  };
  final formation = [
    for (final (i, t) in order.indexed)
      if ((water ? weakSlots.contains(i) : i == 2) &&
          counter != null &&
          selected.contains(counter))
        counter
      else if (!water && weak != null && weakSlots.contains(i))
        weak
      else if (attempt == 3 && i >= 2 && i < 4 && selected.contains(coil))
        coil
      else if (selected.contains(t))
        t
      else
        replacement,
  ];
  final load = kit(p, formation);
  final gear = Loadout(
    towers: load.towers,
    fusion: fusion,
    modules: load.modules,
    skills: switch (c.id) {
      ChallengeId.noSkills => [],
      ChallengeId.noRoots || ChallengeId.untouched => [Skill.strike, Skill.emp],
      _ => load.skills,
    },
  );
  return baseline.player.play(
    s,
    p,
    gear,
    number: n,
    upgrades: true,
    formation: formation,
    fusionIndex: fusion == null
        ? null
        : water
        ? [2, 0, 3][attempt - 1]
        : 3,
    podsFirst: c.id == ChallengeId.queen60 ? attempt == 2 : null,
    // Chế độ thao tác mỗi 4 giây của bot có sẵn không bấm Bùng sức.
    novice: c.id == ChallengeId.noBurst,
  );
}

enum Strategy { normal, fixed, fixedNew, skilled }

/// Đội cố định có tháp mới: Máy phun độc thay Quạt lốc (thay Đại bác khi chương có
/// quái bay), Bể axit thay hai ô Súng liên thanh cuối khi đã mở.
Game fixedNew(Progress p, Scenario s, int n) {
  final order = build(p, s, 2, n);
  final air = templates[(chapterOf(n) - 2) % 10].main.contains(
    RobotType.flying,
  );
  bool fits(Iterable<TowerType> types) =>
      (s.limit?.allows(types.toSet()) ?? true) &&
      types.toSet().length <= p.towerLimit;
  final out = [...order];
  const spore = TowerType.spore, swamp = TowerType.swamp;
  final swap = air ? cannon : aa;
  if (p.owns(spore) && fits([for (final t in out) t == swap ? spore : t])) {
    for (int i = 0; i < out.length; i++) {
      if (out[i] == swap) out[i] = spore;
    }
  }
  if (p.owns(swamp) && fits([...out.take(6), swamp])) {
    out[6] = swamp;
    out[7] = swamp;
  }
  final types = out.toSet().toList();
  final load = kit(p, types);
  final recipe = p.recipes
      .where((f) => f.allowed(s.limit, types) && types.length < p.towerLimit)
      .firstOrNull;
  return ChapterBot(catalog).play(
    s,
    p,
    Loadout(
      towers: types,
      skills: load.skills,
      modules: load.modules,
      fusion: recipe,
    ),
    number: n,
    upgrades: true,
    formation: out,
    fusionIndex: recipe == null ? null : 3,
  );
}

class Report {
  int firstWins = 0, maxAttempts = 0, hardest = 0;
  final weather = <Weather, int>{}, successes = <Weather, int>{};
  final opened = <TowerType, int>{}, picked = <TowerType, int>{};
  final pests = <RobotType, int>{}, most = <RobotType, int>{};
  final recipes = <Fusion>{};
  // Theo bản đồ: số chương, số bài đo, số bài đạt và lượt nhiều nhất.
  final layouts = <MapLayout, int>{}, mapLevels = <MapLayout, int>{};
  final mapSuccesses = <MapLayout, int>{}, mapMost = <MapLayout, int>{};
  final total = <ChallengeId, int>{};
  final stuck = <int>[];
  final triples = <ChallengeId, int>{};
  int get count => triples.values.fold(0, (sum, v) => sum + v);
}

void finish(Progress p, Game g) {
  p.finish(
    level: g.level,
    earnedStars: g.stars,
    killsReward: g.partsFromKills,
    waves: g.durations.length,
    stats: g.matchStats,
    day: DateTime(2026, 12, 23),
  );
}

Report campaign(Strategy strategy, Game last, {bool maps = false}) {
  final report = Report();
  final chapters = loadTemplates(maps: maps);
  final p = Progress.decode(last.progress.encode());
  finish(p, last);
  for (int n = 6; n <= 300; n++) {
    if (stageOf(n) == 1) p.prepare(chapters, levels.last);
    final s = p.generated[n]!;
    final measured = chapterOf(n) >= 12;
    final id = s.challenge?.id;
    final pests = s.enemies.where((r) => r.gardenPest);
    final built = <TowerType>{};
    if (measured) {
      if (stageOf(n) == 1) {
        report.weather.update(s.weather, (v) => v + 1, ifAbsent: () => 1);
        report.layouts.update(s.layout, (v) => v + 1, ifAbsent: () => 1);
      }
      report.mapLevels.update(s.layout, (v) => v + 1, ifAbsent: () => 1);
      for (final t in p.opened.where((t) => t.index >= 7)) {
        report.opened.update(t, (v) => v + 1, ifAbsent: () => 1);
      }
      for (final t in pests) {
        report.pests.update(t, (v) => v + 1, ifAbsent: () => 1);
      }
    }
    if (measured) report.total[id!] = (report.total[id] ?? 0) + 1;
    // Mỗi lượt đều ghi thưởng, kháng và lịch sử thật, kể cả khi thua.
    // Chỉ lượt đầu của hai bot đối chứng được tính vào bảng.
    final attempts = strategy == Strategy.skilled ? 3 : 100;
    for (int attempt = 1; attempt <= attempts; attempt++) {
      baseline.prepare(
        p,
        expanded: strategy == Strategy.skilled || strategy == Strategy.fixedNew,
      );
      // Đối chứng luôn dùng k=2 ở lượt đo. Khi thua, dùng lượt gỡ k=3
      // có sẵn của giai đoạn 9 để mở bài tiếp theo trên chính tiến trình này.
      final Game game;
      if (measured && strategy == Strategy.fixedNew) {
        // Lượt gỡ dùng bot giỏi để mở bài tiếp, chỉ lượt đầu được tính.
        game = attempt == 1
            ? fixedNew(p, s, n)
            : expert(p, s, n, 1 + (attempt - 2) % 3);
      } else if (!measured ||
          strategy == Strategy.fixed ||
          strategy == Strategy.fixedNew) {
        game = baseline.run(p, s, n, attempt.isOdd ? 2 : 3, control: true);
      } else if (strategy == Strategy.normal) {
        // Lặp chuỗi 1, 2, 3 của giai đoạn 9 nếu chưa mở được bài tiếp.
        game = baseline.run(p, s, n, 1 + (attempt - 1) % 3);
      } else {
        game = expert(p, s, n, attempt);
      }
      finish(p, game);
      if (measured) {
        for (final t in game.history) {
          if (t.fusion != null) {
            report.recipes.add(t.fusion!);
          } else if (t.type.index >= 7 && built.add(t.type)) {
            report.picked.update(t.type, (v) => v + 1, ifAbsent: () => 1);
          }
        }
        for (final t in pests) {
          report.most.update(
            t,
            (v) => attempt > v ? attempt : v,
            ifAbsent: () => attempt,
          );
        }
        if (strategy == Strategy.normal
            ? attempt == 1 && game.stars > 0
            : game.stars == 3 &&
                  (attempt == 1 || strategy == Strategy.skilled)) {
          report.successes.update(s.weather, (v) => v + 1, ifAbsent: () => 1);
          report.mapSuccesses.update(s.layout, (v) => v + 1, ifAbsent: () => 1);
        }
        report.mapMost.update(
          s.layout,
          (v) => attempt > v ? attempt : v,
          ifAbsent: () => attempt,
        );
      }
      if (measured && attempt > report.maxAttempts) {
        report.maxAttempts = attempt;
        report.hardest = n;
      }
      if (measured && attempt == 1 && game.stars > 0) report.firstWins++;
      if (measured &&
          game.stars == 3 &&
          (strategy == Strategy.skilled || attempt == 1)) {
        report.triples[id!] = (report.triples[id] ?? 0) + 1;
      }
      if (strategy == Strategy.skilled && measured) {
        if (attempt == 3 && game.stars < 3) {
          // ignore: avoid_print
          print(
            'Trượt $n · ${s.layout.label} · ${s.limit?.label} · ${game.starReasons}',
          );
        }
        if (game.stars < 3) continue;
        if (stageOf(n) == 5) expect(replay(s, record(game)).stars, game.stars);
      }
      if (game.stars > 0) break;
    }
    if (maps && !p.stars.containsKey(n)) {
      // Chỉ khi đo bản đồ: ghi bài kẹt rồi cho qua để đo tiếp.
      report.stuck.add(n);
      p.finish(level: n, earnedStars: 1, killsReward: 0, waves: 1);
    }
    expect(p.stars.containsKey(n), isTrue, reason: '$strategy bài $n');
  }
  return report;
}

void main() {
  test('10 · Ba tiến trình riêng từ bài 5 đến Chương 60', () {
    final last = ChapterReport(levels, compare: false).experts.last.game;
    final fixed = campaign(Strategy.fixed, last);
    final skilled = campaign(Strategy.skilled, last);
    final normal = campaign(Strategy.normal, last);
    final table = StringBuffer(
      'Thử thách | Số bài (cố định / giỏi) | Cố định 3★ đầu | Giỏi 3★ trong 3 lượt',
    );
    for (final id in ChallengeId.values) {
      table.write(
        '\n${id.name} | ${fixed.total[id]} / ${skilled.total[id]} | ${fixed.triples[id] ?? 0} | ${skilled.triples[id] ?? 0}',
      );
    }
    // ignore: avoid_print
    print(
      '$table\nThường thắng đầu ${normal.firstWins}/245 · Cố định 3★ đầu ${fixed.count}/245 · Giỏi 3★ trong 3 lượt ${skilled.count}/245',
    );
    for (final (name, r) in [
      ('Thường', normal),
      ('Cố định', fixed),
      ('Giỏi', skilled),
    ]) {
      // ignore: avoid_print
      print('$name · nhiều nhất ${r.maxAttempts} lượt ở bài ${r.hardest}');
      expect(r.total.values.reduce((a, b) => a + b), 245);
      expect(r.total.keys, containsAll(ChallengeId.values));
    }
    // ignore: avoid_print
    print(
      'Thời tiết | Chương (thường / cố định / giỏi) | Thường thắng đầu | Cố định 3★ đầu | Giỏi 3★ ≤3',
    );
    for (final w in Weather.values) {
      // ignore: avoid_print
      print(
        '${w.label} | ${normal.weather[w]} / ${fixed.weather[w]} / ${skilled.weather[w]} | ${normal.successes[w] ?? 0} | ${fixed.successes[w] ?? 0} | ${skilled.successes[w] ?? 0}',
      );
    }
    // ignore: avoid_print
    print('Giỏi · ${skilled.picked} / ${skilled.opened} · ${skilled.recipes}');
    for (final r in skilled.pests.keys) {
      // ignore: avoid_print
      print(
        '${r.label} | ${skilled.pests[r]} | ${normal.most[r]} / ${fixed.most[r]} / ${skilled.most[r]}',
      );
    }
    for (final report in [normal, fixed, skilled]) {
      for (final pest in [RobotType.nest, RobotType.worm]) {
        expect(report.most[pest], lessThanOrEqualTo(3), reason: pest.label);
      }
      expect(report.weather.values.reduce((a, b) => a + b), 49);
    }
    for (final t in TowerType.values.skip(7)) {
      expect(
        (skilled.picked[t] ?? 0) * 10,
        greaterThanOrEqualTo(skilled.opened[t]!),
        reason: t.label,
      );
    }
    expect(
      skilled.recipes,
      containsAll([Fusion.toxicCloud, Fusion.toxicSwamp, Fusion.thornPoison]),
    );
    expect(normal.firstWins * 100, inInclusiveRange(40 * 245, 70 * 245));
    expect(fixed.count * 100, lessThanOrEqualTo(60 * 245));
    expect(skilled.count * 100, greaterThanOrEqualTo(90 * 245));
    for (final e in skilled.total.entries) {
      expect(
        4 * (skilled.triples[e.key] ?? 0),
        greaterThanOrEqualTo(3 * e.value),
        reason: e.key.name,
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
