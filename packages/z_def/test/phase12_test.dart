import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show Endian;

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

/// Cỡ ảnh đọc từ đầu tệp WebP, đủ ba kiểu gói.
(int, int) _webpSize(Uint8List b) {
  final d = ByteData.sublistView(b);
  int u24(int at) => d.getUint16(at, Endian.little) | b[at + 2] << 16;
  switch (String.fromCharCodes(b.sublist(12, 16))) {
    case 'VP8X':
      return (u24(24) + 1, u24(27) + 1);
    case 'VP8L':
      final v = d.getUint32(21, Endian.little);
      return ((v & 0x3fff) + 1, (v >> 14 & 0x3fff) + 1);
    default:
      return (
        d.getUint16(26, Endian.little) & 0x3fff,
        d.getUint16(28, Endian.little) & 0x3fff,
      );
  }
}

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
    // Mỗi quái đầu đàn có tấm riêng để trận chỉ nạp con của khu mình.
    for (final zone in Zone.values) {
      expect(index[zone.chiefFrame], contains(zone.chiefFrame));
    }
    expect(frames, {
      // Bản 8: lửa, khói, sét, băng, axit dùng chung ba chế độ.
      for (final (name, count) in const [
        ('fire', 12),
        ('smoke', 10),
        ('spark', 8),
        ('steel', 7),
        ('ice', 8),
        ('acid', 8),
        ('zap', 8),
        ('arc', 8),
        ('muzzle', 3),
        ('flame', 6),
        ('drone', 2),
      ])
        for (var i = 0; i < count; i++) 'fx_${name}_$i',
      ...['fx_ring', 'fx_goo', 'fx_scorch', 'fx_beam', 'fx_tracer'],
      for (final s in ['truck', 'truckl', 'truckr'])
        for (var i = 0; i < 2; i++) '${s}_$i',
      for (final s in ['driller', 'hive'])
        for (var i = 0; i < 4; i++) '${s}_$i',
      for (final s in ['thief', 'thiefc'])
        for (var i = 0; i < 8; i++) '${s}_$i',
      'truck_x', 'driller_x', 'hive_x',
      for (final zone in Zone.values) ...[
        zone.chiefFrame,
        for (var i = 0; i < 8; i++) '${zone.chiefFrame}_$i',
        for (var i = 0; i < 4; i++) '${zone.chiefFrame}_a$i',
      ],
      // Căn cứ: hình công trình cỡ hai, cỡ ba và chân dung Nữ chúa.
      'queen_face',
      for (var i = 0; i < 8; i++) ...['mad_$i', 'madx_$i'],
      for (final f in Facility.values) ...['hub_${f.name}2', 'hub_${f.name}3'],
      for (final way in ['down', 'side', 'up'])
        for (var load = 0; load < 2; load++) 'bot_${way}_$load',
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
      // Máy móc trên boong của năm khu.
      for (final zone in Zone.values)
        for (final part in const [
          ...['big', 'long', 'tall', 'a', 'b', 'c', 'd'],
          ...['deck0', 'deck1', 'deck2', 'deck3'],
        ])
          '${zone.yard}_$part',
      ...['crate', 'giftbox', 'medal1', 'medal2', 'medal3'],
      // Bệ bốn cấp và đầu súng xoay chín góc.
      for (var i = 0; i < 4; i++) '${Turret.mount}_$i',
      for (var i = 0; i < 9; i++) ...{
        for (final t in TowerType.values)
          if (Turret.turns(t, null))
            for (var tier = 0; tier < 4; tier++) 'turret_${t.name}${tier}_$i',
        for (final f in Fusion.values)
          if (Turret.turns(f.base, f)) 'turret_${f.name}_$i',
      },
      // Ba trùm của 16A. Đuôi x là lúc hai bên đã hỏng, solo là lúc mắt nhỏ
      // đã tách ra. Tranh rời của bộ cũ đã bỏ vì không nơi nào vẽ nữa.
      for (var i = 0; i < 8; i++) ...[
        'eye_$i',
        for (final n in ['giant', 'giantx', 'hound', 'houndx']) '${n}_$i',
      ],
      for (var i = 0; i < 3; i++) ...['eyeshut_$i', 'eyesolo_$i'],
      for (var i = 0; i < 4; i++) 'eyestalk_$i',
      'houndf_0',
      'houndf_1',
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
    final effects = File('${art.path}/fx.webp').lengthSync();
    expect(effects, lessThanOrEqualTo(280000));
    // Đầu súng xoay: bảy súng bốn cấp và năm súng ghép, chín góc mỗi kiểu.
    // Một trận chỉ nạp súng của đội mình.
    final turrets = art
        .listSync()
        .whereType<File>()
        .where((f) => f.uri.pathSegments.last.startsWith('turret_'))
        .fold(0, (sum, f) => sum + f.lengthSync());
    expect(turrets, lessThan(1700000));
    expect(
      bytes - machines - mad - missions - effects - turrets,
      lessThan(5 * 1024 * 1024),
    );
  });

  test('Quái, trùm và máy có dáng đi, dáng đánh thật; tranh dưới 8,3 MB', () {
    final herds = Directory('${packageRoot()}/assets/herds');
    final region = <String, String>{};
    var size = 0, decoded = 0;
    for (final folder in [art, herds]) {
      final index = jsonDecode(
        File('${folder.path}/index.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      for (final sheet in index.entries) {
        for (final e in (sheet.value as Map<String, dynamic>).entries) {
          region[e.key] = '${sheet.key} ${(e.value as List).take(4).join(' ')}';
        }
      }
      for (final f in folder.listSync().whereType<File>()) {
        size += f.lengthSync();
        if (!f.path.endsWith('.webp')) continue;
        final (w, h) = _webpSize(f.readAsBytesSync());
        decoded += w * h * 4;
      }
    }
    // Đếm vùng ảnh khác nhau, không đếm tên khung.
    Set<String> poses(String name, int count) => {
      for (var i = 0; i < count; i++) region['$name$i']!,
    };
    final fighters = [
      for (final t in [
        RobotType.soldier,
        RobotType.runner,
        RobotType.heavy,
        RobotType.breaker,
        RobotType.shielder,
        RobotType.engineer,
      ])
        t.name,
      for (final h in Herd.values) h.name,
      'crabx',
      'chainb',
      for (final z in Zone.values) z.chiefFrame,
    ];
    for (final name in fighters) {
      final walk = poses('${name}_', 8), hit = poses('${name}_a', 4);
      expect(walk, hasLength(greaterThanOrEqualTo(4)), reason: name);
      expect(
        hit.difference(walk),
        hasLength(greaterThanOrEqualTo(2)),
        reason: name,
      );
    }
    for (final name in [
      'swarm', 'flying', 'digger', 'larva', 'moth', //
      'queen', 'queenx', 'eye', 'giant', 'giantx', 'hound', 'houndx',
      'mad', 'madx', 'mech1', 'mech2', 'mech3',
      'rig_ray', 'rig_mortar', 'rig_fire',
    ]) {
      expect(
        poses('${name}_', 8),
        hasLength(greaterThanOrEqualTo(4)),
        reason: name,
      );
    }
    for (final (name, count, least) in [
      ('digger_e', 4, 4),
      ('road_thief_', 4, 4),
      ('eyestalk_', 4, 4),
      ('eyeshut_', 3, 3),
      ('eyesolo_', 3, 3),
      ('queen_c', 4, 3),
      ('queenx_c', 4, 3),
      ('houndf_', 2, 2),
    ]) {
      expect(
        poses(name, count),
        hasLength(greaterThanOrEqualTo(least)),
        reason: name,
      );
    }
    // Máy móc của năm khu thêm 0,33 MB. Một trận chỉ nạp máy của khu mình.
    // Đầu súng xoay thêm 1,6 MB. Một trận chỉ nạp súng của đội mình.
    expect(size, lessThan(8300000));
    expect(decoded, lessThan(142 * 1000 * 1000));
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
