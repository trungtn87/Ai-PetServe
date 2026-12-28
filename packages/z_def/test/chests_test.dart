import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:z_def/core/backup.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';

import 'helpers.dart';
import 'ui_test.dart' show FakeBackup, MemorySave;

Progress _won(int chapters) {
  final p = Progress(),
      templates = loadTemplates(),
      economy = loadChapter().last;
  for (int n = 1; n <= chapters * 5; n++) {
    p.stars[n] = 2;
    if (stageOf(n) == 5 && n >= 20) {
      p.generated[n] = templates[(chapterOf(n) - 2) % templates.length]
          .generate(n, economy);
    }
  }
  return p;
}

void _score(Progress p, int chapter, List<int> stars) {
  for (int i = 0; i < 5; i++) {
    p.stars[chapter * 5 - 4 + i] = stars[i];
  }
}

void main() {
  test('9, 10, 14 và 15 sao, mở từng phần và đọc lại', () async {
    final p = _won(4), storage = MemorySave();
    final campaign = Campaign(storage, p);
    final worth = p.battleWorth(20, p.battle(20)!);
    expect(p.chestTier(3), 0);
    p.stars[16] = 1;
    expect(p.openChests(4), 0);
    p.stars[16] = 2;
    expect(p.openChests(4), worth * 30 ~/ 100);
    expect(p.openChests(4), 0);
    await campaign.save();
    final q = (await Campaign.open(storage)).progress;
    expect(q.chests, {4: 1});
    _score(q, 4, [3, 3, 3, 3, 2]);
    expect(q.openChests(4), 0);
    q.stars[20] = 3;
    expect(q.openChests(4), worth * 25 ~/ 100);
    expect(q.parts, worth * 30 ~/ 100 + worth * 25 ~/ 100);
    expect(Progress.decode(q.encode()).openChests(), 0);
    await campaign.reset();
    expect(campaign.progress.chests, isEmpty);
    expect(campaign.progress.parts, 0);
    campaign.backup = FakeBackup();
    await campaign.restore(DriveCopy(q.encode(), DateTime(2026, 12, 27)));
    final restored = (await Campaign.open(storage)).progress;
    expect(restored.parts, q.parts);
    expect(restored.chests, {4: 2});
    expect(restored.openChests(), 0);
  });

  test('Sao cũ đủ hai phần, mở tất cả và không phát lại', () {
    final p = _won(7);
    _score(p, 4, [3, 3, 3, 3, 3]);
    final data = jsonDecode(p.encode()) as Map;
    expect(data.containsKey('chests'), isFalse);
    expect(data['schema'], 10);
    final old = Progress.decode(p.encode());
    final worth = old.battleWorth(20, old.battle(20)!);
    expect(old.chestParts(4), worth * 30 ~/ 100 + worth * 25 ~/ 100);
    expect(old.readyChapters, [4, 5, 6, 7]);
    final sum = [for (int c = 4; c <= 7; c++) p.openChests(c)]
        .reduce((a, b) => a + b);
    expect(old.openChests(), sum);
    expect(old.parts, sum);
    expect(old.chests, {4: 2, 5: 1, 6: 1, 7: 1});
    expect(old.openChests(), 0);
    expect(old.parts, sum);
    expect(Progress.decode(old.encode()).readyChapters, isEmpty);
  });

  test('Bỏ riêng mục sai định dạng, sai chương hay vượt số sao', () {
    final p = _won(10);
    final data = jsonDecode(p.encode()) as Map;
    data['chests'] = {
      '1': 1,
      '3': 1,
      'x': 1,
      '-8': 2,
      '4': 2,
      '5': 0,
      '6': 3,
      '7': 1.5,
      '8': '1',
      '9': 1,
      '10': true,
      '200': 2,
      '04': 1,
    };
    expect(Progress.decode(jsonEncode(data)).chests, {9: 1});
    data['chests'] = [1, 2];
    expect(Progress.decode(jsonEncode(data)).chests, isEmpty);
  });

  test('Lõi tự tính ở mốc 1 và 3, Nữ chúa thuộc hai khu, tối đa 10', () {
    final p = _won(31);
    final before = {for (final b in BossKind.values) b: p.coresEarned(b)};
    for (final c in [1, 2, 3]) {
      _score(p, c, [3, 3, 3, 3, 3]);
    }
    expect(p.perfectByZone, [0, 0, 0, 0, 0]);
    for (final c in [4, 5, 13]) {
      _score(p, c, [3, 3, 3, 3, 3]);
      expect(
        p.coresEarned(BossKind.eye) - before[BossKind.eye]!,
        c == 13 ? 2 : 1,
      );
    }
    for (int c = 4; c <= 31; c++) {
      _score(p, c, [3, 3, 3, 3, 3]);
    }
    expect(BossKind.values.map(p.starCores), [4, 2, 2, 2]);
    expect(Progress.decode(p.encode()).starCores(BossKind.queen), 4);
    expect(p.chests, isEmpty);
  });

  test('Chọn theo khoảng cách tới mốc, chương mới, sao bài rồi số bài', () {
    final p = _won(5);
    expect(p.closestStage, 21);
    _score(p, 4, [1, 2, 2, 2, 2]);
    expect(p.closestStage, 17);
    _score(p, 5, [1, 2, 2, 2, 2]);
    expect(p.closestStage, 22);
    _score(p, 5, [3, 3, 3, 3, 2]);
    expect(p.closestStage, 25);
    for (int i = 16; i <= 25; i++) {
      p.stars[i] = 3;
    }
    expect(p.closestStage, isNull);
    p.stars[40] = 2;
    expect(p.closestStage, isNull);
    p.stars[26] = 1;
    expect(p.closestStage, 26);
  });
}
