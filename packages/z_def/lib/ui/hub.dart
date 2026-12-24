import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/config.dart' hide Element;
import '../core/evolution.dart';
import '../core/progress.dart';
import 'art.dart';
import 'palette.dart';
import 'pieces.dart';
import 'steel.dart';

/// Năm công trình của căn cứ. [spot] là tâm bệ trên tranh nền, tính theo phần
/// của bề rộng và chiều cao tranh.
enum Facility {
  tree(
    'Cây tiến hóa',
    'Tháp và module',
    Icons.account_tree_outlined,
    GcColors.pulse,
    Offset(.5, .246),
  ),
  command(
    'Đài chỉ huy',
    'Kỹ năng',
    Icons.cell_tower,
    GcColors.cannon,
    Offset(.21, .413),
  ),
  power(
    'Trạm năng lượng',
    'Hồi chiêu',
    Icons.bolt,
    GcColors.energy,
    Offset(.79, .413),
  ),
  mechanics(
    'Xưởng máy',
    'Tường và bệ tháp',
    Icons.factory_outlined,
    GcColors.core,
    Offset(.21, .703),
  ),
  data(
    'Sổ quan sát',
    'Nghiên cứu quái',
    Icons.menu_book_outlined,
    GcColors.mutation,
    Offset(.79, .703),
  );

  const Facility(this.label, this.subtitle, this.icon, this.color, this.spot);
  final String label, subtitle;
  final IconData icon;
  final Color color;
  final Offset spot;

  static Facility of(Upgrade u) => switch (u.category) {
    Category.active => command,
    Category.passive => switch (Passive.values.byName(u.id)) {
      Passive.wall || Passive.turret => mechanics,
      _ => power,
    },
    _ => tree,
  };

  /// Phần đã nâng của công trình, từ 0 tới 1.
  double done(Progress p, Iterable<Upgrade> items) {
    if (this == data) {
      return Mutation.values.where(p.decoded).length / Mutation.values.length;
    }
    var rank = 0, cap = 0;
    for (final u in items.where((u) => of(u) == this)) {
      final start = switch (u.category) {
        Category.tower || Category.ammo || Category.active => 1,
        _ => 0,
      };
      final owned = u.unlocked(p) || u.rank(p) > start;
      rank += owned ? u.rank(p) - start : 0;
      cap += u.cap - start;
    }
    return cap == 0 ? 0 : rank / cap;
  }

  /// Công trình có ba hình, to dần theo phần đã nâng. Chỉ là cảnh.
  int tier(Progress p, Iterable<Upgrade> items) => switch (done(p, items)) {
    < .25 => 1,
    < .7 => 2,
    _ => 3,
  };

  /// Số thứ mua được ngay với linh kiện đang có.
  int ready(Progress p, Iterable<Upgrade> items) {
    var n = items
        .where((u) => of(u) == this && (u.cost(p) ?? p.parts + 1) <= p.parts)
        .length;
    if (this == mechanics && refinable(p, null)) n++;
    if (this == tree) {
      for (final t in TowerType.values) {
        n += extras(p, t);
      }
      n += Fusion.values.where(p.canLearn).length;
    }
    return n;
  }
}

bool refinable(Progress p, TowerType? t) =>
    p.canRefine(t) && p.parts >= refinePrice(p.refinement(t));

/// Đỉnh chưa chọn, tinh luyện và lượt thông thạo đang chờ của một tháp.
int extras(Progress p, TowerType t) =>
    (p.apex[t] == null && p.apexNeeds(t).isEmpty && p.parts >= p.apexPrice(t)
        ? 1
        : 0) +
    (refinable(p, t) ? 1 : 0) +
    (p.owns(t) ? p.mastery[t]?.pending ?? 0 : 0);

/// Căn cứ dựng 3D. Chạm công trình hoặc tên của nó để vào.
class HubView extends StatelessWidget {
  const HubView({
    super.key,
    required this.progress,
    required this.items,
    required this.onOpen,
    required this.stars,
    this.footer,
  });
  final Progress progress;
  final List<Upgrade> items;
  final ValueChanged<Facility> onOpen;
  final int stars;
  final Widget? footer;

  static const sheet = 'hub', parts = 'hub_parts', aspect = 1030 / 1514;
  static const sheets = {sheet, parts};

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final room = box.maxHeight - (footer == null ? 0 : 92);
      final width = math.min(
        box.maxWidth,
        math.max(room, math.min(480, box.maxWidth / aspect)) * aspect,
      );
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Center(
                child: SizedBox(
                  width: width,
                  height: width / aspect,
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.2,
                    child: _scene(width),
                  ),
                ),
              ),
              ?footer,
            ],
          ),
        ),
      );
    },
  );

  Widget _scene(double width) {
    final height = width / aspect;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _ScenePainter({
              for (final f in Facility.values) f: f.tier(progress, items),
            }),
          ),
        ),
        for (final f in Facility.values) ...[
          Positioned(
            left: f.spot.dx * width - width * .19,
            top: f.spot.dy * height - width * .27,
            width: width * .38,
            height: width * .38,
            child: ExcludeSemantics(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onOpen(f),
              ),
            ),
          ),
          Positioned(
            left: f.spot.dx * width - width * .24,
            top: f.spot.dy * height + width * .095,
            width: width * .48,
            child: Center(child: _plate(f)),
          ),
        ],
        Positioned(
          top: height * .015,
          left: 0,
          right: 0,
          child: Center(
            child: SteelPlate(
              radius: 12,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Chương ${progress.chapter}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(width: 10),
                    const Icon(
                      Icons.star_rounded,
                      color: GcColors.energy,
                      size: 18,
                    ),
                    Text(' $stars / 15', style: gcNumbers),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _plate(Facility f) {
    final ready = f.ready(progress, items);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        SteelTap(
          onTap: () => onOpen(f),
          radius: 12,
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  f.label,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  f.subtitle,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: GcColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (ready > 0)
          Positioned(right: -5, top: -11, child: CountBadge(ready)),
      ],
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.tiers) : super(repaint: ZArt.current);
  final Map<Facility, int> tiers;

  @override
  void paint(Canvas canvas, Size size) {
    final art = ZArt.current.value;
    final scene = art?.picture(HubView.sheet);
    if (scene == null) {
      _plain(canvas, size);
      return;
    }
    canvas.drawImageRect(
      scene,
      Offset.zero & Size(scene.width.toDouble(), scene.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
    for (final e in tiers.entries) {
      // Khung của mỗi hình phủ cả tranh nền nên vẽ cùng tâm là khớp.
      if (e.value > 1) {
        art!.draw(
          canvas,
          'hub_${e.key.name}${e.value}',
          size.center(Offset.zero),
          size.width,
        );
      }
    }
    // Hai mép tan vào nền tối của màn.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          const [
            GcColors.background,
            Color(0x00141a22),
            Color(0x00141a22),
            GcColors.background,
          ],
          const [0, .05, .95, 1],
        ),
    );
  }

  void _plain(Canvas canvas, Size size) {
    final core = Offset(size.width / 2, size.height * .56);
    for (final f in tiers.keys) {
      final c = Offset(f.spot.dx * size.width, f.spot.dy * size.height);
      canvas.drawLine(
        core,
        c,
        Paint()
          ..strokeWidth = 4
          ..color = GcColors.core.withValues(alpha: .5),
      );
      canvas.drawCircle(
        c - Offset(0, size.width * .06),
        size.width * .11,
        Paint()..color = f.color.withValues(alpha: .6),
      );
    }
    canvas.drawCircle(core, size.width * .07, Paint()..color = GcColors.core);
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.tiers.entries.any((e) => tiers[e.key] != e.value);
}
