import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/pilot.dart';

PilotRun field([Rig rig = Rig.gun]) =>
    PilotRun(floor: 1, level: 1, seed: 1, rig: rig)..tick = 5;
void main() {
  test('Bốn cảnh theo hạt và tầng, giữ đúng chủ đề', () {
    final sets = <String>{};
    for (int f = 1; f <= 50; f++) {
      final r = PilotRun(floor: f, level: 1, seed: 7);
      expect(r.script, PilotRun(floor: f, level: 1, seed: 7).script);
      expect(r.script.toSet(), hasLength(4));
      if (Scene.of(r.rule) case final must?) expect(r.script, contains(must));
      sets.add(r.script.join(','));
    }
    expect(sets.length, greaterThanOrEqualTo(40));
  });
  test('Thùng kéo thùng, nhận đồ nhưng không tăng hạ liền và pin', () {
    final r = field();
    r.prey.addAll([
      PreyUnit(10, Prey.drum, 1, 5, 1),
      PreyUnit(11, Prey.drum, 2.7, 5, 2),
      PreyUnit(12, Prey.crate, 4.4, 5, 2, gift: MechGift.rate),
      PreyUnit(39, Prey.thief, 3, 5, 1, gift: MechGift.heal),
      PreyUnit(14, Prey.block, 1, 5, 1),
    ]);
    r.shots.add(PilotShot(1, 5.25, 0, -15, 100));
    r.step();
    expect(r.prey.single.kind, Prey.block);
    expect(r.gifts, containsAll([MechGift.rate, MechGift.heal]));
    expect([r.kills, r.combo, r.cells.length, r.rewardKills], [0, 0, 0, 40]);
  });
  test('Thép cản tia và đạn thẳng, cối và lửa vẫn đánh được', () {
    for (final rig in Rig.values) {
      final r = field(rig);
      final steel = PreyUnit(1, Prey.block, 3.5, 8, 1);
      final target = PreyUnit(2, Prey.heavy, 3.5, 5, 10000);
      r.prey.addAll([steel, target]);
      r.shots.add(PilotShot(3.5, 8, 0, -10, 800, pierce: 2));
      for (int i = 0; i < 96; i++) {
        r.step();
      }
      expect(steel.hp, 1);
      expect(
        target.hp,
        rig == Rig.ray || rig == Rig.gun ? equals(10000) : lessThan(10000),
      );
    }
  });
  test('Cửa giữ nạp riêng, đủ 3,5 giây nhận gấp đôi', () {
    final r = field();
    final gate = GiftGate(MechGift.rate, MechGift.power)..y = .3;
    r.gates.add(gate);
    r.x = r.target = 1.9;
    for (int i = 0; i < 40; i++) {
      r.step();
    }
    r.x = r.target = 5.1;
    for (int i = 0; i < 209; i++) {
      r.step();
    }
    expect(gate.load, [40, 209]);
    r.step();
    expect(gate.full(1), isTrue);
    gate.y = 12.09;
    r.step();
    expect(r.count(MechGift.power), 2);
  });
  test('Đứng ì thả thép nặng, qua vạch không mất giáp', () {
    final r = field()..tick = 7 * pilotHz - 1;
    r.step();
    final steel = r.prey.singleWhere((e) => e.elite);
    expect(steel.steel, isTrue);
    steel.y = mechRow;
    r.step();
    expect(r.armor, 60);
    r.prey.add(PreyUnit(9, Prey.drum, 1, 13, 1));
    r.step();
    expect(r.armor, 60);
  });
  test('Kẻ trộm chuồn ở giây 21, không để lại quà', () {
    final r = field()..tick = 21 * pilotHz - 1;
    r.prey.add(PreyUnit(2, Prey.thief, 2, 4.5, 20, gift: MechGift.rate));
    r.step();
    expect(r.prey.where((e) => e.kind == Prey.thief), isEmpty);
    expect(r.gifts, isEmpty);
  });
}
