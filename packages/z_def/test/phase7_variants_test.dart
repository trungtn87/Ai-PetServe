import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';

import 'helpers.dart';

void main() {
  final templates = loadTemplates(maps: false), economy = loadChapter().last;
  Scenario level(int n) =>
      templates[(chapterOf(n) - 2) % 10].generate(n, economy);

  test('Biến thể chương xa · số lượng, bậc, giới hạn và lưu lại', () {
    for (int n = 6; n <= 400; n++) {
      final c = chapterOf(n), s = level(n);
      final expected = Variant.countFor(c);
      if (c < 12) {
        expect(s.variants, isEmpty, reason: 'Bài $n');
        continue;
      }
      final stageLimit = s.limit != null && !s.has(Variant.ban);
      expect(
        s.variants,
        hasLength(stageLimit ? 1 : expected),
        reason: 'Bài $n',
      );
      expect(s.variants.toSet(), hasLength(s.variants.length));
      expect(s.surge, Variant.surgeFor(c));
      expect(s.step, c >= 22 ? (c - 12) ~/ 10 : 0);
      if (s.has(Variant.ban)) {
        expect(s.limit?.banned, isNotNull);
        expect(stageOf(n), isNot(5));
      }
      if (s.has(Variant.slots)) expect(stageLimit, isFalse);
      // Cùng seed ra cùng biến thể. Lưu rồi mở lại giữ nguyên.
      final again = level(n);
      expect(again.variants, s.variants);
      final thawed = thawScenario(freezeScenario(s));
      expect(thawed.variants, s.variants);
      expect([thawed.surge, thawed.step], [s.surge, s.step]);
      expect(thawed.limit?.code, s.limit?.code);
    }
    expect(Variant.countFor(11), 0);
    expect(Variant.countFor(12), 1);
    expect(Variant.countFor(22), 2);
    expect(Variant.countFor(32), 3);
    expect(Variant.countFor(42), 4);
    expect(Variant.countFor(90), 4);
    expect(Variant.surgeFor(51), 0);
    expect(Variant.surgeFor(52), 1);
    expect(Variant.health.label(1), 'Máu quái +20%');
    expect(Variant.damage.damageCut(20), 50);
  });

  test('Biến thể đổi đúng chỉ số trận', () {
    Scenario only(Variant v, {int surge = 0}) {
      final s = level(60);
      return Scenario(
        s.waves,
        s.restSeconds,
        s.rewards,
        parts: s.parts,
        hpPercent: 200,
        variants: [v],
        surge: surge,
      );
    }

    final plain = Game(level(60).withoutLimit(), seed: 1);
    expect(only(Variant.health).robotHp, 230);
    expect(only(Variant.health, surge: 2).robotHp, 250);
    expect(Game(only(Variant.wall), seed: 1).maxWall, 850);
    expect(Game(only(Variant.power), seed: 1).income, 3.2);
    expect(Game(only(Variant.slots), seed: 1).positions, [2, 3, 5, 6]);
    expect(only(Variant.speed).speedTenths, 11);
    expect(
      Game(only(Variant.damage), seed: 1).preview(1, TowerType.gun).factor,
      closeTo(.9, 1e-9),
    );
    expect(plain.preview(1, TowerType.gun).factor, 1);
  });

  test('Thưởng biến thể và quái tiến hóa mạnh dần', () {
    Progress open() {
      final p = Progress();
      for (int i = 1; i < 60; i++) {
        p.stars[i] = 1;
      }
      return p;
    }

    final p = open()..generated[60] = level(60);
    final withVariants = p.generated[60]!.variants.length;
    expect(withVariants, greaterThan(0));
    final a = p.finish(level: 60, earnedStars: 0, killsReward: 200, waves: 2);
    final plain = open().finish(
      level: 60,
      earnedStars: 0,
      killsReward: 200,
      waves: 2,
    );
    expect(a.parts, plain.parts * (100 + 15 * withVariants) ~/ 100);

    expect(Evolution.cap(105), 2);
    expect(Evolution.cap(106), 3);
    expect(Evolution.cap(206), 4);
    final e = Evolution();
    final day = DateTime(2026, 12, 22);
    for (final (i, m) in Mutation.values.indexed) {
      e.history.add(Discovery(100 + i, day, m, ''));
    }
    expect(e.at(105), hasLength(2));
    expect(e.at(110), hasLength(3));
    expect(e.at(210), hasLength(4));

    final strong = Robot(
      1,
      RobotType.soldier,
      1,
      mutation: Mutation.armor,
      step: 2,
    );
    expect(strong.baseArmor, 5);
    final shielded = Robot(
      2,
      RobotType.soldier,
      1,
      mutation: Mutation.shield,
      step: 1,
    );
    expect(shielded.shield, 70000);
  });
}
