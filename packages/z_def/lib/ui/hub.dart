import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/config.dart' hide Element;
import '../core/evolution.dart';
import '../core/progress.dart';
import 'art.dart';
import 'hub_life.dart';
import 'palette.dart';
import 'pieces.dart';
import 'zones.dart' show towerTier;

/// Năm công trình của căn cứ. [spot] là tâm bệ trên tranh nền, tính theo phần
/// của bề rộng và chiều cao tranh.
enum Facility {
  tree(
    'Cây tiến hóa',
    'Tháp và module',
    Icons.account_tree_outlined,
    GcColors.pulse,
    Offset(.5, .221),
  ),
  command(
    'Đài chỉ huy',
    'Kỹ năng',
    Icons.cell_tower,
    GcColors.cannon,
    Offset(.20, .395),
  ),
  power(
    'Trạm năng lượng',
    'Hồi chiêu',
    Icons.bolt,
    GcColors.energy,
    Offset(.80, .395),
  ),
  mechanics(
    'Xưởng máy',
    'Tường và bệ tháp',
    Icons.factory_outlined,
    GcColors.core,
    Offset(.20, .727),
  ),
  data(
    'Sổ quan sát',
    'Nghiên cứu quái',
    Icons.menu_book_outlined,
    GcColors.mutation,
    Offset(.80, .727),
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

  /// Ba bậc công trình, biểu diễn bằng vạch màu trên bệ.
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

/// Căn cứ dùng tranh nền hoặc lưới gọn. Chạm công trình hoặc tên để vào.
class HubView extends StatelessWidget {
  const HubView({
    super.key,
    required this.progress,
    required this.items,
    required this.onOpen,
    required this.stars,
    this.footer,
    this.command,
  });
  final Progress progress;
  final List<Upgrade> items;
  final ValueChanged<Facility> onOpen;
  final int stars;
  final Widget? footer, command;

  static const sheet = 'hub', parts = 'hub_parts', aspect = 2 / 3;
  static const sheets = {sheet, parts, HubLife.life};

  /// Bốn tháp cấp cao nhất đứng gác tường.
  static List<Guard> guards(Progress p) {
    final own = [
      for (final t in TowerType.values)
        if (p.owns(t)) t,
    ];
    final order = {for (final (i, t) in own.indexed) t: i};
    own.sort((a, b) {
      final by = p.level(b).compareTo(p.level(a));
      return by != 0 ? by : order[a]!.compareTo(order[b]!);
    });
    return [
      for (final t in own.take(LifePainter.posts.length))
        (
          type: t,
          tier: towerTier(p.level(t)),
          apex: p.apex[t],
          coating: p.command.paint(t),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scaled = MediaQuery.textScalerOf(context).scale(14) > 16;
      final available = box.maxHeight - (footer == null ? 0 : 92) - 47;
      final compact = available < box.maxWidth * (scaled ? 1.34 : 1.17);
      final width = math.min(box.maxWidth, math.max(0.0, available) * aspect);
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: SizedBox(
                  height: 47,
                  child: Row(
                    children: [
                      if (command != null) Flexible(child: command!),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Row(
                            children: [
                              Text(
                                'Chương ${progress.chapter}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 16),
                              const Icon(
                                Icons.star_rounded,
                                size: 18,
                                color: GcColors.energy,
                              ),
                              Text(
                                ' $stars / 15',
                                style: gcNumbers.copyWith(
                                  color: GcColors.energy,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (compact)
                _compact(available)
              else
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

  Widget _compact(double available) {
    final height = ((available - 26) / 3).clamp(64.0, 104.0);
    Widget facility(Facility f) {
      final count = f.ready(progress, items);
      final main = f == Facility.tree;
      return SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            SteelTap(
              onTap: () => onOpen(f),
              colors: main ? GcColors.selected : GcColors.steel,
              outline: main ? GcColors.core : null,
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: ArtIcon(
                      'hub_${f.name}3',
                      size: main ? 54 : 36,
                      zoom: 1.04,
                      plain: f.color,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              f.label,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: main ? 17 : 14,
                                color: main ? GcColors.core : GcColors.text,
                              ),
                            ),
                          ),
                        ),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              f.subtitle,
                              style: const TextStyle(
                                fontSize: 12,
                                color: GcColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (count > 0)
              Positioned(
                right: -3,
                top: -6,
                child: IgnorePointer(child: CountBadge(count)),
              ),
          ],
        ),
      );
    }

    return Padding(
      key: const Key('compact-hub'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Column(
        children: [
          facility(Facility.tree),
          for (final (left, right) in const [
            (Facility.command, Facility.power),
            (Facility.mechanics, Facility.data),
          ]) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: facility(left)),
                const SizedBox(width: 8),
                Expanded(child: facility(right)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _scene(double width) {
    final height = width / aspect;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _ScenePainter({
                for (final f in Facility.values) f: f.tier(progress, items),
              }),
            ),
          ),
        ),
        Positioned.fill(
          child: HubLife(
            sheet: sheet,
            guards: guards(progress),
            still: progress.reduced,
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
            left: f.spot.dx * width - width * .2,
            top: f.spot.dy * height + width * .06,
            width: width * .4,
            child: Center(child: _plate(f)),
          ),
        ],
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
          radius: 11,
          colors: const [Color(0xf5102439), Color(0xf5071424)],
          outline: f == Facility.tree ? GcColors.core : const Color(0xff607d98),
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
                    fontSize: 14,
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
          Positioned(
            right: -5,
            top: -11,
            child: IgnorePointer(child: CountBadge(ready)),
          ),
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
    // Phù hiệu ngay trên bệ, không che công trình hay đổi vị trí chạm.
    for (final MapEntry(key: f, value: tier) in tiers.entries) {
      final cx = size.width * f.spot.dx;
      final y = size.height * f.spot.dy + size.width * .035;
      final pen = Paint()..strokeCap = StrokeCap.round;
      for (var i = 0; i < tier; i++) {
        final x = cx + (i - (tier - 1) / 2) * 9;
        final a = Offset(x - 2, y + 2), b = Offset(x + 2, y - 2);
        canvas.drawLine(
          a,
          b,
          pen
            ..color = GcColors.edge
            ..strokeWidth = 6,
        );
        canvas.drawLine(
          a,
          b,
          pen
            ..color = f.color
            ..strokeWidth = 3,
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
