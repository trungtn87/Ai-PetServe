import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/bosses.dart';

/// Một vết nứt: chỗ bắt đầu, hướng chạy, dài và rộng. Đơn vị là bề rộng khung
/// tranh, gốc ở giữa khung, góc tính bằng độ, 90 là chạy xuống.
typedef _Seam = (double x, double y, double way, double long, double wide);

/// Vết nứt phủ lên thân trùm, thêm một lớp sau mỗi hồi. Dựng bằng đường nét
/// nên trùm to mấy cũng sắc, không tốn thêm tranh.
abstract final class BossCracks {
  static const _seams = <String, (List<_Seam>, List<_Seam>)>{
    'queen': (
      [(-.12, -.37, 62, .20, .020), (.22, -.24, 150, .17, .018)],
      [
        (.06, -.40, 95, .22, .022),
        (-.22, -.20, 25, .16, .018),
        (.27, .02, 70, .15, .016),
        (-.30, .04, 105, .15, .016),
      ],
    ),
    'eye': (
      [(-.20, -.07, 15, .17, .018), (.17, .19, 225, .13, .016)],
      [
        (.20, -.10, 165, .18, .020),
        (-.17, .18, 320, .14, .018),
        (.01, -.10, 80, .08, .016),
        (.02, .24, 280, .09, .016),
      ],
    ),
    'giant': (
      [(.30, -.10, 115, .19, .020), (-.36, .10, 50, .16, .018)],
      [
        (.05, -.19, 75, .11, .018),
        (-.18, -.10, 110, .17, .020),
        (.20, .12, 95, .15, .018),
        (.36, .10, 120, .13, .016),
        (-.10, .20, 60, .11, .016),
      ],
    ),
    'hound': (
      [(-.26, .14, 85, .16, .018), (.24, -.04, 100, .16, .018)],
      [
        (.02, -.10, 80, .13, .018),
        (-.16, -.06, 120, .17, .020),
        (.25, .12, 75, .15, .018),
        (.10, .16, 110, .11, .016),
      ],
    ),
    'mad': (
      [(-.21, .10, 55, .18, .020), (.21, .13, 125, .16, .018)],
      [
        (.03, .06, 85, .15, .020),
        (-.29, .04, 80, .20, .020),
        (.30, .04, 100, .20, .020),
        (.13, -.06, 60, .12, .016),
        (-.12, -.05, 125, .11, .016),
      ],
    ),
  };

  static final _paths = <(String, int), (Path, Path)>{};

  /// Lòng khe và viền tối của [level], 1 hoặc 2.
  static (Path, Path) _of(String name, int level) =>
      _paths[(name, level)] ??= () {
        final (first, second) = _seams[name]!;
        final fill = Path(), edge = Path();
        final random = math.Random(name.length * 7 + 3);
        void run(_Seam s, int depth) {
          final (x, y, way, long, wide) = s;
          final spine = [Offset(x, y)];
          final a = way * math.pi / 180;
          var side = random.nextBool() ? 1 : -1, gone = 0.0;
          while (gone < long) {
            final step = .022 + random.nextDouble() * .022;
            final turn = a + side * (.35 + random.nextDouble() * .5);
            spine.add(spine.last + Offset.fromDirection(turn, step));
            side = -side;
            gone += step;
          }
          for (final (path, more) in [(edge, .010), (fill, 0.0)]) {
            final left = <Offset>[], right = <Offset>[];
            for (final (i, p) in spine.indexed) {
              final u = i / (spine.length - 1);
              final next = spine[math.min(i + 1, spine.length - 1)];
              final last = spine[math.max(i - 1, 0)];
              final across = Offset.fromDirection(
                (next - last).direction + math.pi / 2,
                (wide * (1 - u) * (i == 0 ? .55 : 1) + more) / 2,
              );
              left.add(p + across);
              right.add(p - across);
            }
            path.addPolygon([...left, ...right.reversed], true);
          }
          if (depth > 1) return;
          for (final (at, sign) in [(.4, 1), (.65, -1)]) {
            final p = spine[(spine.length * at).floor()];
            run((
              p.dx,
              p.dy,
              way + sign * (38 + random.nextDouble() * 24),
              long * .42,
              wide * .6,
            ), depth + 1);
          }
        }

        for (final s in [...first, if (level > 1) ...second]) {
          run(s, 0);
        }
        return (fill, edge);
      }();

  /// Gọi ngay sau khi vẽ thân, trong cùng một lớp, để vết nứt không tràn ra
  /// ngoài con trùm. [pulse] 0..1 là độ sáng của khe.
  static void paint(
    Canvas canvas,
    BossKind kind,
    Offset center,
    double width,
    int level,
    Color color, {
    bool mad = false,
    double pulse = 1,
  }) {
    if (level < 1) return;
    final (fill, edge) = _of(mad ? 'mad' : kind.name, math.min(level, 2));
    final heat = Paint()
      ..blendMode = BlendMode.srcATop
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = .034
      ..color = color.withValues(alpha: .28 * pulse);
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(width)
      ..drawPath(fill, heat)
      ..drawPath(
        edge,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..color = const Color(0xff140a12),
      )
      ..drawPath(
        fill,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..color = Color.lerp(color, Colors.white, .35 + .35 * pulse)!,
      )
      ..restore();
  }
}
