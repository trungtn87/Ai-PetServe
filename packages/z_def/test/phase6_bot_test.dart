import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'bot_labels.dart';

import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/chapter_bot.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';
import 'package:z_def/core/rng.dart';

import 'helpers.dart';

const gun = TowerType.gun,
    cannon = TowerType.cannon,
    aa = TowerType.antiAir,
    beam = TowerType.beam,
    coil = TowerType.coil,
    mortar = TowerType.mortar,
    ice = TowerType.ice;

// Kế hoạch định trước theo trinh sát. Đặt lần lượt 2, 6, 3, 5,
// hai cánh nếu mở, sau đó hai ụ hàng 13 nếu đã mua.
List<TowerType> formation(int chapter, bool boss) => switch (chapter) {
  2 => [gun, cannon, cannon, gun, aa, cannon, beam, beam],
  3 => [gun, cannon, coil, aa, gun, cannon],
  4 => [aa, aa, gun, cannon, boss ? aa : cannon, coil],
  5 =>
    boss
        ? [gun, cannon, aa, gun, cannon, aa]
        : [gun, gun, cannon, aa, mortar, coil],
  6 => [gun, gun, cannon, aa, cannon, coil],
  7 => [aa, aa, cannon, cannon, gun, coil],
  8 => [
    gun,
    gun,
    aa,
    cannon,
    coil,
    cannon,
    if (boss) ...[cannon, cannon],
  ],
  9 => boss ? [aa, gun, cannon, cannon, gun, gun] : [gun, gun, aa, coil],
  10 => [gun, cannon, cannon, gun, aa, coil],
  11 =>
    boss
        ? [gun, gun, cannon, cannon, gun, coil, aa, aa]
        : [gun, cannon, gun, cannon, coil, aa],
  _ => throw ArgumentError.value(chapter),
};

Loadout equipment(List<TowerType> types, {bool novice = false}) => Loadout(
  towers: types,
  skills: [Skill.strike, Skill.repair],
  modules: {
    for (final t in types)
      t: switch (t) {
        gun => novice ? 'pierce' : 'chain',
        cannon => novice ? 'fire' : 'cluster',
        aa => 'twin',
        beam => 'split',
        coil => 'capacitor',
        mortar => 'penetrator',
        ice => 'brittle',
        TowerType.spore => 'toxin',
        TowerType.vine => 'knot',
        TowerType.swamp => 'silt',
        TowerType.seer => 'lens',
        TowerType.jar => 'glue',
        TowerType.kennel => 'fangs',
      },
  },
);

void settle(Progress p, Game g) {
  p.finish(
    level: g.level,
    earnedStars: g.stars,
    killsReward: g.partsFromKills,
    waves: g.durations.length,
    stats: g.matchStats,
    day: DateTime(2026, 12, 22),
  );
}

// Cùng mốc chơi lại Chương 1 của giai đoạn 5. Mua tháp mới
// bằng thưởng đã kiếm. Mỗi phép so có cùng cấp, số dư và lịch sử.
void buy(Progress p, int Function(Upgrade) target) {
  for (final u in catalog.where((u) => u.unlocked(p))) {
    while (u.rank(p) < target(u)) {
      if (!u.buy(p)) fail('Thiếu linh kiện mua ${u.label}');
    }
  }
}

final bot = ChapterBot(catalog, legacyRules: true);
// Đối chứng 4038 chạy luật cũ nên giữ lịch và Nữ chúa của bản đó.
final levels = loadChapter(), templates = loadTemplates(classic: true);
final noviceKit = equipment([gun, aa, cannon], novice: true);

int retry(Game first, Loadout kit) {
  final p = Progress.decode(first.progress.encode());
  var g = first;
  final plan = [
    for (final id in [
      'turret',
      'wall',
      'battery',
      'generator',
      'chain',
      'cluster',
      'repair',
      'recovery',
      'gun',
      'cannon',
      'twin',
      'antiAir',
      'strike',
    ])
      ...catalog.where((u) => u.id == id),
  ];
  for (int attempt = 1; attempt <= 5; attempt++) {
    if (g.stars > 0) return attempt;
    settle(p, g);
    if (attempt == 5) break;
    expect(bot.spend(p, plan), greaterThan(0), reason: 'Bài ${g.level}');
    g = bot.play(
      g.scenario,
      p,
      kit,
      number: g.level,
      novice: true,
      upgrades: true,
    );
  }
  fail('Chưa thắng bài ${g.level} trong 5 lần');
}

void main() {
  test('Giai đoạn 6 · lần đầu, đối chứng không nâng, bot kém và phát lại 50 bài', () {
    final tournament = Tournament();
    final p = ChapterReport(
      levels,
      legacyRules: true,
    ).comparisons.last.best.progress;
    int triples = 0, losses = 0, value = 0, longest = 0, attempts = 0;
    final table = StringBuffer(
      'Chương.Bài | Giỏi ★ tường | Không nâng ★ tường | Kém ★ lượt qua | Dư >200 (s) | Trận (s) | Giây/đợt\n',
    );
    for (int n = 6; n <= 55; n++) {
      final c = chapterOf(n);
      final s = templates[c - 2]
          .generate(n, levels.last)
          .withoutLimit(); // Đối chứng 4038
      final order = formation(c, s.boss), kit = equipment(order);
      buy(
        p,
        (u) => switch (u.category) {
          Category.tower => 6,
          Category.module => 1,
          Category.ammo when c >= 6 => 2,
          _ => 0,
        },
      );
      // Như nhánh trùm ở giai đoạn 5, tách những món chỉ dùng
      // cho phép thử này và trừ đúng chi phí ra khỏi quỹ.
      final start = Progress.decode(p.encode());
      buy(
        start,
        (u) => switch (u.category) {
          Category.passive when u.id == 'turret' =>
            order.length - (c == 9 ? 4 : 6),
          Category.ammo when c == 8 => 4,
          Category.ammo when c == 6 && s.boss => 3,
          _ => 0,
        },
      );
      int excess = 0, peak = 0;
      final g = bot.play(
        s,
        start,
        kit,
        number: n,
        formation: order,
        skipRest: !s.boss,
        upgrades: true,
        onTick: (g) {
          excess = g.energy > 200 ? excess + 1 : 0;
          peak = max(peak, excess);
        },
      );
      final control = bot.play(
        s,
        start,
        kit,
        number: n,
        formation: order,
        skipRest: !s.boss,
      );
      final novice = bot.play(
        s,
        start,
        noviceKit,
        number: n,
        novice: true,
        upgrades: true,
      );
      final tries = retry(novice, kit);
      attempts = max(attempts, tries);
      longest = max(longest, peak);
      if (g.stars == 3) triples++;
      if (novice.stars == 0) losses++;
      if (g.stars > control.stars ||
          (g.wall - control.wall) * 100 >= 15 * g.maxWall) {
        value++;
      }
      String seconds(int d) => (d / hz).toStringAsFixed(1);
      table.writeln(
        '$c.${stageOf(n)} | ${g.stars}★ ${g.wall}/${g.maxWall} | ${control.stars}★ ${control.wall} | ${novice.stars}★ $tries | ${seconds(peak)} | ${seconds(g.tick)} | ${g.durations.map(seconds).join(" / ")}',
      );
      expect(g.phase, Phase.won, reason: table.toString());
      expect(g.durations, hasLength(s.waves.length));
      expect(
        g.durations,
        everyElement(inInclusiveRange(40 * hz, 70 * hz)),
        reason: table.toString(),
      );
      if (s.boss) {
        expect(
          g.tick,
          inInclusiveRange(300 * hz, 360 * hz),
          reason: table.toString(),
        );
      }
      final copy = replay(s, record(g));
      expect(record(copy), record(g));
      expect(
        [
          copy.wall,
          copy.energy,
          copy.durations,
          copy.matchStats.toJson(),
          copy.bonus,
        ],
        [g.wall, g.energy, g.durations, g.matchStats.toJson(), g.bonus],
      );
      tournament.compare(g, order);
      p.parts = start.parts;
      settle(p, g);
    }
    table.writeln(
      '3★ $triples/50 · Kém thua $losses/50 · Lượt qua ≤ $attempts · Nâng có ích $value/50 · Dư >200 tối đa ${longest / hz}s',
    );
    // ignore: avoid_print
    print(table);
    expect(triples, lessThanOrEqualTo(20));
    expect(losses, greaterThanOrEqualTo(20));
    expect(value, greaterThanOrEqualTo(25));
    expect(longest, lessThanOrEqualTo(20 * hz));
    tournament.verify();
  }, timeout: const Timeout(Duration(minutes: 12)));
  test('Giữ thêm ít nhất 8% tường khi bật từng cặp', () {
    final rows = StringBuffer('Phối hợp | Tắt | Bật | Giữ thêm / 1000\n');
    for (final (combo, towers, type, count, hp, module) in [
      (Combo.blast, [ice, cannon], RobotType.heavy, 3, 250, null),
      (Combo.burn, [cannon, gun], RobotType.heavy, 3, 300, Module.fire),
      (Combo.ramp, [beam, ice], RobotType.digger, 25, 180, Module.split),
      (Combo.ion, [beam, coil], RobotType.shielder, 25, 400, Module.ion),
    ]) {
      final off = duel(towers, type, count, hp, module: module, synergy: false);
      final on = duel(towers, type, count, hp, module: module);
      final delta = on.wall - off.wall;
      rows.writeln('${combo.botLabel} | ${off.wall} | ${on.wall} | $delta');
      expect(on.commands, off.commands);
      expect(off.bonus, isEmpty);
      expect(on.bonus[combo], greaterThan(0));
      expect(delta, greaterThanOrEqualTo(80), reason: rows.toString());
    }
    // ignore: avoid_print
    print(rows);
  });
  test('Thay một quân bằng robot chuyên dụng, mất ít nhất 10% rồi lấy lại', () {
    final rows = StringBuffer(
      'Robot | Thường | Chuyên dụng | Có cách trị / 1000\n',
    );
    for (final (t, type, base, count, hp, mod) in [
      (cannon, RobotType.engineer, RobotType.breaker, 9, 280, Module.fire),
      (gun, RobotType.digger, RobotType.soldier, 8, 240, Module.chain),
      (gun, RobotType.shielder, RobotType.soldier, 8, 320, Module.chain),
    ]) {
      final regular = duel([t], base, count, hp, escort: base);
      final challenge = duel([t], base, count, hp, escort: type);
      final answer = duel(
        [t],
        base,
        count,
        hp,
        escort: type,
        module: mod,
        emp: type == RobotType.shielder,
      );
      rows.writeln(
        '${type.botLabel} | ${regular.wall} | ${challenge.wall} | ${answer.wall}',
      );
      expect(
        regular.wall - challenge.wall,
        greaterThanOrEqualTo(100),
        reason: rows.toString(),
      );
      expect(
        answer.wall,
        greaterThanOrEqualTo(regular.wall),
        reason: rows.toString(),
      );
    }
    // ignore: avoid_print
    print(rows);
  });
}

// Cô lập một cột, giữ seed, cấp, lịch và lệnh cố định khi tắt phối hợp.
Game duel(
  List<TowerType> types,
  RobotType type,
  int count,
  int hp, {
  bool synergy = true,
  RobotType? escort,
  Module? module,
  bool emp = false,
}) {
  final p = Progress()..passives[Passive.battery] = 5;
  for (int n = 1; n <= 15; n++) {
    p.stars[n] = 1;
  }
  p.legacy.addAll(towerUnlock.keys.take(7).where((t) => towerUnlock[t]! > 0));
  if (module == Module.split) p.ammo[ice] = 5;
  if (module != null) p.modules[module.name] = 1;
  final s = Scenario(
    [
      [
        for (int i = 0; i < count; i++)
          (tick: 0, column: module == Module.split ? 3 : 2, type: type),
        if (escort != null) (tick: 0, column: 2, type: escort),
      ],
    ],
    10,
    {},
    hpPercent: hp,
  );
  final loadout = Loadout(
    towers: types,
    skills: [if (emp) Skill.emp],
    modules: {if (module != null) module.owner: module.name},
  );
  expect(loadout.allowed(p, catalog), isTrue);
  final g = Game(s, seed: 1, progress: p, synergies: synergy, loadout: loadout);
  for (final (i, t) in types.indexed) {
    expect(g.build(i + 2, t), isTrue);
  }
  g.start();
  while (!g.over && g.tick < 150 * hz) {
    g.step();
    if (emp && g.robots.any((r) => r.shield > 0)) {
      g.cast(Skill.emp);
    }
  }
  expect(g.over, isTrue);
  return g;
}

// So lại sau khi đã có đủ cấp vũ khí, giữ số ô, bị động,
// biến đổi và thời gian nghỉ của chính trận đầu.
class Tournament {
  final selected = <TowerType, int>{};
  final shares = <TowerType, double>{};
  final chapters = <TowerType, Set<int>>{};
  int runs = 0;
  final rows = StringBuffer(
    'Đo bộ đồ | Số bộ | Tường | Đồng hạng | Đại diện\n',
  );
  void compare(Game first, List<TowerType> order) {
    final p = Progress.decode(first.progress.encode())..parts = 100000;
    buy(
      p,
      (u) => switch (u.category) {
        Category.tower ||
        Category.ammo ||
        Category.module ||
        Category.active => u.cap,
        _ => 0,
      },
    );
    final n = first.level, c = chapterOf(n), s = first.scenario;
    final main = templates[c - 2].main;
    final enemies = s.enemies;
    // Đo lại giải đấu của giai đoạn 6 với các tháp có từ giai đoạn 10.
    final available = TowerType.values
        .take(10)
        .where((t) => towerUnlock[t]! < n);
    final tied = <Set<TowerType>>[];
    int best = 0, total = 0;
    void play(Loadout kit, [List<TowerType>? build]) {
      final g = bot.play(
        s,
        p,
        kit,
        number: n,
        formation: build,
        skipRest: !s.boss,
        upgrades: true,
      );
      runs++;
      total++;
      if (g.wall > best) {
        tied.clear();
        best = g.wall;
      }
      if (g.wall == best) tied.add(kit.towers);
    }

    play(first.loadout, order);
    // Mỗi tập tháp hợp lệ có một thứ tự xây theo seed, tránh
    // để Súng máy luôn được đặt trước chỉ vì vị trí trong enum.
    for (int mask = 1; mask < 1 << available.length; mask++) {
      final types = [
        for (final t in available)
          if (mask >> t.index & 1 == 1) t,
      ];
      if (types.length > p.towerLimit ||
          types.length > first.positions.length) {
        continue;
      }
      SeededRng(n * 127 + mask).shuffle(types);
      play(
        Loadout(
          towers: types,
          skills: first.loadout.skills,
          modules: {
            for (final t in types)
              t: switch (t) {
                gun => main.contains(RobotType.heavy) ? 'pierce' : 'chain',
                cannon =>
                  enemies.contains(RobotType.engineer) ? 'fire' : 'cluster',
                aa => main.contains(RobotType.flying) ? 'burst' : 'twin',
                beam =>
                  enemies.contains(RobotType.shielder) ||
                          first.mutations.contains(Mutation.shield)
                      ? 'ion'
                      : 'split',
                ice => 'brittle',
                TowerType.spore => 'toxin',
                TowerType.vine => 'knot',
                TowerType.swamp => 'silt',
                TowerType.seer => 'lens',
                TowerType.jar => 'glue',
                TowerType.kennel => 'fangs',
                coil => main.contains(RobotType.swarm) ? 'capacitor' : 'surge',
                mortar =>
                  main.contains(RobotType.heavy) ? 'penetrator' : 'smoke',
              },
          },
        ),
      );
    }
    expect(best, greaterThan(0));
    // Mỗi bài đúng một phiếu. In cả số đo chia đều phiếu cho
    // tất cả bộ cùng máu tường để kiểm tra ảnh hưởng của việc rút thăm.
    // Mỗi bài độc lập, không đổi kết quả khi chạy riêng hay đổi thứ tự.
    SeededRng(n).shuffle(tied);
    final winner = tied.first;
    for (final t in available) {
      shares[t] =
          (shares[t] ?? 0) +
          tied.where((kit) => kit.contains(t)).length / tied.length;
      if (winner.contains(t)) {
        selected[t] = (selected[t] ?? 0) + 1;
        (chapters[t] ??= {}).add(c);
      }
    }
    rows.writeln(
      '$c.${stageOf(n)} | $total | $best | ${tied.length} | ${winner.map((t) => t.botLabel).join(" + ")}',
    );
  }

  void verify() {
    rows.writeln('$runs ván | Số bài / 50 | Chia đều đồng hạng | Chương');
    for (final t in TowerType.values) {
      rows.writeln(
        '${t.botLabel} | ${selected[t] ?? 0} | ${shares[t]?.toStringAsFixed(2)} | ${chapters[t]}',
      );
    }
    // ignore: avoid_print
    print(rows);
    for (final t in [coil, mortar]) {
      expect(
        chapters[t]?.length ?? 0,
        greaterThanOrEqualTo(2),
        reason: t.label,
      );
    }
    expect(selected.values, everyElement(lessThanOrEqualTo(35)));
    expect(shares.values, everyElement(lessThanOrEqualTo(35)));
  }
}
