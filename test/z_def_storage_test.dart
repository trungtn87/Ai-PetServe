import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:petserve/features/z_def/prefs_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storage = PrefsZDefStorage();
  const v1 = 'z_def.save.v1', v2 = 'z_def.save.v2', v10 = 'z_def.save.v10';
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
  test('Mở lần đầu tự chuyển v1, giữ mọi cấp và chỉ dùng v10 từ đó', () async {
    SharedPreferences.setMockInitialValues({v1: jsonEncode(old)});
    final c = await Campaign.open(storage);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(v1), jsonEncode(old));
    final saved = jsonDecode(prefs.getString(v10)!) as Map;
    expect(saved.remove('schema'), 10);
    expect(saved.remove('evolution'), {'recent': [], 'history': []});
    expect(saved.remove('legacy'), ['ice']);
    expect(saved, old);
    expect(c.progress.available(3), isTrue);
    expect(c.progress.evolution.at(3), isEmpty);
    c.progress.parts++;
    await c.save();
    expect((await Campaign.open(storage)).progress.parts, 144);
  });

  test('2.1.0+4040 chuyển từ v2 sang v10, giữ khóa gốc và cài đặt', () async {
    final source = jsonEncode({
      ...old,
      'reduced': true,
      'legacy': ['ice'],
      'evolution': {'recent': [], 'history': []},
    });
    SharedPreferences.setMockInitialValues({v2: source});
    final c = await Campaign.open(storage);
    expect(c.corrupt, isFalse);
    expect(c.progress.reduced, isTrue);
    expect(c.progress.showDamage, isTrue);
    expect(c.progress.gems, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(v2), source);
    expect(jsonDecode(prefs.getString(v10)!), {
      ...jsonDecode(source) as Map,
      'schema': 10,
    });
    c.progress.parts = 222;
    await c.save();
    expect((await Campaign.open(storage)).progress.parts, 222);
    await c.reset();
    expect(prefs.getKeys(), isEmpty);
  });

  test('4042 giữ khóa v3 sau khi ghi v10 và đọc lại', () async {
    const v3 = 'z_def.save.v3';
    final source = jsonEncode({
      ...old,
      'schema': 3,
      'legacy': ['ice'],
    });
    SharedPreferences.setMockInitialValues({v3: source});
    final c = await Campaign.open(storage);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(v3), source);
    expect(jsonDecode(prefs.getString(v10)!)['schema'], 10);
    c.progress.parts++;
    await c.save();
    expect((await Campaign.open(storage)).progress.parts, 144);
    await c.reset();
    expect(prefs.getKeys(), isEmpty);
  });

  test('4043 giữ khóa v4 sau khi ghi v10 và đọc lại', () async {
    const v4 = 'z_def.save.v4';
    final source = jsonEncode({
      ...old,
      'schema': 4,
      'legacy': ['ice'],
    });
    SharedPreferences.setMockInitialValues({v4: source});
    final c = await Campaign.open(storage);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(v4), source);
    expect(jsonDecode(prefs.getString(v10)!)['schema'], 10);
    c.progress.parts++;
    await c.save();
    expect((await Campaign.open(storage)).progress.parts, 144);
    await c.reset();
    expect(prefs.getKeys(), isEmpty);
  });

  test('4056 giữ khóa v5 sau khi ghi v10 và đọc lại', () async {
    const v5 = 'z_def.save.v5';
    final source = jsonEncode({
      ...old,
      'schema': 5,
      'legacy': ['ice'],
    });
    SharedPreferences.setMockInitialValues({v5: source});
    final c = await Campaign.open(storage);
    final prefs = await SharedPreferences.getInstance();
    // Cài lại 2.16.0 thì về đúng tiến trình trước khi cập nhật.
    expect(prefs.getString(v5), source);
    expect(jsonDecode(prefs.getString(v10)!)['schema'], 10);
    c.progress.parts++;
    await c.save();
    expect((await Campaign.open(storage)).progress.parts, 144);
    expect(prefs.getString(v5), source);
    await c.reset();
    expect(prefs.getKeys(), isEmpty);
  });

  test('4059 giữ khóa v6 sau khi ghi v10 và đọc lại', () async {
    const v6 = 'z_def.save.v6';
    final source = jsonEncode({
      ...old,
      'schema': 6,
      'legacy': ['ice'],
    });
    SharedPreferences.setMockInitialValues({v6: source});
    final c = await Campaign.open(storage);
    final prefs = await SharedPreferences.getInstance();
    // Cài lại 2.18.0 thì về đúng tiến trình trước khi cập nhật.
    expect(prefs.getString(v6), source);
    expect(jsonDecode(prefs.getString(v10)!)['schema'], 10);
    c.progress.parts++;
    await c.save();
    expect((await Campaign.open(storage)).progress.parts, 144);
    expect(prefs.getString(v6), source);
    await c.reset();
    expect(prefs.getKeys(), isEmpty);
  });

  test('4060 giữ khóa v7 sau khi ghi v10 và đọc lại', () async {
    const v7 = 'z_def.save.v7';
    final source = jsonEncode({
      ...old,
      'schema': 7,
      'legacy': ['ice'],
    });
    SharedPreferences.setMockInitialValues({v7: source});
    final c = await Campaign.open(storage);
    final prefs = await SharedPreferences.getInstance();
    // Cài lại 2.19.0 thì về đúng tiến trình trước khi cập nhật.
    expect(prefs.getString(v7), source);
    expect(jsonDecode(prefs.getString(v10)!)['schema'], 10);
    c.progress.parts++;
    await c.save();
    expect((await Campaign.open(storage)).progress.parts, 144);
    expect(prefs.getString(v7), source);
    await c.reset();
    expect(prefs.getKeys(), isEmpty);
  });

  test('4064 giữ khóa v8 sau khi ghi v10 và đọc lại', () async {
    const v8 = 'z_def.save.v8';
    final source = jsonEncode({
      ...old,
      'schema': 8,
      'legacy': ['ice'],
    });
    SharedPreferences.setMockInitialValues({v8: source});
    final c = await Campaign.open(storage);
    final prefs = await SharedPreferences.getInstance();
    // Cài lại 2.23.0 thì về đúng tiến trình trước khi cập nhật.
    expect(prefs.getString(v8), source);
    expect(jsonDecode(prefs.getString(v10)!)['schema'], 10);
    c.progress.parts++;
    await c.save();
    expect((await Campaign.open(storage)).progress.parts, 144);
    expect(prefs.getString(v8), source);
    await c.reset();
    expect(prefs.getKeys(), isEmpty);
  });

  test('4065 giữ khóa v9 sau khi ghi v10 và đọc lại', () async {
    const v9 = 'z_def.save.v9';
    final source = jsonEncode({
      ...old,
      'schema': 9,
      'legacy': ['ice'],
    });
    SharedPreferences.setMockInitialValues({v9: source});
    final c = await Campaign.open(storage);
    final prefs = await SharedPreferences.getInstance();
    // Cài lại 2.24.0 thì về đúng tiến trình trước khi cập nhật.
    expect(prefs.getString(v9), source);
    expect(jsonDecode(prefs.getString(v10)!)['schema'], 10);
    c.progress.parts++;
    await c.save();
    expect((await Campaign.open(storage)).progress.parts, 144);
    expect(prefs.getString(v9), source);
    await c.reset();
    expect(prefs.getKeys(), isEmpty);
  });

  test(
    'Chơi lại chỉ xóa các bản lưu, mở lại không chuyển v1 lần nữa',
    () async {
      const other = {
        'z_def.best.v1': 412,
        'giu_cong.records.v1': 'v0.1',
        'petserve.settings': true,
      };
      SharedPreferences.setMockInitialValues({...other, v1: jsonEncode(old)});
      final c = await Campaign.open(storage);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), containsAll([v1, v10]));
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
