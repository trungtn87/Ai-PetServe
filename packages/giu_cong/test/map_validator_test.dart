import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:giu_cong/core/core.dart';

import 'helpers.dart';

Map<String, Object?> _mapJson(String file) =>
    jsonDecode(File('${packageRoot()}/assets/maps/$file').readAsStringSync()) as Map<String, Object?>;

/// Chép sâu để sửa mà không đụng bản gốc.
Map<String, Object?> _copy(Map<String, Object?> json) => jsonDecode(jsonEncode(json)) as Map<String, Object?>;

void main() {
  final config = loadConfig();

  test('Ba map vẽ tay đều hợp lệ', () {
    for (final map in loadMaps()) {
      expect(validateMap(map, config), isEmpty, reason: map.id);
    }
  });

  test('Đường đứt bị từ chối', () {
    final json = _copy(_mapJson('hai_canh.json'));
    final paths = json['paths']! as Map<String, Object?>;
    final a = paths['A']! as List;
    a.removeAt(4);
    final errors = validateMap(GameMap.fromJson(json), config);
    expect(errors.any((e) => e.contains('đứt')), isTrue, reason: errors.join('\n'));
  });

  test('Đường không về lõi bị từ chối', () {
    final json = _copy(_mapJson('hai_canh.json'));
    final paths = json['paths']! as Map<String, Object?>;
    (paths['B']! as List).removeLast();
    final errors = validateMap(GameMap.fromJson(json), config);
    expect(errors.any((e) => e.contains('không kết thúc ở lõi')), isTrue, reason: errors.join('\n'));
  });

  test('Ô xây đè đường bị từ chối', () {
    final json = _copy(_mapJson('duong_cheo.json'));
    final slots = json['slots']! as List;
    (slots.first as Map<String, Object?>)['cell'] = [1, 1];
    (slots.first as Map<String, Object?>)['role'] = 'A-cua';
    final errors = validateMap(GameMap.fromJson(json), config);
    expect(errors.any((e) => e.contains('đè lên đường')), isTrue, reason: errors.join('\n'));
  });

  test('Phương án quá ngân sách bị từ chối', () {
    final json = _copy(_mapJson('dai_ngan.json'));
    final waves = json['waves']! as List;
    final plan = ((waves[2] as Map)['plans'] as List).first as Map<String, Object?>;
    final lanes = plan['lanes']! as Map<String, Object?>;
    final lane = lanes.values.first! as List;
    (lane.first as Map<String, Object?>)['count'] = ((lane.first as Map)['count'] as int) + 1;
    final errors = validateMap(GameMap.fromJson(json), config);
    expect(errors.any((e) => e.contains('ngân sách')), isTrue, reason: errors.join('\n'));
  });

  test('Thiếu phương án ở đợt sau bị từ chối', () {
    final json = _copy(_mapJson('hai_canh.json'));
    final waves = json['waves']! as List;
    ((waves[1] as Map)['plans'] as List).removeLast();
    final errors = validateMap(GameMap.fromJson(json), config);
    expect(errors.any((e) => e.contains('cần 2 phương án')), isTrue, reason: errors.join('\n'));
  });

  test('Vai trò ô xây phải khớp vị trí', () {
    final json = _copy(_mapJson('hai_canh.json'));
    final slots = json['slots']! as List;
    (slots.first as Map<String, Object?>)['role'] = 'B-loi';
    final errors = validateMap(GameMap.fromJson(json), config);
    expect(errors.any((e) => e.contains('đúng ra là')), isTrue, reason: errors.join('\n'));
  });
}
