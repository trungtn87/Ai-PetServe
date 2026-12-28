import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/pilot.dart';

PilotRun fight(int floor, {int seed = 1}) {
  final r = PilotRun(floor: floor, level: 1, seed: seed)
    ..tick = bossSecond * pilotHz - 1;
  r.step();
  r.boss!.y = 2.6;
  r.step();
  return r;
}

void main() {
  test('Bộ phận đi cùng trùm, che 45% rồi rơi món', () {
    final r = fight(2);
    final body = r.boss!;
    final pods = r.prey.where((e) => e.kind == Prey.pod).toList();
    expect(pods, hasLength(2));
    for (final p in pods) {
      expect(p.hp, body.maxHp / 4);
      expect(p.y, body.y + .4);
      expect(p.x, (body.x + p.lane * 1.9).clamp(.7, 6.3));
    }
    void fire(PreyUnit e, double amount) {
      r.shots.add(PilotShot(e.x, e.y, 0, 0, amount));
      r.step();
    }

    fire(body, 100);
    expect(body.maxHp - body.hp, closeTo(55, .001));
    for (final q in pods) {
      fire(q, q.hp);
    }
    expect(r.boxes, 2);
    expect(r.gifts, hasLength(2));
    fire(body, 100);
    expect(body.maxHp - body.hp, closeTo(155, .001));
  });
  test('Nữ chúa giận đẻ ba trứng, bắn vỡ một, hai trứng nở mười con', () {
    final r = fight(1);
    r.boss!.hp *= .4;
    r.tick = (bossSecond + 8) * pilotHz - 1;
    r.step();
    final eggs = r.prey.where((e) => e.kind == Prey.egg).toList();
    expect(eggs.map((e) => e.x), [1.3, 3.5, 5.7]);
    r.shots.add(PilotShot(1.3, 6.5, 0, 0, 1e8));
    for (int i = 0; i < 210; i++) {
      r.step();
      r.shots.clear();
    }
    expect(r.prey.where((e) => e.kind == Prey.egg), isEmpty);
    expect(
      r.prey.where((e) => e.kind == Prey.swarm && e.y == 6.5),
      hasLength(6),
    );
    expect(
      r.prey.where((e) => e.kind == Prey.swarm && e.y == 6.9),
      hasLength(4),
    );
  });
  for (final floor in [2, 3, 4]) {
    test('Chiêu giận tầng $floor đủ số và thời gian báo', () {
      final r = fight(floor);
      r.boss!.hp *= .4;
      r.tick = (bossSecond + 4) * pilotHz - 1;
      r.step();
      expect(r.raging, isTrue);
      final a = r.hazards;
      expect(a, hasLength([0, 0, 2, 3, 5][floor]));
      for (final h in a) {
        expect(h.from - h.shown, greaterThanOrEqualTo(54));
      }
      if (floor == 2) {
        expect(a.last.sweep, -a.first.sweep);
        expect(a.last.shown - r.tick, 108);
      }
      if (floor == 3) {
        expect(a.last.to - a.last.from, 72);
        expect(a.last.width, 1.7);
      }
      if (floor == 4) {
        expect(a[3].x, a[1].x);
        expect(a[4].x, a[0].x);
      }
    });
  }
  test('Hai hồi · bốn trùm × 12 hạt × 60 giây luôn có đường né', () {
    // Lưới 0,11 ô, mỗi nhịp đi tối đa hai khoảng (<14 ô/giây).
    const width = 51, mask = (1 << width) - 1;
    for (int floor = 1; floor <= 4; floor++) {
      for (final ratio in [.95, .4]) {
        for (int seed = 1; seed <= 12; seed++) {
          final r = fight(floor, seed: seed);
          int reachable = 1 << 25;
          for (int i = 0; i < 60 * pilotHz; i++) {
            r.boss!.hp = r.boss!.maxHp * ratio;
            r.armor = r.maxArmor;
            r.step();
            reachable =
                (reachable |
                    reachable << 1 |
                    reachable << 2 |
                    reachable >> 1 |
                    reachable >> 2) &
                mask;
            void forbid(double x, double reach) {
              final from = max(0, ((x - reach - .75) / .11).ceil()),
                  to = min(width - 1, ((x + reach - .75) / .11).floor());
              if (from <= to) {
                reachable &= ~(((1 << (to - from + 1)) - 1) << from);
              }
            }

            for (final h in r.hazards) {
              if (h.live(r.tick)) forbid(h.at(r.tick), h.width / 2 + .4);
            }
            for (final s in r.spits) {
              final dy = s.y - mechRow;
              if (dy * dy < .265) forbid(s.x, sqrt(.265 - dy * dy));
            }
            if (reachable == 0) {
              fail('Tầng $floor · $ratio · hạt $seed · nhịp $i');
            }
          }
        }
      }
    }
  });
}
