import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/board_painter.dart';
import 'package:z_def/ui/zones.dart';

import 'helpers.dart';
import 'herds_test.dart' show field;

class _Art extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    File(key.replaceFirst('packages/z_def', packageRoot())).readAsBytesSync(),
  );
}

Game scene(int zone, {int count = 2}) {
  final g = field(chapter: zone + 12);
  final pair = Herd.zones[zone];
  for (int i = 0; i < count; i++) {
    final h = pair[i % 2];
    final r = Robot(
      100 + i,
      i.isEven ? RobotType.soldier : RobotType.heavy,
      count == 2 ? (i.isEven ? 3 : 5) : i % 7 + 1,
      herd: h,
    )..distance = (count == 2 ? (i.isEven ? 3 : 7) : 1 + i % 6) * units;
    g.robots.add(r);
  }
  if (count == 2) {
    if (zone == 3) {
      g.robots.add(
        Robot(102, RobotType.runner, 4, herd: Herd.chain)..distance = 5 * units,
      );
    }
    for (final c in [2, 5, 7]) {
      g.towers.add(g.preview(c, TowerType.cannon)..reload = 300);
    }
    g.step();
    if (zone == 4) g.towers[1].webUntil = 60;
  }
  return g;
}

BoardPainter board(Game g) =>
    BoardPainter(g, null, TowerType.gun, const TextStyle(fontSize: 12));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('144 khung riêng, không trùng mục lục cũ', () {
    Map<String, dynamic> read(String name) => jsonDecode(
      File('${packageRoot()}/assets/$name/index.json').readAsStringSync(),
    );
    final seen = {
      for (final sheet in read('art').values) ...(sheet as Map).keys,
    };
    final data = read('herds');
    expect(
      data.keys,
      unorderedEquals(Herd.values.map((h) => 'herd_${h.name}')),
    );
    for (final h in Herd.values) {
      final frames = data['herd_${h.name}'] as Map;
      expect(
        frames.keys,
        unorderedEquals([
          for (final base in [
            h.name,
            if (h == Herd.chain) 'chainb',
            if (h == Herd.crab) 'crabx',
          ]) ...[
            for (int i = 0; i < 8; i++) '${base}_$i',
            for (int i = 0; i < 4; i++) '${base}_a$i',
          ],
        ]),
      );
      for (final entry in frames.entries) {
        expect(seen.add(entry.key), isTrue);
        expect(entry.value, hasLength(8));
      }
    }
  });
  for (int z = 0; z < 5; z++) {
    test('Tranh ${Zone.values[z].label} và 160 quái', () async {
      final g = scene(z);
      final sheets = sheetsFor(g);
      expect(sheets.where((s) => s.startsWith('herd_')), hasLength(2));
      await ZArt.open(bundle: _Art(), all: true);
      addTearDown(ZArt.close);
      for (final h in Herd.zones[z]) {
        expect(ZArt.current.value!.loaded('herd_${h.name}'), isTrue);
      }
      const size = Size(364, 700);
      final recorder = ui.PictureRecorder();
      board(g).paint(Canvas(recorder), size);
      final picture = recorder.endRecording();
      final image = await picture.toImage(364, 700);
      await expectLater(image, matchesGoldenFile('goldens/herd_$z.png'));
      image.dispose();
      picture.dispose();
      final crowd = scene(z, count: 160);
      crowd.step();
      final canvas = TestRecordingCanvas();
      board(crowd).paint(canvas, size);
      // Đo cả lượt đầu. Đổi sân sau 200 nhịp để quái chưa chạm tường.
      const rounds = 5, ticks = 200;
      final clock = Stopwatch();
      for (int i = 0; i < rounds; i++) {
        final run = i == 0 ? crowd : (scene(z, count: 160)..step());
        clock.start();
        run.steps(ticks);
        clock.stop();
        expect(run.robots, hasLength(160));
      }
      final average = clock.elapsedMicroseconds / (rounds * ticks);
      // ignore: avoid_print
      print('Khu $z · $average μs · ${canvas.invocations.length} lệnh');
      expect(average, lessThan(1000));
      expect(canvas.invocations.length, lessThanOrEqualTo(900));
    });
  }
}
