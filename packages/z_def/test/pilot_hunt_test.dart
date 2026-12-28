import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/bosses.dart';
import 'package:z_def/core/pilot.dart';
import 'package:z_def/core/progress.dart';

PilotRun hunt(int rank) =>
    PilotRun.hunt(rank: rank, level: Hangar.recommended(rank), seed: 17);

void main() {
  final day = DateTime(2026, 12, 27);
  test('Cộng cả lõi sao và lõi săn, chỉ thưởng kinh nghiệm một lần', () {
    final p = Progress()..hangar.floor = 5;
    for (int n = 1; n <= 60; n++) {
      p.stars[n] = 2;
    }
    final kind = Hangar.huntCore(1);
    final before = p.coresEarned(kind);
    for (int n = 56; n <= 60; n++) {
      p.stars[n] = 3;
    }
    expect(p.starCores(kind), 1);
    expect(p.coresEarned(kind), before + 1);
    final win = hunt(1)
      ..won = true
      ..felled = 4;
    final pay = p.settlePilot(win, day);
    expect(p.settlePilot(win, day), pay);
    expect(p.command.xp, 240);
    expect(p.coresEarned(kind), before + 2);
    final saved = Progress.decode(p.encode());
    expect(saved.coresEarned(kind), before + 2);
    expect(saved.command.xp, 240);
    final loss = hunt(2)
      ..lost = true
      ..felled = 2;
    saved.settlePilot(loss, day);
    saved.settlePilot(loss, day);
    expect(saved.command.xp, 360);
    expect(saved.coresEarned(kind), before + 2);
  });

  test('Bốn sân, không có luật tầng, mang món, bỏ khiên và vá giáp', () {
    for (final rank in [1, 4, 7, 10]) {
      final r = hunt(rank);
      expect(r.floor, 4 * rank);
      expect(r.rule, FloorRule.none);
      expect(
        r.rageAt,
        rank == 10
            ? 1
            : rank >= 4
            ? .75
            : .5,
      );
      expect(r.gifts, [MechGift.power, MechGift.barrel, MechGift.rate]);
      for (int i = 0; i < 4; i++) {
        expect(r.act, i);
        expect(r.scene, r.script[i]);
        expect(r.bossKind, BossKind.at(i));
        for (int t = 1; t <= 16 * pilotHz; t++) {
          r.step();
          if (t == pilotHz) {
            expect(r.prey.any((e) => e.kind == Prey.crate), isTrue);
          }
          if (t == 2 * pilotHz || t == 8 * pilotHz) {
            expect(r.gates.last.y, lessThan(0));
          }
          if (t < 16 * pilotHz && r.boss != null) fail('Trùm ra sớm');
        }
        expect(r.boss, isNotNull);
        r.armor = r.maxArmor * .4;
        r.shield = 30;
        r.prey.removeWhere((e) => !e.boss);
        r.boss!.y = 2.6;
        r.shots.add(PilotShot(r.boss!.x, 2.6, 0, 0, 1e12));
        r.step();
        expect(r.felled, i + 1);
        if (i == 3) break;
        final gifts = [...r.gifts];
        expect(r.resting, isTrue);
        for (int j = 0; j < PilotRun.sparkTicks; j++) {
          r.step();
        }
        expect(r.shield, 0);
        expect(r.armor / r.maxArmor, closeTo(rank >= 7 ? .55 : .7, .001));
        expect(r.gifts, gifts);
        expect(r.tick, 0);
        expect(r.over, isFalse);
      }
      expect(r.won, isTrue);
      expect(r.totalSeconds, greaterThan(64));
    }
  });

  test(
    'Mở tuần tự sau Tầng 4, thưởng lõi một lần, chung lượt mà giữ chuỗi',
    () {
      final p = Progress()..hangar.floor = 4;
      final h = p.hangar;
      final loss = hunt(1)
        ..lost = true
        ..felled = 3
        ..kills = 12
        ..boxes = 4;
      expect(() => p.settlePilot(loss, day), throwsArgumentError);
      p.settlePilot(PilotRun(floor: 4, level: 8, seed: 1)..won = true, day);
      expect(h.canHunt, isTrue);
      final chain = h.chain!;
      expect(() => p.settlePilot(hunt(1), day), throwsArgumentError);
      expect(
        () => p.settlePilot(hunt(2)..won = true, day),
        throwsArgumentError,
      );
      expect(h.left(day), 2);
      final pay = p.settlePilot(loss, day);
      expect(h.hunted, 3);
      expect(h.hunt, 0);
      expect(pay.left, 1);
      expect(pay.parts, 52 * 118 ~/ 400);
      expect(p.beaten(BossKind.giant), 1);
      expect(p.beaten(BossKind.hound), 0);
      final before = {for (final k in BossKind.values) k: p.coresEarned(k)};
      for (int rank = 1; rank <= 10; rank++) {
        final win = hunt(rank)
          ..won = true
          ..felled = 4
          ..boxes = 4;
        final first = p.settlePilot(win, day);
        expect(first.first, isTrue);
        expect(first.full, rank == 1);
        expect(h.hunt, rank);
        expect(h.hunted, 0);
        expect(
          first.parts,
          Hangar.reward(
            floor: 4 * rank,
            kills: 40,
            first: true,
            full: rank == 1,
          ),
        );
        final again = p.settlePilot(
          hunt(rank)
            ..won = true
            ..felled = 4,
          day,
        );
        expect(again.first, isFalse);
        expect(again.parts, 0);
        expect(h.chain, same(chain));
        expect(h.floor, 5);
      }
      final back = Progress.decode(p.encode());
      expect(back.hangar.nextHunt, 10);
      expect(back.hangar.runs, 22);
      for (final k in BossKind.values) {
        expect(back.coresEarned(k) - before[k]!, k.index < 2 ? 3 : 2);
      }
      final old = back.hangar.toJson()
        ..remove('hunt')
        ..remove('hunted');
      final restored = Hangar()..read(old);
      expect((restored.hunt, restored.hunted), (0, 0));
      final next = PilotRun.follow(restored.chain!, level: 8, seed: 1);
      expect(next.leg, 1);
      expect(next.script, hasLength(4));
      expect(next.gifts, chain.gifts);
    },
  );

  test('Bản lưu cũ, thiếu hoặc sai bậc, kẹp kỷ lục', () {
    for (final (a, b, x, y) in [
      (12, 3, 10, 0),
      (-4, 9, 0, 3),
      (5, -1, 5, 0),
      ('?', false, 0, 0),
      (4, 2, 4, 2),
    ]) {
      final h = Hangar()
        ..read({'level': 2, 'floor': 5, 'hunt': a, 'hunted': b});
      expect((h.hunt, h.hunted), (x, y));
    }
  });
}
