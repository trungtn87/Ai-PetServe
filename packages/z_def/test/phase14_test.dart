import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:z_def/core/catalog.dart';
import 'package:z_def/core/config.dart';
import 'package:z_def/core/game.dart';
import 'package:z_def/core/progress.dart';
import 'package:z_def/core/storage.dart';
import 'package:z_def/ui/art.dart';
import 'package:z_def/ui/base.dart';
import 'package:z_def/ui/campaign_view.dart';
import 'package:z_def/ui/hub.dart';
import 'package:z_def/ui/play_screen.dart';
import 'package:z_def/ui/squad.dart';

import 'helpers.dart';

class _Art extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    File(key.replaceFirst('packages/z_def', packageRoot())).readAsBytesSync(),
  );
}

class _Save implements ZDefStorage {
  _Save(this.value);
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String save) async => value = save;
  @override
  Future<void> deleteSave() async => value = null;
}

/// Tiến trình đã thắng tới bài [won], đủ tháp và có linh kiện.
Progress _late(int won, {int parts = 1240}) {
  final p = Progress()
    ..parts = parts
    ..chapter = chapterOf(won + 1);
  for (var i = 1; i <= won; i++) {
    p.stars[i] = 3;
  }
  for (final t in TowerType.values) {
    p.towers[t] = 1 + (6 + t.index * 3) % 10;
    p.ammo[t] = 3;
  }
  p.towers[TowerType.gun] = 10;
  p.ammo[TowerType.gun] = 5;
  p.apex[TowerType.gun] = Apex.rapid;
  p.modules['pierce'] = 2;
  p.prepare(loadTemplates(paths: true), loadChapter().last);
  return p;
}

Future<_Save> _open(WidgetTester tester, Progress p) async {
  final save = _Save(p.encode());
  await tester.pumpWidget(
    MaterialApp(
      home: ZDefHome(
        key: UniqueKey(),
        storage: save,
        levels: loadChapter(),
        chapters: loadTemplates(paths: true),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return save;
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => ZArt.open(bundle: _Art(), all: true));

  test('Tranh căn cứ có đủ hình cho mỗi công trình và chỉ giữ khi cần', () {
    final art = ZArt.current.value!;
    for (final f in Facility.values) {
      for (final tier in [2, 3]) {
        expect(art.has('hub_${f.name}$tier'), isTrue, reason: f.label);
      }
    }
    expect(art.has('queen_face'), isTrue);
    expect(HubView.sheets.every(art.loaded), isTrue);
    var bytes = 0;
    for (final name in ['hub', 'hub_parts']) {
      bytes += File('${packageRoot()}/assets/art/$name.webp').lengthSync();
    }
    expect(bytes, lessThan(3 << 20));
  });

  test('Công trình lớn dần theo cấp, số đỏ đếm đúng thứ mua được', () {
    final fresh = Progress();
    for (final f in Facility.values) {
      expect(f.tier(fresh, catalog), 1, reason: f.label);
      expect(f.ready(fresh, catalog), 0, reason: f.label);
    }
    fresh.parts = 30;
    // Thân của hai tháp đầu giá 30, đòn chính còn chờ thân cấp 2.
    expect(Facility.tree.ready(fresh, catalog), 2);
    expect(Facility.command.ready(fresh, catalog), 1);
    final full = _late(120, parts: 0);
    for (final u in catalog) {
      if (u.category == Category.active) {
        full.skills[Skill.values.byName(u.id)] = u.cap;
      }
      if (u.category == Category.passive) {
        full.passives[Passive.values.byName(u.id)] = u.cap;
      }
    }
    expect(Facility.command.tier(full, catalog), 3);
    expect(Facility.power.tier(full, catalog), 3);
    expect(Facility.mechanics.tier(full, catalog), 3);
    for (final f in Facility.values) {
      expect(f.ready(full, catalog), 0, reason: f.label);
      expect(f.done(full, catalog), inInclusiveRange(0, 1));
    }
    // Mọi nâng cấp đều thuộc đúng một công trình.
    for (final u in catalog) {
      expect(Facility.of(u), isNot(Facility.data), reason: u.id);
    }
  });

  testWidgets('Đánh tiếp vào thẳng bài chưa thắng, quay lại qua chiến dịch', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _open(tester, _late(32));
    await _tap(tester, find.byKey(const Key('continue')));
    expect(find.text('Chuẩn bị · Bài 3'), findsOneWidget);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.byType(CampaignMap), findsOneWidget);
    // Bài khóa xem được nhưng không vào được.
    await _tap(tester, find.byKey(const ValueKey('stage-34')));
    expect(find.text('Thắng bài 3 để mở'), findsOneWidget);
    await tester.tap(find.text('Trinh sát'));
    await tester.pumpAndSettle();
    expect(find.byType(CampaignMap), findsOneWidget);
    // Chạm lần hai vào bài đang chọn thì vào luôn.
    await _tap(tester, find.byKey(const ValueKey('stage-31')));
    await _tap(tester, find.byKey(const ValueKey('stage-31')));
    expect(find.text('Chuẩn bị · Bài 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Chương trước'));
    expect(find.text('Chương 6 / 7'), findsOneWidget);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.byType(HubView), findsOneWidget);
  });

  testWidgets('Bộ kiểm đội đổi ngay khi thêm hoặc bớt tháp', (tester) async {
    Future<void> show(Set<TowerType> towers, [Fusion? fusion]) =>
        tester.pumpWidget(
          MaterialApp(
            home: SquadCheck(
              const {RobotType.soldier, RobotType.heavy, RobotType.flying},
              towers,
              fusion,
            ),
          ),
        );
    await show({TowerType.cannon});
    expect(find.text('Đội này khắc 1 trên 3 loài quái'), findsOneWidget);
    expect(find.text('Còn thiếu Lửa · Khí nén'), findsOneWidget);
    await show({TowerType.cannon}, Fusion.twister);
    expect(find.text('Đội này khắc 3 trên 3 loài quái'), findsOneWidget);
    expect(find.textContaining('Còn thiếu'), findsNothing);
  });

  testWidgets('Thắng rồi bấm Bài tiếp thì vào bước chuẩn bị bài sau', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = Progress()
      ..towers[TowerType.gun] = 10
      ..reduced = true;
    final easy = singleSoldierWaves();
    await tester.pumpWidget(
      MaterialApp(
        home: ZDefHome(
          storage: _Save(p.encode()),
          levels: [easy, ...loadChapter().skip(1)],
          chapters: loadTemplates(paths: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('continue')));
    await _tap(tester, find.text('Vào trận'));
    final play = tester.state<PlayScreenState>(find.byType(PlayScreen));
    expect(play.game.build(2, TowerType.gun), isTrue);
    await tester.pump();
    await tester.tap(find.text('Bắt đầu'));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      while (play.game.fighting && play.game.waveTick < 100 * hz) {
        play.advance(100000);
      }
      await tester.pump();
      if (play.game.phase == Phase.choice) {
        await tester.tap(
          find.text(
            play.game.choices.firstWhere((t) => t != Tactic.scout).label,
          ),
        );
        await tester.pump();
      }
      if (i < 3) {
        await tester.tap(find.text('Đợt tiếp'));
        await tester.pump();
      }
    }
    await tester.pumpAndSettle();
    if (find.text('Tiếp tục').evaluate().isNotEmpty) {
      await _tap(tester, find.text('Tiếp tục'));
    }
    expect(find.text('Chiến thắng'), findsOneWidget);
    await _tap(tester, find.text('Bài tiếp'));
    expect(find.text('Chuẩn bị · Bài 2'), findsOneWidget);
    expect(find.byType(PlayScreen), findsNothing);
  });

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(360, 640), 1.3),
    (Size(412, 915), 1.0),
    (Size(412, 915), 2.0),
    (Size(800, 1280), 1.0),
  ]) {
    testWidgets(
      'Mọi màn ngoài trận vừa màn ${size.width}×${size.height}, chữ ×$scale',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        Future<void> back() async {
          await tester.tap(find.byTooltip('Quay lại'));
          await tester.pumpAndSettle();
        }

        for (final p in [Progress(), _late(32), _late(119), _late(169)]) {
          await _open(tester, p);
          expect(tester.takeException(), isNull);
          for (final f in Facility.values) {
            await _tap(tester, find.text(f.label));
            expect(find.byType(HubView), findsNothing, reason: f.label);
            expect(tester.takeException(), isNull, reason: f.label);
            await back();
          }
          // Mọi nhánh của mọi tab đều chạm được và có thẻ.
          await _tap(tester, find.text(Facility.tree.label));
          final tabs = tester.widget<TabBar>(find.byType(TabBar)).controller!;
          for (var i = 0; i < tabs.length; i++) {
            tabs.index = i;
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: 'tab $i');
          }
          await back();
          await _tap(tester, find.text('Chiến dịch'));
          expect(tester.takeException(), isNull);
          for (var n = p.first; n < p.first + 5; n++) {
            await _tap(tester, find.byKey(ValueKey('stage-$n')));
            expect(tester.takeException(), isNull, reason: 'bài $n');
          }
          await _tap(tester, find.byKey(ValueKey('stage-${p.first}')));
          await _tap(tester, find.text('Trinh sát'));
          final more = find.byKey(const Key('scout-more'));
          await _tap(tester, more);
          expect(tester.takeException(), isNull);
          for (final t in p.opened.take(3)) {
            await _tap(tester, find.byKey(ValueKey('pick-${t.name}')));
          }
          expect(tester.takeException(), isNull);
        }
      },
    );
  }

  testWidgets('Mỗi nhánh của cây mở đúng thẻ nâng cấp', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = _late(169, parts: 100000);
    await _open(tester, p);
    await _tap(tester, find.text(Facility.tree.label));
    final tabs = tester.widget<TabBar>(find.byType(TabBar)).controller!;
    final seen = <String>{};
    for (var i = 0; i < TowerType.values.length + 3; i++) {
      tabs.index = i;
      await tester.pumpAndSettle();
      final ids = [
        for (final e in find.byType(GestureDetector).evaluate())
          if (e.widget.key case ValueKey(:final String value)
              when value.startsWith('node-'))
            value.substring(5),
      ];
      for (final id in ids) {
        await _tap(tester, find.byKey(ValueKey('node-$id')));
        final buy = find.byKey(ValueKey('tree-$id'));
        final upgrade = catalog
            .where((u) => '${u.category.name}-${u.id}' == id)
            .firstOrNull;
        if (upgrade != null) {
          seen.add(id);
          expect(
            buy,
            upgrade.cost(p) == null ? findsNothing : findsOneWidget,
            reason: id,
          );
        }
      }
    }
    // Không nâng cấp nào của bản trước bị rơi khỏi cây.
    expect(seen, {for (final u in catalog) '${u.category.name}-${u.id}'});
  });
}
