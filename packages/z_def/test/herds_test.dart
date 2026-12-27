import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/chapters.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/pilot.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/replay.dart';

import 'helpers.dart';

Game field({int chapter = 12}) => Game(
  const Scenario(
    [
      [(tick: 90000, column: 1, type: RobotType.soldier)],
    ],
    10,
    {RobotType.soldier: 5},
    parts: {RobotType.soldier: 2},
    herdShare: 35,
  ),
  seed: 7,
  level: chapter * 5 - 4,
)..start();
Robot put(
  Game g,
  Herd? herd, {
  int hp = 100,
  int col = 2,
  int y = 7,
  int? born,
}) {
  final r = Robot(
    1000 + g.robots.length,
    RobotType.soldier,
    col,
    herd: herd,
    health: hp,
    born: born ?? g.tick,
  )..distance = y * units;
  g.robots.add(r);
  return r;
}

void main() {
  test('Bọc nổ chỉ nổ một lần, không kích nổ dây chuyền', () {
    final g = field(),
        a = put(g, Herd.bomb),
        b = put(g, Herd.bomb, hp: 35, col: 3),
        c = put(g, null, col: 4),
        d = put(g, null, y: 8);
    g.hurt(a, 100);
    expect([b.hp, c.hp, d.hp], [0, 100, 60]);
    expect(g.killed, 2);
  });
  test('Bọc nổ chạm tường đúng 40', () {
    final g = field();
    put(g, Herd.bomb).distance = end;
    g.steps(3);
    expect(g.maxWall - g.wall, 40);
    expect(g.robots, isEmpty);
  });
  test('Kẻ ăn sắt chỉ ăn trong hai hàng, hai cột, tối đa năm xác', () {
    final g = field(), r = put(g, Herd.eater);
    g.step();
    g.hurt(put(g, null, y: 4), 100);
    expect(r.hp, 100);
    for (int i = 0; i < 6; i++) {
      g.hurt(put(g, null), 100);
    }
    expect([r.hp, r.maxHp, r.meals], [200, 200, 5]);
  });
  test('Cua đỡ đạn cho quái sau lưng, cối đập băng gấp đôi', () {
    final g = field(), crab = put(g, Herd.crab), r = put(g, null, y: 5);
    g.step();
    g.hurt(r, 10, source: g.preview(2, TowerType.gun));
    expect([r.hp, crab.iceBlock], [97, 73000]);
    for (final type in [TowerType.jar, TowerType.coil, TowerType.mortar]) {
      g.hurt(r, 10, source: g.preview(2, type));
    }
    expect([r.hp, crab.iceBlock], [67, 73000]);
    g.hurt(crab, 10, source: g.preview(2, TowerType.mortar));
    expect([crab.hp, crab.iceBlock], [100, 39000]);
  });
  test('Trượt băng dừng hai giây, lao một giây, vẫn đánh tường', () {
    final g = field(), r = put(g, Herd.skater, y: 0);
    g.steps(2 * hz);
    expect(r.y, 0);
    g.steps(hz);
    expect(r.y, closeTo(2.1, .001));
    r.distance = end;
    g.steps(hz);
    expect(g.wall, lessThan(g.maxWall));
  });
  test('Hai sên không cộng dồn, không đẩy sên khác', () {
    final g = field(),
        s = put(g, Herd.slug),
        a = put(g, Herd.slug, y: 6),
        r = put(g, null, y: 5),
        p = put(g, null, col: 3, y: 5);
    g.steps(hz);
    expect(a.y - 6, closeTo(s.y - 7, .001));
    expect(r.y - 5, closeTo((p.y - 5) * 1.35, .001));
  });
  test('Nấm nằm bốn giây, không nhận đòn lan, chỉ trả thưởng lúc chết hẳn', () {
    final g = field(), r = put(g, Herd.shroom);
    final start = g.energy;
    g.hurt(r, 120);
    expect(g.energy, start);
    expect(g.preview(2, TowerType.cannon).covers(r), isFalse);
    g.hurt(r, 200);
    g.steps(hz * 4);
    expect(g.robots, [r]);
    expect([r.hp, r.y, g.killed, g.partsFromKills], [0, 7.0, 0, 0]);
    g.step();
    expect(r.hp, 50);
    final energy = g.energy;
    g.hurt(r, 100);
    g.step();
    expect([g.killed, g.partsFromKills, g.energy - energy], [1, 2, 5]);
  });
  test('Độc, cối và bình độc kết liễu Nấm xác', () {
    for (final type in [TowerType.spore, TowerType.mortar, TowerType.jar]) {
      final g = field(), r = put(g, Herd.shroom);
      g.hurt(r, 200, source: g.preview(2, type));
      g.step();
      expect(g.robots, isEmpty);
      expect(g.killed, 1);
    }
  });
  test('Dung nham tăng tốc, bị chậm và đóng băng thì lăn lại', () {
    final g = field(), r = put(g, Herd.lava, y: 0);
    g.steps(6 * hz);
    expect(r.y, greaterThan(6));
    r.frozen = 1;
    g.step();
    expect(r.rolling, 0);
    g.steps(10);
    r
      ..smoke = 20
      ..smokeTicks = 3;
    g.step();
    expect(r.rolling, 0);
    g.hurt(r, 10);
    expect(r.hp, 83);
  });
  test('Xích chia đôi, đứt xích thì nhanh thêm 50%', () {
    final g = field(),
        a = put(g, Herd.chain),
        b = put(g, Herd.chain, hp: 10),
        c = put(g, null);
    g.step();
    g.hurt(a, 20);
    expect([a.hp, b.hp, a.enraged], [90, 0, true]);
    g.steps(hz);
    expect(a.y - c.y, closeTo(.35, .001));
  });
  test('Xích lẻ, cách đúng sáu giây không ghép', () {
    final g = field(), a = put(g, Herd.chain, y: 0);
    g.steps(6 * hz);
    final b = put(g, Herd.chain);
    g.step();
    g.hurt(a, 20);
    expect([a.hp, b.hp, a.partner, b.partner], [80, 100, null, null]);
  });
  test('Nhện trói tháp gần nhất đúng hai giây và bỏ qua khi hết tháp', () {
    final g = field(), r = put(g, Herd.spider, y: 0, hp: 10000);
    g.steps(4 * hz + 1);
    final t = g.preview(2, TowerType.gun), other = g.preview(7, TowerType.gun);
    g.towers.addAll([other, t]);
    g.steps(8 * hz);
    expect(t.webUntil, 14 * hz);
    expect(other.offline, 0);
    g.steps(2 * hz);
    expect(t.offline, 0);
    expect(r.hp, greaterThan(0));
  });
  test('Bóng ma ẩn trên hàng 9, đánh dấu thì lộ', () {
    final g = field(), r = put(g, Herd.ghost, y: 4);
    for (final t in TowerType.values) {
      expect(
        r.visibleTo(t),
        [TowerType.seer, TowerType.coil, TowerType.beam].contains(t),
      );
    }
    r.markTicks = 2;
    expect(TowerType.values.every(r.visibleTo), isTrue);
    g.hurt(r, 10);
    expect(r.hp, 86);
    r
      ..distance = 5 * units
      ..markTicks = 0;
    expect(r.hiddenGhost, isFalse);
  });
  for (final h in Herd.values) {
    test('${h.label} · hai tháp khắc chế và hai tháp chịu được', () {
      final g = field(), r = put(g, h, hp: 1000);
      final fear = h.ranked(fear: true), resist = h.ranked(fear: false);
      expect(fear.every((t) => h.factor(t) > 1), isTrue);
      expect(resist.every((t) => h.factor(t) < 1), isTrue);
      r.iceBlock = 0;
      for (final type in [...fear, ...resist]) {
        final before = r.hp * 1000 - r.fraction;
        g.hurt(r, 10, source: g.preview(2, type));
        expect(
          before - r.hp * 1000 + r.fraction,
          ((100 + g.preview(2, type).affinity(r)) * 100 * h.factor(type))
              .round(),
        );
      }
    });
  }
  test('Chọn theo thứ tự từ 1, không đổi loại đặc biệt hay chương cũ', () {
    for (int c = 1; c <= 16; c++) {
      for (int i = 1; i <= 100; i++) {
        for (final type in RobotType.values) {
          final pick = Herd.choose(c, 35, 2, i, type);
          expect(Herd.choose(c, 35, 2, i, type), pick);
          if (c < 6 ||
              ![
                RobotType.soldier,
                RobotType.runner,
                RobotType.heavy,
                RobotType.breaker,
                RobotType.shielder,
                RobotType.flying,
              ].contains(type)) {
            expect(pick, (type, null));
          }
          expect(Herd.choose(c, 0, 2, i, type), (type, null));
        }
      }
    }
    for (int z = 0; z < 5; z++) {
      expect(
        [
          for (int i = 1; i <= 100; i++)
            Herd.choose(z + 12, 35, 1, i, RobotType.flying).$1,
        ].where((t) => t == RobotType.flying),
        hasLength([25, 100, 10, 20, 70][z]),
      );
    }
  });
  test('Nới luật, đổi đường, đổi thử thách và lưu lại giữ tỷ lệ', () {
    final data = File('${packageRoot()}/assets/chapters.json')
        .readAsStringSync();
    final list = Chapter.parse(data, herds: true), eco = loadChapter().last;
    for (int c = 2; c <= 16; c++) {
      final n = c * 5 - 4;
      final s = list[(c - 2) % 10].generate(n, eco);
      expect(s.herdShare, c < 6 ? 0 : 35);
      expect(loadTemplates(paths: true).first.generate(n, eco).herdShare, 0);
      final copy = s
          .ease(s.hardships.keys.toList())
          .withLanes(LaneMap.draw(n))
          .withChallenge(null)
          .forReplay(null);
      expect(
        thawScenario(jsonDecode(jsonEncode(freezeScenario(copy)))).herdShare,
        s.herdShare,
      );
    }
    final g = field();
    final old = jsonDecode(record(g)) as Map..remove('herdShare');
    expect(replay(g.scenario, jsonEncode(old)).scenario.herdShare, 0);
    for (final boss in [false, true]) {
      final r = AreaRun(Area.fromSnapshot(1, Progress(), region: 6, boss: boss))
        ..wave = 60;
      r.tray.clear();
      expect(r.begin(), isTrue);
      expect(r.board.scenario.herdShare, 0);
    }
    final pilot = PilotRun(floor: 60, level: 10, seed: 1);
    for (int i = 0; i < 3 * hz; i++) {
      pilot.step();
    }
    expect(pilot.prey.whereType<Robot>(), isEmpty);
  });
  test('Đánh tiếp giữ bầy và tính cả Nấm xác đang nằm vào trần', () {
    final g = Game(
      const Scenario(
        [
          [(tick: 0, column: 2, type: RobotType.soldier)],
        ],
        10,
        {},
        herdShare: 100,
      ),
      seed: 7,
      level: 66,
    )..start();
    g.steps(3);
    expect(g.robots.single.herd, Herd.shroom);
    g.hurt(g.robots.single, 10000, source: g.preview(2, TowerType.mortar));
    g.step();
    expect(g.extend(), isTrue);
    g.start();
    for (int i = 0; i < Extra.crowd; i++) {
      g.hurt(put(g, Herd.shroom), 1000);
    }
    g.steps(4);
    expect(g.robots, hasLength(Extra.crowd));
    expect(g.robots.every((r) => r.prone), isTrue);
    g.steps(4 * hz);
    g.hurt(g.robots.first, 1000);
    g.steps(3);
    expect(g.robots, hasLength(Extra.crowd));
    expect(g.robots.last.herd, Herd.shroom);
    expect(g.robots.last.revived, isFalse);
  });

  test('Chương đang mở giữ lịch cũ, chương mới có bầy, đến 60 dưới 700 KB', () {
    final templates = Chapter.parse(
      File('${packageRoot()}/assets/chapters.json').readAsStringSync(),
      herds: true,
    );
    final economy = loadChapter().last;
    var p = Progress();
    for (int c = 2; c <= 60; c++) {
      for (int n = (c - 2) * 5 + 1; n <= (c - 1) * 5; n++) {
        p.stars[n] = 3;
      }
      p.chapter = c;
      if (c == 6) {
        p.prepare(loadTemplates(paths: true), economy);
        p = Progress.decode(p.encode());
      }
      p.prepare(templates, economy);
      for (int n = p.first; n < p.first + 5; n++) {
        expect(p.battle(n)!.herdShare, c <= 6 ? 0 : 35);
      }
    }
    p.herds.addAll(Herd.values.map((h) => h.name));
    final bytes = utf8.encode(p.encode()).length;
    // ignore: avoid_print
    print('Chương 60 có bầy · $bytes byte');
    expect(bytes, lessThan(700000));
  });
}
