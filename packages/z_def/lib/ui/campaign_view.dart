import 'package:material_ui/material_ui.dart';

import '../core/game.dart' show MissionKind;
import '../core/config.dart' show chapterOf;
import '../core/bosses.dart';
import '../core/progress.dart';
import 'art.dart';
import 'boss_look.dart';
import 'palette.dart';
import 'pieces.dart';
import 'steel.dart';
import 'zones.dart';

/// [extra] là số đợt thêm nhiều nhất đã qua ở bài.
typedef Stage = ({int level, int stars, bool open, BossKind? boss, int extra});

/// Đường đi năm bài của một chương trên nền khu, trùm đứng ở cuối.
class CampaignMap extends StatelessWidget {
  const CampaignMap({
    super.key,
    required this.zone,
    required this.stages,
    this.missions = const {},
    required this.current,
    required this.picked,
    required this.onPick,
  });
  final Zone zone;
  final List<Stage> stages;
  final Map<int, MissionKind> missions;
  final int? current;
  final int picked;
  final ValueChanged<int> onPick;

  static const spots = [
    Offset(.24, .86),
    Offset(.74, .72),
    Offset(.28, .55),
    Offset(.74, .39),
    Offset(.42, .19),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth, height = width * 1.12;
      return SizedBox(
        height: height,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.2,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _RoadPainter(
                    zone,
                    stages.where((s) => s.open).length,
                  ),
                ),
              ),
              for (final (i, s) in stages.indexed) _node(i, s, width, height),
            ],
          ),
        ),
      );
    },
  );

  Widget _node(int i, Stage s, double width, double height) {
    final size = s.boss != null ? 92.0 : 62.0;
    final at = Offset(spots[i].dx * width, spots[i].dy * height);
    final now = s.level == current;
    return Positioned(
      left: at.dx - 60,
      width: 120,
      top: at.dy - size / 2,
      child: Column(
        children: [
          SizedBox.square(
            dimension: size,
            child: Semantics(
              button: true,
              selected: s.level == picked,
              label:
                  'Bài ${i + 1}${s.open ? '' : ', chưa mở'}${s.extra > 0 ? ', ${s.extra} đợt thêm' : ''}',
              child: GestureDetector(
                key: ValueKey('stage-${s.level}'),
                onTap: () => onPick(s.level),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: now ? GcColors.amber : GcColors.steel,
                    ),
                    border: Border.all(
                      width: s.level == picked ? 4 : 3,
                      color: s.level == picked ? GcColors.core : GcColors.edge,
                    ),
                    boxShadow: [
                      const BoxShadow(
                        color: Color(0xff080b10),
                        offset: Offset(0, 4),
                      ),
                      if (now)
                        const BoxShadow(
                          color: Color(0x99ffb51f),
                          blurRadius: 18,
                          spreadRadius: 3,
                        ),
                    ],
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      if (s.boss != null)
                        Opacity(
                          opacity: s.open ? 1 : .75,
                          child: OverflowBox(
                            maxWidth: 132,
                            maxHeight: 132,
                            child:
                                s.boss == BossKind.queen &&
                                    !s.boss!.isMad(chapterOf(s.level))
                                ? const ArtIcon('queen_face', size: 132)
                                : BossPortrait(
                                    s.boss!,
                                    mad: s.boss!.isMad(chapterOf(s.level)),
                                    size: 122,
                                  ),
                          ),
                        )
                      else if (s.open)
                        ExcludeSemantics(
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 25,
                              fontWeight: FontWeight.w800,
                              color: now ? GcColors.ink : GcColors.text,
                              shadows: now ? null : lifted,
                            ),
                          ),
                        ),
                      if (s.level == picked)
                        const Positioned(
                          top: -24,
                          child: IgnorePointer(
                            child: Icon(
                              Icons.arrow_drop_down_rounded,
                              size: 32,
                              color: GcColors.core,
                              shadows: lifted,
                            ),
                          ),
                        ),
                      if (s.extra > 0)
                        Positioned(right: -9, top: -5, child: _extra(s.extra)),
                      if (!s.open)
                        Align(
                          alignment: Alignment(0, s.boss != null ? 1.25 : 0),
                          child: const Icon(
                            Icons.lock_rounded,
                            size: 24,
                            color: GcColors.text,
                            shadows: [Shadow(blurRadius: 6)],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (s.open)
            Transform.translate(
              offset: Offset(0, s.boss != null ? 2 : -5),
              child: SteelPlate(
                radius: 9,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: StarRow(s.stars, size: 16),
              ),
            ),
          if (missions[s.level] case final kind?)
            SteelPlate(
              radius: 8,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: MissionLabel(kind, compact: true),
            ),
        ],
      ),
    );
  }
}

class MissionLabel extends StatelessWidget {
  const MissionLabel(this.kind, {super.key, this.compact = false});
  final MissionKind kind;
  final bool compact;

  @override
  Widget build(BuildContext context) => Align(
    alignment: compact ? Alignment.center : Alignment.centerLeft,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            switch (kind) {
              MissionKind.truck => Icons.local_shipping_rounded,
              MissionKind.drill => Icons.precision_manufacturing_rounded,
              MissionKind.hive => Icons.hive_rounded,
              MissionKind.thief => Icons.shield_rounded,
            },
            size: compact ? 14 : 18,
            color: GcColors.energy,
          ),
          const SizedBox(width: 4),
          Text(
            kind.label,
            style: TextStyle(
              color: GcColors.energy,
              fontSize: compact ? 12 : 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Huy hiệu đợt thêm ở góc nút bài, vàng khi đã qua đủ năm.
Widget _extra(int n) => ExcludeSemantics(
  child: Container(
    width: 27,
    height: 27,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: n == Extra.most ? GcColors.energy : GcColors.pulse,
      border: Border.all(width: 2.5, color: GcColors.edge),
    ),
    child: Text(
      '+$n',
      style: const TextStyle(
        fontSize: 12,
        height: 1,
        fontWeight: FontWeight.w800,
        color: GcColors.ink,
      ),
    ),
  ),
);

class _RoadPainter extends CustomPainter {
  _RoadPainter(this.zone, this.open) : super(repaint: ZArt.current);
  final Zone zone;
  final int open;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final floor = ZArt.current.value?.picture(zone.board);
    if (floor == null) {
      canvas.drawRect(Offset.zero & size, Paint()..color = GcColors.deck);
    } else {
      final w = floor.width.toDouble();
      // Lấy phần giữa của sàn, bỏ cổng và chân tường.
      final h = w * size.height / size.width;
      canvas.drawImageRect(
        floor,
        Rect.fromLTWH(0, (floor.height - h) * .45, w, h),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0x800d1218),
    );
    final at = [
      for (final s in CampaignMap.spots)
        Offset(s.dx * size.width, s.dy * size.height),
    ];
    Path road(int stages) {
      final path = Path()..moveTo(at.first.dx, size.height);
      path.lineTo(at.first.dx, at.first.dy);
      for (var i = 1; i < stages; i++) {
        final a = at[i - 1], b = at[i], bend = size.height * .09;
        path.cubicTo(a.dx, a.dy - bend, b.dx, b.dy + bend, b.dx, b.dy);
      }
      return path;
    }

    final whole = road(at.length);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final (width, color) in const [
      (32.0, Color(0xff0b1016)),
      (25.0, Color(0xff39434f)),
      (19.0, Color(0xff2a333e)),
    ]) {
      canvas.drawPath(
        whole,
        line
          ..strokeWidth = width
          ..color = color,
      );
    }
    line.strokeWidth = 6;
    for (final (path, color) in [
      (whole, GcColors.panelBorder),
      (road(open), GcColors.core),
    ]) {
      line.color = color;
      for (final m in path.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 24) {
          canvas.drawPath(m.extractPath(d, d + 12), line);
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RoadPainter old) => old.zone != zone || old.open != open;
}
