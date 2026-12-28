import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// Tấm thép nổi có viền sáng, dùng cho thanh trên, thẻ và nút trong trận.
class SteelPlate extends StatelessWidget {
  const SteelPlate({
    super.key,
    required this.child,
    this.colors = const [GcColors.steelTop, GcColors.steelBottom],
    this.radius = 18,
    this.padding = EdgeInsets.zero,
    this.outline,
    this.shade = 0,
  });
  final Widget child;
  final List<Color> colors;
  final double radius;
  final EdgeInsets padding;

  /// Viền sáng quanh thẻ đang chọn.
  final Color? outline;

  /// Phần bên phải còn tối, tính từ 0 tới 1, để báo thời gian hồi.
  final double shade;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _PlatePainter(colors, radius, outline, shade),
    child: Padding(
      padding: padding + const EdgeInsets.only(bottom: _PlatePainter.depth),
      child: child,
    ),
  );
}

class _PlatePainter extends CustomPainter {
  _PlatePainter(this.colors, this.radius, this.outline, this.shade);
  static const depth = 3.0;
  final List<Color> colors;
  final double radius, shade;
  final Color? outline;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 2 || size.height <= depth) return;
    final face = Offset.zero & Size(size.width, size.height - depth);
    final round = Radius.circular(radius);
    final body = RRect.fromRectAndRadius(face, round);
    canvas.drawRRect(
      body.shift(const Offset(0, depth)),
      Paint()
        ..color = colors.first == GcColors.amberTop
            ? const Color(0xffa35f24)
            : GcColors.edge,
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ).createShader(face),
    );
    if (shade > 0) {
      canvas.save();
      canvas.clipRRect(body);
      canvas.drawRect(
        Rect.fromLTWH(
          face.width * (1 - shade),
          0,
          face.width * shade,
          face.height,
        ),
        Paint()..color = const Color(0x8a000000),
      );
      canvas.restore();
    }
    final bright = colors.first == GcColors.amberTop;
    final edge =
        outline ?? (bright ? const Color(0xffffe2a2) : GcColors.panelBorder);
    final stroke = outline == null ? 1.0 : 1.75;
    canvas.drawRRect(
      body.deflate(stroke / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = edge,
    );
  }

  @override
  bool shouldRepaint(_PlatePainter old) =>
      old.colors != colors ||
      old.radius != radius ||
      old.outline != outline ||
      old.shade != shade;
}
