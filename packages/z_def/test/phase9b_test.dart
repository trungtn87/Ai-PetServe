import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'core_rules_test.dart' show put;
import 'helpers.dart';
import 'save_comparison.dart';
import 'phase9_test.dart' show garden;

const gun = TowerType.gun, cannon = TowerType.cannon, ice = TowerType.ice;

Game trial(Challenge c, {Loadout? loadout, Progress? progress}) => Game(
  singleSoldierWaves().withChallenge(c),
  seed: 7,
  level: 16,
  progress: progress,
  loadout:
      loadout ??
      Loadout(towers: [gun, cannon, ice], skills: [Skill.strike, Skill.repair]),
);

void main() {
  test('Mốc sao theo máu thật, không làm tròn lên', () {
    expect([0, 499, 500, 899, 900].map((hp) => starsFor(hp, 1000)), [
      0,
      1,
      2,
      2,
      3,
    ]);
    for (final met in [true, false]) {
      expect(
        [
          0,
          599,
          600,
          1000,
        ].map((hp) => starsFor(hp, 1000, challengePassed: met)),
        [0, 1, met ? 3 : 2, met ? 3 : 2],
      );
    }
    final g = trial(const Challenge(ChallengeId.noRoots))..start();
    expect(g.stars, 0);
    for (int i = 0; i < 4; i++) {
      put(g, RobotType.breaker, 2, y: 13);
    }
    g.step();
    g.phase = Phase.won;
    expect([g.wallPercent, g.stars], [60, 3]);
    g.phase = Phase.battle;
    put(g, RobotType.soldier, 2, y: 13);
    g.step();
    g.phase = Phase.won;
    expect([g.wall, g.wallPercent, g.stars], [600, 59, 1]);
  });

  test('threeTowers · Đếm loại mang theo, kể cả khi chưa xây', () {
    const c = Challenge(ChallengeId.threeTowers);
    final p = garden(22)..recipes.add(Fusion.lava);
    for (final count in [1, 2, 3]) {
      final g = trial(
        c,
        progress: p,
        loadout: Loadout(
          towers: [gun, cannon, ice].take(count),
          fusion: Fusion.lava,
          skills: [],
        ),
      );
      expect(g.challengeMet, count <= 2);
    }
  });
  test('noMain · Cộng 5 trận, chốt riêng tên tháp ghép và tháp gốc', () {
    final p = garden(22)..recipes.add(Fusion.lava);
    for (int i = 0; i < 4; i++) {
      p.victories.add({'gun': 150, 'lava': 1});
    }
    expect(p.mainTower, isNull);
    p.victories.add({'lava': 600});
    expect(p.mainTower, 'lava');
    final c = Challenge(ChallengeId.noMain, main: p.mainTower);
    expect(c.label, 'Không mang Đạn napalm');
    expect(trial(c).challengeMet, isTrue);
    expect(
      trial(
        c,
        progress: p,
        loadout: Loadout(towers: [gun], skills: [], fusion: Fusion.lava),
      ).challengeMet,
      isFalse,
    );
    expect(
      trial(const Challenge(ChallengeId.noMain, main: 'gun')).challengeMet,
      isFalse,
    );
  });

  test('noRoots · Lệnh bị từ chối không làm hỏng, ghi đúng thời điểm dùng', () {
    final g = trial(const Challenge(ChallengeId.noRoots))..start();
    expect(g.cast(Skill.repair), isFalse);
    expect(g.strike(10), isTrue);
    expect(g.challengeMet, isTrue);
    put(g, RobotType.breaker, 3, y: 13);
    g.step();
    g.tick = 72 * hz;
    expect(g.cast(Skill.repair), isTrue);
    expect(g.challengeMet, isFalse);
    expect(g.starReasons.last, contains('Đã dùng Vá tường lúc 1:12'));
  });
  test('noSkills · Cả ba kỹ năng, không tính Bùng sức', () {
    for (final skill in Skill.values) {
      final g =
          trial(
              const Challenge(ChallengeId.noSkills),
              loadout: Loadout(towers: [gun], skills: [skill]),
            )
            ..build(2, gun)
            ..start();
      put(g, RobotType.soldier, 3, y: 13);
      g.step();
      expect(g.overload(2), isTrue);
      expect(g.challengeMet, isTrue);
      expect(g.cast(skill, 1), isTrue);
      expect(g.challengeMet, isFalse);
      expect(g.starReasons.last, contains(skill.label));
    }
  });
  test(
    'untouched · Khiên hấp thụ không mất sao, hồi rào không xóa lần trượt',
    () {
      final p = Progress()
        ..samples[Mutation.shield] = 100
        ..tech[Mutation.shield] = 1;
      final g = trial(const Challenge(ChallengeId.untouched), progress: p)
        ..start();
      put(g, RobotType.soldier, 3, y: 13);
      g.step();
      expect(g.challengeMet, isTrue);
      put(g, RobotType.breaker, 3, y: 13);
      g.step();
      expect(g.cast(Skill.repair), isTrue);
      expect(g.wall, g.maxWall);
      expect(g.challengeMet, isFalse);
    },
  );
  test('noBurst · Chỉ tính lệnh thành công', () {
    final g = trial(const Challenge(ChallengeId.noBurst))..build(2, gun);
    expect(g.overload(2), isFalse);
    expect(g.challengeMet, isTrue);
    g.start();
    expect(g.overload(2), isTrue);
    expect(g.challengeMet, isFalse);
  });
  test('steady · Chuẩn bị được bán, sau Bắt đầu kể cả lúc nghỉ đều tính', () {
    for (final sell in [false, true]) {
      final g = trial(const Challenge(ChallengeId.steady))
        ..build(2, gun)
        ..sell(2)
        ..build(2, gun)
        ..start();
      expect(g.challengeMet, isTrue);
      if (!sell) {
        g.steps(10 * hz);
        expect(g.phase, Phase.rest);
      }
      expect(sell ? g.sell(2) : g.move(2, 3), isTrue);
      expect(g.challengeMet, isFalse);
    }
  });
  test('feared · Chính xác 30%, tính cả tháp đã bán và sát thương kỹ năng', () {
    final g = trial(const Challenge(ChallengeId.feared, element: Element.cay))
      ..build(2, gun)
      ..build(3, cannon)
      ..start();
    g.history.first.credit(30000);
    g.history.last.credit(70000);
    expect(g.sell(2), isTrue);
    expect(g.challengeMet, isTrue);
    expect(g.challengeProgress, contains('30%'));
    // Lịch xuất hiện lệch tối đa 3 nhịp theo seed.
    g.steps(4);
    expect(g.strike(1), isTrue);
    expect(g.fearedPercent, lessThan(30));
    expect(g.challengeMet, isFalse);
  });
  test(
    'queen60 · Từ nhịp xuất hiện đến nhịp hạ, không tính thời gian dọn đàn',
    () {
      for (final extra in [0, 1]) {
        final g =
            Game(
                const Scenario(
                  [[]],
                  10,
                  {},
                  boss: true,
                  challenge: Challenge(ChallengeId.queen60),
                ),
                seed: 1,
                level: 20,
              )
              ..tick = 90 * hz
              ..start();
        expect(g.queenTicks, 0);
        g.mother!.core.hp = 1;
        g.tick += 60 * hz + extra;
        expect(g.challengeOnTrack, extra == 0);
        expect(g.strike(1), isTrue);
        expect(g.mother!.core.hp, 0);
        g.tick += 8 * hz;
        expect(g.queenTicks, 60 * hz + extra);
        expect(g.challengeMet, extra == 0);
      }
    },
  );

  test('Nước cần tháp ghép hợp lệ, mỗi đòn tính đúng một lần', () {
    final p = garden(22)..recipes.add(Fusion.rain);
    const c = Challenge(ChallengeId.feared, element: Element.nuoc);
    expect(c.accepts({ice}, null), isFalse);
    expect(c.accepts({ice}, Fusion.rain), isTrue);
    final g = trial(
      c,
      progress: p,
      loadout: Loadout(towers: [gun], fusion: Fusion.rain, skills: []),
    );
    expect(g.buildFusion(2), isTrue);
    expect(g.build(6, gun), isTrue);
    g.history.first.credit(30000);
    g.history.last.credit(70000);
    expect(g.fearedPercent, 30);
    expect(g.challengeMet, isTrue);
    final ids = <ChallengeId>{};
    for (int n = 106; n <= 200; n++) {
      final valid = Challenge.draw(
        n,
        RobotType.breaker,
        p.opened,
        null,
        null,
        p.recipes,
      )!;
      ids.add(valid.id);
      final banned = Challenge.draw(
        n,
        RobotType.breaker,
        p.opened,
        const TowerLimit.ban(ice),
        null,
        p.recipes,
      )!;
      expect(banned.id, isNot(ChallengeId.feared));
    }
    expect(ids, contains(ChallengeId.feared));
  });

  test('Luồng riêng, lọc theo chương, giới hạn, biến thể, tháp đã mở', () {
    final templates = loadTemplates(classic: true), levels = loadChapter();
    expect(levels.every((s) => s.challenge == null), isTrue);
    final ids = <ChallengeId>{};
    for (int n = 6; n <= 300; n++) {
      final t = templates[(chapterOf(n) - 2) % templates.length];
      Scenario generate([String? leader]) =>
          t.generate(n, levels.last, mainTower: leader);
      final a = generate('gun'), b = generate();
      expect(freezeScenario(a), freezeScenario(generate('gun')));
      expect(
        freezeScenario(a)..remove('challenge'),
        freezeScenario(b)..remove('challenge'),
      );
      expect(b.challenge?.id, isNot(ChallengeId.noMain));
      expect(a.challenge == null, n <= 15);
      if (n <= 15) continue;
      final c = a.challenge!;
      ids.add(c.id);
      if (c.id == ChallengeId.queen60) expect(stageOf(n), 5);
      if (c.id == ChallengeId.noMain) expect(a.limit?.banned, isNot(gun));
      if (c.id == ChallengeId.threeTowers) {
        expect(a.limit?.cap(5) ?? 5, greaterThan(3));
      }
      if (c.id == ChallengeId.feared) {
        expect(c.element, t.main.first.affinity.$1);
        expect(c.element, isNot(a.limit?.banned?.element));
        expect(c.element, isNot(Element.nuoc));
      }
      final thawed = thawScenario(freezeScenario(a));
      expect(thawed.challenge!.toJson(), c.toJson());
    }
    expect(ids, ChallengeId.values.toSet());
    for (int n = 16; n <= 120; n++) {
      final c = Challenge.draw(
        n,
        RobotType.heavy,
        {gun, cannon},
        const TowerLimit.ban(cannon),
        'lava',
        {Fusion.lava},
      )!;
      expect(
        c.id,
        isNot(
          isIn([
            ChallengeId.feared,
            ChallengeId.threeTowers,
            ChallengeId.noMain,
          ]),
        ),
      );
    }
  });

  test(
    '4041 · Giữ lịch và kỷ lục, thêm thử thách đúng một lần, thưởng sao mới',
    () {
      final raw = File('${packageRoot()}/test/fixtures/save_4041.json')
          .readAsStringSync();
      final p = Progress.decode(raw);
      final templates = loadTemplates(maps: false),
          economy = loadChapter().last;
      final old = jsonDecode(raw) as Map;
      expect(p.prepare(templates, economy), isTrue);
      for (final e in p.generated.entries) {
        expect(
          expandScenario(freezeScenario(e.value))..remove('challenge'),
          old['generated']['${e.key}'],
        );
        expect(
          e.value.challenge!.toJson(),
          templates[2]
              .generate(
                e.key,
                economy,
                opened: p.opened,
                mainTower: p.mainTower,
              )
              .challenge!
              .toJson(),
        );
      }
      final copy = Progress.decode(p.encode());
      copy.victories.clear();
      expect(copy.prepare(templates, economy), isFalse);
      expect(copy.stars[16], 3);
      expect(copy.stars[17], 2);
      Payout finish(int n, int stars) =>
          copy.finish(level: n, earnedStars: stars, killsReward: 0, waves: 4);
      final lower = finish(16, 2);
      expect(copy.stars[16], 3);
      expect(lower.newStars, 0);
      expect(finish(17, 3).parts, lower.parts + 30);
      expect(finish(17, 3).newStars, 0);
    },
  );

  test(
    'Phát lại giữ kết quả, thử thách và sao kể cả khi bài đã chuyển phiên bản',
    () {
      for (final use in [false, true]) {
        final g = trial(const Challenge(ChallengeId.noSkills))..build(2, gun);
        for (int i = 0; i < 4; i++) {
          g.start();
          if (i == 0 && use) g.strike(10);
          g.steps(10 * hz);
        }
        expect(g.stars, use ? 2 : 3);
        final copy = replay(singleSoldierWaves(), record(g));
        expect(
          [copy.stars, copy.wall, copy.tick, copy.starReasons],
          [g.stars, g.wall, g.tick, g.starReasons],
        );
        expect(record(copy), record(g));
        final old = jsonDecode(record(g)) as Map..remove('challenge');
        expect(replay(g.scenario, jsonEncode(old)).stars, 3);
      }
    },
  );
}
