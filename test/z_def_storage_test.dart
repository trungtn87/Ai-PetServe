import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/z_def/prefs_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storage = PrefsZDefStorage();
  const v1 = 'z_def.save.v1', v2 = 'z_def.save.v2';
  final old = {
    'parts': 143,
    'towers': {'gun': 7},
    'ammo': {'gun': 4},
    'skills': {'strike': 2},
    'modules': {'pierce': 3},
    'passives': {'wall': 2},
    'stars': {'1': 3, '2': 1},
    'won': [1, 2],
  };
  test('Mở lần đầu tự chuyển v1, giữ mọi cấp và chỉ dùng v2 từ đó', () async {
    SharedPreferences.setMockInitialValues({v1: jsonEncode(old)});
    final c = await Campaign.open(storage);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(v1), jsonEncode(old));
    final saved = jsonDecode(prefs.getString(v2)!) as Map;
    expect(saved.remove('evolution'), {'recent': [], 'history': []});
    expect(saved.remove('legacy'), ['ice']);
    expect(saved, old);
    expect(c.progress.available(3), isTrue);
    expect(c.progress.evolution.at(3), isEmpty);
    c.progress.parts++;
    await c.save();
    expect((await Campaign.open(storage)).progress.parts, 144);
  });

  test(
    'Chơi lại chỉ xóa hai bản lưu, mở lại không chuyển v1 lần nữa',
    () async {
      const other = {
        'z_def.best.v1': 412,
        'giu_cong.records.v1': 'v0.1',
        'petserve.settings': true,
      };
      SharedPreferences.setMockInitialValues({...other, v1: jsonEncode(old)});
      final c = await Campaign.open(storage);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), containsAll([v1, v2]));
      await c.reset();
      await prefs.reload();
      final reopened = await Campaign.open(storage);
      expect(reopened.progress.encode(), Progress().encode());
      expect(reopened.corrupt, isFalse);
      expect({for (final k in prefs.getKeys()) k: prefs.get(k)}, other);
    },
  );

  test('Bản hỏng không bị ghi đè lúc mở, không quay ngược về v1', () async {
    for (final raw in [
      {v1: '{'},
      {v2: 123, v1: jsonEncode(old)},
      {
        v2: jsonEncode({
          ...old,
          'evolution': {
            'recent': [],
            'history': [{}],
          },
        }),
      },
    ]) {
      SharedPreferences.setMockInitialValues(raw);
      expect((await Campaign.open(storage)).corrupt, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.get(v2), raw[v2]);
    }
  });
}
