import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';

class Store implements ZDefStorage {
  String? data;
  @override
  Future<String?> read() async => data;
  @override
  Future<void> write(String raw) async => data = raw;
  @override
  Future<void> deleteSave() async => data = null;
}

const gun = Upgrade(Category.tower, 'gun', 'Súng liên thanh', cap: 10);
const ammo = Upgrade(Category.ammo, 'gun', 'Đòn chính', cap: 5);
const strike = Upgrade(Category.active, 'strike', 'Không kích', cap: 5);
const module = Upgrade(
  Category.module,
  'test',
  'Mẫu',
  owner: TowerType.gun,
  cap: 3,
  after: 1,
);

void main() {
  test('Giá từng cấp, đủ linh kiện, không trừ khi thiếu hoặc đã tối đa', () {
    for (final u in [gun, ammo, strike]) {
      final p = Progress();
      for (final price in [
        30,
        42,
        59,
        82,
        115,
        161,
        226,
        316,
        443,
      ].take(u.cap - 1)) {
        p.parts = price - 1;
        expect(u.buy(p), isFalse);
        expect(p.parts, price - 1);
        p.parts++;
        expect(u.buy(p), isTrue);
        expect(p.parts, 0);
      }
      expect(u.rank(p), u.cap);
      p.parts = 1000;
      expect(u.buy(p), isFalse);
      expect(p.parts, 1000);
    }
  });

  test('Mở khóa theo chiến thắng, module đúng tháp và giới hạn mang theo', () {
    final p = Progress()..parts = 700;
    expect(module.buy(p), isFalse);
    expect(p.available(2), isFalse);
    p.stars[1] = 1;
    expect(p.available(2), isTrue);
    final kit = Loadout(
      towers: [TowerType.gun],
      skills: [],
      modules: {TowerType.gun: 'test'},
    );
    expect(kit.allowed(p, [gun, module]), isFalse);
    for (final price in [150, 200, 350]) {
      expect(module.cost(p), price);
      expect(module.buy(p), isTrue);
      expect(kit.allowed(p, [gun, module]), isTrue);
    }
    expect(p.parts, 0);
    expect(module.cost(p), isNull);
    expect(
      () => Loadout(towers: TowerType.values, skills: []),
      throwsArgumentError,
    );
    expect(
      () => Loadout(towers: [TowerType.gun], skills: Skill.values),
      throwsArgumentError,
    );
    expect(
      () => Loadout(
        towers: [TowerType.cannon],
        skills: [],
        modules: {TowerType.gun: 'test'},
      ),
      throwsArgumentError,
    );
    final wrong = Loadout(
      towers: [TowerType.cannon],
      skills: [],
      modules: {TowerType.cannon: 'test'},
    );
    expect(
      wrong.allowed(p, [
        const Upgrade(Category.tower, 'cannon', 'Đại bác', cap: 10),
        module,
      ]),
      isFalse,
    );
  });

  test('Chia đôi tổng hạ quái, chỉ thưởng sao mới và giữ sao khi thua', () {
    expect([0, 1, 599, 600, 1079, 1080, 1200].map((hp) => starsFor(hp, 1200)), [
      0,
      1,
      1,
      2,
      2,
      3,
      3,
    ]);
    final p = Progress();
    Payout earn(int n) =>
        p.finish(level: 1, earnedStars: n, killsReward: 7, waves: 1);
    expect(earn(0).parts, 23);
    expect(p.available(2), isFalse);
    expect(earn(1).parts, 103);
    expect(earn(3).parts, 133);
    expect(earn(1).parts, 73);
    expect(earn(0).parts, 23);
    expect(p.stars, {1: 3});
    expect(p.parts, 355);
    expect(
      () => p.finish(level: 3, earnedStars: 3, killsReward: 30, waves: 2),
      throwsArgumentError,
    );
  });

  test('Lưu và mở lại toàn bộ, hỏng JSON, sai kiểu và sai cấp', () async {
    final store = Store();
    final c = await Campaign.open(store);
    final p = c.progress..parts = 1000;
    p.stars[1] = 2;
    p.passives[Passive.turret] = 1;
    for (final u in [gun, ammo, strike, module]) {
      expect(u.buy(p), isTrue);
    }
    await c.save();
    final copy = (await Campaign.open(store)).progress;
    expect(copy.encode(), p.encode());
    expect(copy.parts, 760);
    expect(copy.available(2), isTrue);
    for (final bad in [
      '{',
      'null',
      '[]',
      '{}',
      jsonEncode({...jsonDecode(p.encode()) as Map, 'parts': -5}),
      p.encode().replaceFirst('"gun":2', '"gun":11'),
    ]) {
      store.data = bad;
      final fresh = await Campaign.open(store);
      expect(fresh.corrupt, isTrue);
      expect(fresh.progress.parts, 0);
      expect(store.data, bad);
    }
  });

  test('Chơi lại chờ ghi xong rồi mới xóa bản lưu', () async {
    final store = Store();
    final c = await Campaign.open(store);
    c.progress.parts = 90;
    await Future.wait([c.save(), c.reset()]);
    expect(store.data, isNull);
    expect(c.progress.encode(), Progress().encode());
  });

  test('Lưu nối tiếp giữ giá trị mới nhất', () async {
    final store = Store();
    final c = await Campaign.open(store);
    c.progress.parts = 40;
    final first = c.save();
    c.progress.parts = 90;
    final second = c.save();
    await Future.wait([first, second]);
    expect((await Campaign.open(store)).progress.parts, 90);
  });
}
