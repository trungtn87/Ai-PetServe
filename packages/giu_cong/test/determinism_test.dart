import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:giu_cong/core/core.dart';

import 'helpers.dart';

void main() {
  final config = loadConfig();
  final maps = {for (final m in loadMaps()) m.id: m};
  final fixture = File('${packageRoot()}/test/fixtures/sample_replay.json');

  test('Cùng map, seed và lệnh xây cho cùng kết quả từng dòng', () {
    for (final map in maps.values) {
      final replay = BalanceBot(config).randomReplay(map, 3);
      final first = playReplay(config, map, replay);
      final second = playReplay(config, map, replay);
      expect(describeGameState(second), describeGameState(first), reason: map.id);
    }
  });

  test('Seed khác chỉ đổi lúc robot ra cửa, không đổi luật', () {
    final map = maps['hai_canh']!;
    const builds = [BuildCommand(1, 'o7', TowerType.cannon), BuildCommand(1, 'o8', TowerType.pulse)];
    final a = playReplay(config, map, Replay(mapId: map.id, seed: 1, builds: builds));
    final b = playReplay(config, map, Replay(mapId: map.id, seed: 2, builds: builds));
    expect(a.plans.first.plan.id, b.plans.first.plan.id);
  });

  test('Bản ghi ván mẫu vẫn ra đúng kết quả đã lưu', () {
    final json = jsonDecode(fixture.readAsStringSync()) as Map<String, Object?>;
    final replay = Replay.fromJson(json['replay']! as Map<String, Object?>);
    final game = playReplay(config, maps[replay.mapId]!, replay);
    expect(describeGameState(game), json['expected']);
  });

  test('Bản ghi đọc lại từ JSON giữ nguyên', () {
    const replay = Replay(
      mapId: 'dai_ngan',
      seed: 42,
      builds: [BuildCommand(1, 'o4', TowerType.cannon), BuildCommand(2, 'o6', TowerType.slow)],
    );
    final again = Replay.fromJson(jsonDecode(jsonEncode(replay.toJson())) as Map<String, Object?>);
    expect(jsonEncode(again.toJson()), jsonEncode(replay.toJson()));
  });

  test('Một ván chạy nhanh dưới 50 ms', () {
    final map = maps['dai_ngan']!;
    final replay = BalanceBot(config).randomReplay(map, 7);
    playReplay(config, map, replay); // làm nóng
    final watch = Stopwatch()..start();
    const runs = 20;
    for (var i = 0; i < runs; i++) {
      playReplay(config, map, replay);
    }
    expect(watch.elapsedMilliseconds / runs, lessThan(50));
  });

  test('Lõi không import Flutter', () {
    final dir = Directory('${packageRoot()}/lib/core');
    for (final file in dir.listSync().whereType<File>()) {
      final source = file.readAsStringSync();
      expect(source.contains('package:flutter'), isFalse, reason: file.path);
      expect(source.contains('package:material_ui'), isFalse, reason: file.path);
      expect(source.contains('dart:ui'), isFalse, reason: file.path);
    }
  });
}
