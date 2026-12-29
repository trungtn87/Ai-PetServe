import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/evolution.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/board_fx.dart';
import 'package:z_def/ui/board_painter.dart';
import 'package:z_def/ui/hub.dart';
import 'package:z_def/ui/play_screen.dart';
import 'package:z_def/ui/zones.dart';

import 'helpers.dart';

class _Save implements ZDefStorage {
  _Save(this.value);
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String hp) async => value = hp;
  @override
  Future<void> deleteSave() async => value = null;
}

class _Broken extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => key.endsWith('board.webp')
      ? throw FlutterError('thiếu $key')
      : ByteData.sublistView(utf8.encode('hỏng'));
}

final _old = RegExp(
  r'(?<!\p{L})(robot|bọ|vườn|nhựa|hạt giống|rào|kiến|gián|muỗi|ong|mối|dế|bướm|gai|nấm|rễ|bùn|đầm|hào)(?!\p{L})',
  caseSensitive: false,
  unicode: true,
);

Game _crowd() {
  final g = Game(
    singleSoldierWaves(),
    seed: 7,
    effects: true,
    loadout: Loadout(
      towers: [TowerType.gun, TowerType.cannon, TowerType.ice],
      skills: [Skill.strike],
    ),
  )..energy = 900;
  g.build(2, TowerType.gun);
  g.build(3, TowerType.cannon);
  g.build(6, TowerType.ice);
  g.start();
  for (final (i, t) in RobotType.values.indexed) {
    g.robots.add(Robot(100 + i, t, i % 7 + 1)..distance = (2 + i % 8) * units);
  }
  return g;
}

void main() {
  final art = Directory('${packageRoot()}/assets/art');
  test('Đủ khung cho mọi quái, tháp, bản đồ; tranh dưới 5 MB', () {
    final index = jsonDecode(
      File('${art.path}/index.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final frames = <String>{};
    for (final sheet in index.entries) {
      expect(File('${art.path}/${sheet.key}.webp').existsSync(), isTrue);
      for (final e in (sheet.value as Map<String, dynamic>).entries) {
        expect(e.value, hasLength(8));
        expect(frames.add(e.key), isTrue, reason: '${e.key} lặp');
      }
    }
    for (final z in Zone.values) {
      expect(File('${art.path}/${z.board}.webp').existsSync(), isTrue);
    }
    final heavy = index['mob_heavy'] as Map<String, dynamic>;
    final leaders = {
      for (final zone in Zone.values)
        (heavy[zone.chiefFrame] as List).take(4).join(','),
    };
    expect(leaders, hasLength(Zone.values.length));
    expect(
      leaders,
      isNot(contains((heavy['heavy_0'] as List).take(4).join(','))),
    );
    expect(frames, {
      for (final s in ['truck', 'truckl', 'truckr'])
        for (var i = 0; i < 2; i++) '${s}_$i',
      for (final s in ['driller', 'hive'])
        for (var i = 0; i < 4; i++) '${s}_$i',
      for (final s in ['thief', 'thiefc'])
        for (var i = 0; i < 8; i++) '${s}_$i',
      'truck_x', 'driller_x', 'hive_x',
      for (final zone in Zone.values) zone.chiefFrame,
      // Căn cứ: hình công trình cỡ hai, cỡ ba và chân dung Nữ chúa.
      'queen_face',
      'engl', 'engr', 'engl_x', 'engr_x',
      for (var i = 0; i < 8; i++) ...['mad_$i', 'madx_$i'],
      for (final f in Facility.values) ...['hub_${f.name}2', 'hub_${f.name}3'],
      for (final name in [
        for (final r in RobotType.values) r.name,
        'wormb',
        'digsub',
        'queen',
        'queenx',
        'pod',
      ])
        for (var i = 0; i < 8; i++) '${name}_$i',
      for (final t in TowerType.values) ...[
        for (var i = 0; i < 6; i++) '${t.name}_$i',
        '${t.name}_s0',
        // Hình riêng từ cấp 4, 7 và 10.
        for (var n = 1; n <= 3; n++) ...[
          for (var i = 0; i < 6; i++) '${t.name}${n}_$i',
          '${t.name}${n}_s0',
        ],
      ],
      // Chó máy, bình độc và chuồng lúc chó đang ở ngoài.
      for (final n in ['', '1', '2', '3']) 'kennel${n}_e0',
      for (var i = 0; i < 6; i++) ...['dog_$i', 'dogb_$i'],
      'bottle_0',
      for (final f in Fusion.values) ...[
        for (var i = 0; i < 6; i++) 'f_${f.name}_$i',
        'f_${f.name}_s0',
      ],
      'f_venomPack_e0',
      for (final action in [
        'soldier_a',
        'runner_a',
        'heavy_a',
        'breaker_a',
        'shielder_a',
        'engineer_a',
        'digger_e',
        'hatch_h',
        'queen_c',
        'queenx_c',
      ])
        for (var i = 0; i < 4; i++) '$action$i',
      for (var i = 0; i < 6; i++) 'core_$i',
      for (var i = 0; i < 4; i++) 'channel_$i',
      'pad_0',
      for (var k = 1; k <= 3; k++) ...[
        for (var i = 0; i < 8; i++) 'mech${k}_$i',
        'mech${k}_s0',
      ],
      // Ba máy của 18A và tảng đá ở tầng Mưa đá.
      for (final rig in ['ray', 'mortar', 'fire'])
        for (var i = 0; i < 8; i++) 'rig_${rig}_$i',
      'rock',
      'road_crate', 'road_block', 'road_anvil', 'road_pod',
      for (int i = 0; i < 2; i++) 'road_drum_$i',
      for (int i = 0; i < 4; i++) 'road_thief_$i',
      'zm_plate',
      for (final machine in ['press', 'vent', 'acid', 'chute', 'cocoon'])
        for (final i in [0, 1]) 'zm_${machine}_$i',
      'block_0',
      // Ba trùm của 16A gồm nhiều tranh rời.
      ...['crate', 'giftbox', 'medal1', 'medal2', 'medal3'],
      for (var i = 0; i < 8; i++) ...['eye_$i', 'giant_$i', 'hound_$i'],
      for (var i = 0; i < 3; i++) 'eyeshut_$i',
      for (var i = 0; i < 4; i++) ...[
        'eyestalk_$i',
        for (final side in ['l', 'r', 'm']) 'hound${side}_$i',
      ],
      for (final side in ['l', 'r', 'm']) 'hound${side}_f',
      for (final side in ['l', 'r']) ...[
        'hound${side}_x',
        'tank$side',
        'tank${side}_x',
      ],
    });
    final bytes = art.listSync().whereType<File>().fold(
      0,
      (sum, f) => sum + f.lengthSync(),
    );
    // Bản 2.7.0 có 1,2 MB, phiếu 12B cho thêm tối đa 3 MB, phiếu 16 cho
    // thêm tối đa 1,5 MB và ba trùm mới dùng chừng 0,33 MB. Phiếu 17 cũng cho
    // thêm 1,5 MB, ba tháp mới dùng 0,46 MB. Phiếu 18 cho thêm 1 MB, ba máy và
    // ba tháp ghép dùng 0,31 MB.
    // 1B thêm một tấm riêng. Phần còn lại, kể cả index, vẫn dưới 5 MiB.
    final machines = File('${art.path}/zone_machines.webp').lengthSync();
    expect(machines, lessThanOrEqualTo(68108));
    final mad = File('${art.path}/mob_mad.webp').lengthSync();
    expect(mad, lessThanOrEqualTo(180000));
    final missions = File('${art.path}/missions.webp').lengthSync();
    expect(missions, lessThanOrEqualTo(130000));
    expect(bytes - machines - mad - missions, lessThan(5 * 1024 * 1024));
  });

  testWidgets('Tranh hỏng thì vẽ hình thay thế, trận không dừng', (
    tester,
  ) async {
    final log = debugPrint;
    debugPrint = (_, {wrapWidth}) {};
    await tester.runAsync(() => ZArt.open(bundle: _Broken()));
    debugPrint = log;
    addTearDown(ZArt.close);
    expect(ZArt.current.value!.loaded(ZArt.base), isFalse);
    expect(ZArt.current.value!.has('soldier_0'), isFalse);
    final g = _crowd();
    final fx = BoardFx();
    for (var i = 0; i < 60; i++) {
      g.step();
      fx.observe(g);
    }
    await tester.pumpWidget(
      MaterialApp(
        home: CustomPaint(
          size: const Size(350, 700),
          painter: BoardPainter(g, 2, TowerType.gun, const TextStyle(), fx: fx),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  test('Dấu vết chỉ đọc trận: có và không có thì kết quả như nhau', () {
    final plain = _crowd(), watched = _crowd();
    final fx = BoardFx();
    var seen = 0;
    for (var i = 0; i < 20 * hz; i++) {
      if (i == 40) {
        plain.strike(6);
        watched.strike(6);
      }
      plain.step();
      watched.step();
      final before = fx.deaths.length;
      fx.observe(watched);
      if (fx.deaths.length > before) seen++;
    }
    expect(seen, greaterThan(0));
    expect(fx.strikeRow, 6);
    for (final read in <Object Function(Game)>[
      (g) => g.wall,
      (g) => g.energy,
      (g) => g.killed,
      (g) => g.totalDamage,
      (g) => [for (final r in g.robots) (r.id, r.hp, r.distance, r.column)],
    ]) {
      expect(read(watched), read(plain));
    }
  });

  test('Nhật ký cũ đọc ra tên mới, chuỗi lưu giữ nguyên', () {
    for (final (saved, shown) in [
      (
        '62% sát thương tháp trong 3 trận gần nhất đến từ Gai bắn.',
        '62% sát thương tháp trong 3 trận gần nhất đến từ Súng liên thanh.',
      ),
      (
        '51% sát thương tháp trong 1 trận gần nhất đến từ Đầm lầy.',
        '51% sát thương tháp trong 1 trận gần nhất đến từ Bể axit.',
      ),
      (
        'Bọ bị làm chậm tổng cộng 95 giây trong 3 trận gần nhất.',
        'Quái bị làm chậm tổng cộng 95 giây trong 3 trận gần nhất.',
      ),
    ]) {
      final d = Discovery(3, DateTime(2026), Mutation.armor, saved);
      expect(d.displayReason, shown);
      expect(d.toJson()['reason'], saved);
    }
  });

  testWidgets('Bài đã tạo từ bản cũ hiện chữ mới, đợt quái giữ nguyên', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()
      ..stars.addAll({for (var i = 1; i <= 10; i++) i: 3})
      ..chapter = 3;
    p.prepare(loadTemplates(), loadChapter().last);
    final data = jsonDecode(p.encode()) as Map<String, dynamic>;
    void age(Object? node) {
      if (node is Map<String, dynamic>) {
        if (node.containsKey('story')) {
          node['story'] = 'Kiến lính nấp sau đoàn bọ hung giáp.';
          node['name'] = node['chapter'] = 'Đoàn bọ giáp';
        }
        node.values.forEach(age);
      } else if (node is List) {
        node.forEach(age);
      }
    }

    age(data);
    final raw = jsonEncode(data);
    expect(raw, contains('Đoàn bọ giáp'));
    final waves = Progress.decode(raw).generated[11]!.waves;
    final save = _Save(raw);
    await tester.pumpWidget(
      MaterialApp(
        home: ZDefHome(
          storage: save,
          levels: loadChapter(),
          chapters: loadTemplates(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    void clean() {
      for (final t in tester.widgetList<Text>(find.byType(Text))) {
        final text = t.data ?? t.textSpan?.toPlainText() ?? '';
        expect(text, isNot(matches(_old)), reason: text);
      }
    }

    clean();
    await tester.tap(find.text('Chiến dịch'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đoàn khổng lồ'), findsWidgets);
    clean();
    expect(Progress.decode(save.value!).generated[11]!.waves, waves);
  });

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(360, 640), 1.3),
    (Size(412, 915), 1.3),
    (Size(800, 1280), 1.0),
  ]) {
    testWidgets('Trận vừa màn ${size.width}×${size.height}, chữ ×$scale', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final p = Progress();
      await tester.pumpWidget(
        MaterialApp(
          home: PlayScreen(
            scenario: loadScenario(),
            campaign: Campaign(_Save(null), p),
            level: 1,
            loadout: Loadout(
              towers: TowerType.values.take(5).toList(),
              skills: Skill.values.take(2).toList(),
            ),
          ),
        ),
      );
      final play = tester.state<PlayScreenState>(find.byType(PlayScreen));
      Offset slot(int column) {
        final rect = tester.getRect(find.byKey(const Key('z-board')));
        return Offset(
          rect.left + (column - .5) * rect.width / columns,
          rect.bottom - rect.height / wallRow / 2,
        );
      }

      expect(tester.takeException(), isNull);
      await tester.tapAt(slot(2));
      await tester.pump();
      await tester.tap(find.textContaining('Đặt ·'));
      await tester.pump();
      expect(play.game.at(2)?.type, TowerType.gun);
      await tester.tap(find.text('Bắt đầu'));
      play.advance(3000000);
      await tester.pump();
      expect(find.byTooltip('Bùng sức 50 năng lượng'), findsNothing);
      await tester.tapAt(slot(2));
      await tester.pump();
      expect(find.byTooltip('Bùng sức 50 năng lượng'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
