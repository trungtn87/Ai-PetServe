import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'art.dart';
import 'palette.dart';

/// Khoảnh khắc nâng cấp: mỗi lần [beat] tăng thì [child] nảy lên, kèm vòng
/// sáng và tia lửa. [big] là lúc tháp đổi hình, có thêm luồng sáng.
class Punch extends StatefulWidget {
  const Punch({
    super.key,
    required this.beat,
    required this.child,
    this.color = GcColors.energy,
    this.big = false,
    this.still = false,
    this.sparks = true,
  });
  final int beat;
  final Widget child;
  final Color color;
  final bool big, sparks;

  /// Giảm rung và nhấp nháy: không nảy, không sáng.
  final bool still;

  @override
  State<Punch> createState() => _PunchState();
}

class _PunchState extends State<Punch> with SingleTickerProviderStateMixin {
  late final _run = AnimationController(vsync: this, value: 1);

  @override
  void didUpdateWidget(Punch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.beat <= oldWidget.beat || widget.still) return;
    _run
      ..duration = Duration(milliseconds: widget.big ? 1000 : 560)
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  /// Nén xuống, bật lên rồi rung tắt dần về đúng cỡ.
  static double scale(double t, {bool big = false}) {
    if (t <= 0 || t >= 1) return 1;
    return 1 +
        (big ? .26 : .17) * math.sin(t * math.pi * 3) * math.pow(1 - t, 1.6);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _run,
    child: widget.child,
    builder: (_, child) => CustomPaint(
      painter: widget.sparks && _run.isAnimating && widget.big
          ? _RayPainter(_run.value, widget.color)
          : null,
      foregroundPainter: widget.sparks && _run.isAnimating
          ? _BurstPainter(_run.value, widget.color, widget.big)
          : null,
      child: Transform.scale(
        scale: scale(_run.value, big: widget.big),
        alignment: const Alignment(0, .5),
        child: child,
      ),
    ),
  );
}

/// Luồng sáng xoay sau lưng tháp khi đổi hình.
class _RayPainter extends CustomPainter {
  _RayPainter(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.shortestSide * .85;
    final fade = math.min(1, t * 6) * (1 - t);
    final ink = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: .75 * fade),
          color.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    for (var i = 0; i < 10; i++) {
      final a = i * math.pi / 5 + t * .9;
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy)
          ..lineTo(c.dx + r * math.cos(a - .13), c.dy + r * math.sin(a - .13))
          ..lineTo(c.dx + r * math.cos(a + .13), c.dy + r * math.sin(a + .13))
          ..close(),
        ink,
      );
    }
  }

  @override
  bool shouldRepaint(_RayPainter old) => old.t != t || old.color != color;
}

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.t, this.color, this.big);
  final double t;
  final Color color;
  final bool big;

  @override
  void paint(Canvas canvas, Size size) {
    final art = ZArt.current.value;
    if (art == null) return;
    final c = size.center(Offset.zero), w = size.shortestSide;
    final out = 1 - math.pow(1 - t, 3).toDouble();
    art.sprite(
      canvas,
      'fx_ring',
      c,
      w * (.45 + (big ? 1.15 : .8) * out),
      alpha: .9 * (1 - t),
      plus: true,
      tint: color,
    );
    for (var k = 0; k < (big ? 3 : 1); k++) {
      final now = t * 1.5 - k * .22;
      if (now < 0 || now >= 1) continue;
      art.sprite(
        canvas,
        'fx_spark_${(now * 8).floor()}',
        c + Offset((k - 1) * w * (big ? .22 : 0), k.isEven ? 0 : -w * .16),
        w * (big ? 1.05 : .95),
        turn: k * 1.4,
        plus: true,
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.t != t;
}

/// Số chạy tới giá trị mới thay vì nhảy. [still] thì đổi ngay.
class RollingNumber extends StatelessWidget {
  const RollingNumber(
    this.value,
    this.text, {
    super.key,
    this.still = false,
    this.style,
  });
  final double value;
  final String Function(double now) text;
  final bool still;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value),
    duration: still ? Duration.zero : const Duration(milliseconds: 450),
    curve: Curves.easeOutCubic,
    builder: (_, now, _) => Text(text(now), style: style),
  );
}
