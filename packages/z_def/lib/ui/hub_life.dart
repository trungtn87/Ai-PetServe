import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../core/command.dart' show TowerPaint;
import '../core/config.dart';
import '../core/progress.dart' show Apex;
import 'art.dart';
import 'board_painter.dart' show drawTower;

/// Tháp đứng gác trên tường của Căn cứ.
typedef Guard = ({TowerType type, int tier, Apex? apex, TowerPaint? coating});

/// Đèn, khói, tia hàn, dòng năng lượng, robot chở linh kiện và tháp gác, vẽ
/// đè lên tranh nền [sheet] của Căn cứ. Chạy 30 hình mỗi giây, dừng hẳn khi
/// có màn khác che hoặc khi ứng dụng ra nền.
class HubLife extends StatefulWidget {
  const HubLife({
    super.key,
    required this.sheet,
    required this.guards,
    this.still = false,
  });
  final String sheet;
  final List<Guard> guards;

  /// Giảm rung và nhấp nháy: vẽ một hình đứng yên.
  final bool still;

  /// Test chụp ảnh và test chờ màn yên thì tắt chuyển động.
  static bool frozen = false;

  static const life = 'hub_life';
  static const beat = Duration(milliseconds: 33);

  @override
  State<HubLife> createState() => HubLifeState();
}

class HubLifeState extends State<HubLife> {
  /// Số giây Căn cứ đã sống. Hình đứng yên lấy giây thứ hai.
  final clock = ValueNotifier<double>(2);
  late final AppLifecycleListener _app;
  Timer? _timer;
  bool _shown = true;

  bool get running => _timer != null;

  @override
  void initState() {
    super.initState();
    _app = AppLifecycleListener(
      onStateChange: (state) {
        _shown = state == AppLifecycleState.resumed;
        _sync();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(HubLife oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final go =
        _shown &&
        !widget.still &&
        !HubLife.frozen &&
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    if (!go) {
      _timer?.cancel();
      _timer = null;
      if (widget.still) clock.value = 2;
      return;
    }
    _timer ??= Timer.periodic(
      HubLife.beat,
      (_) => clock.value += HubLife.beat.inMilliseconds / 1000,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _app.dispose();
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: LifePainter(clock, widget.sheet, widget.guards),
        ),
      ),
    ),
  );
}

/// Đường đi khứ hồi của một robot: đi thì chở hàng, về tay không.
class Errand {
  const Errand(this.stops, this.late);
  final List<Offset> stops;

  /// Lệch giờ để các robot không đi cùng nhịp.
  final double late;
  static const speed = 62.0, rest = 1.5;

  double get length {
    var sum = 0.0;
    for (var i = 1; i < stops.length; i++) {
      sum += (stops[i] - stops[i - 1]).distance;
    }
    return sum;
  }

  /// Chỗ đứng, hướng đi và có đang chở hàng không ở giây [t].
  ({Offset at, Offset heading, bool loaded, bool moving}) spot(double t) {
    final leg = length / speed, lap = 2 * (leg + rest);
    var now = (t + late) % lap;
    final back = now >= leg + rest;
    if (back) now -= leg + rest;
    final path = back ? stops.reversed.toList() : stops;
    var left = math.min(now, leg) * speed;
    for (var i = 1; i < path.length; i++) {
      final step = path[i] - path[i - 1];
      if (left <= step.distance || i == path.length - 1) {
        return (
          at: path[i - 1] + step * math.min(1, left / step.distance),
          heading: step / step.distance,
          loaded: !back,
          moving: now < leg,
        );
      }
      left -= step.distance;
    }
    throw StateError('Đường đi cần ít nhất hai điểm');
  }
}

/// Mọi tọa độ tính trên tranh nền rộng 1000, cao 1500.
class LifePainter extends CustomPainter {
  LifePainter(this.clock, this.sheet, this.guards)
    : super(repaint: Listenable.merge([clock, ZArt.current]));
  final ValueNotifier<double> clock;
  final String sheet;
  final List<Guard> guards;

  static const _amber = Color(0xffffb03a),
      _cyan = Color(0xff3df0dc),
      _red = Color(0xffff4a30),
      _violet = Color(0xffc070ff);

  static const _lamps = [
    Offset(71, 130),
    Offset(932, 130),
    Offset(48, 331),
    Offset(951, 331),
    Offset(28, 750),
    Offset(972, 750),
    Offset(43, 1280),
    Offset(955, 1280),
    Offset(345, 1300),
    Offset(640, 1300),
  ];
  static const _core = Offset(505, 690);

  /// Ống dẫn từ lõi Z tới năm nhà.
  static const _pipes = [
    (Offset(505, 610), Offset(505, 395)),
    (Offset(600, 645), Offset(705, 588)),
    (Offset(590, 780), Offset(712, 902)),
    (Offset(425, 780), Offset(315, 890)),
    (Offset(410, 645), Offset(302, 590)),
  ];

  static const errands = [
    Errand([Offset(415, 1015), Offset(500, 965), Offset(505, 875)], 0),
    Errand([Offset(495, 1300), Offset(495, 1170), Offset(588, 1105)], 3.2),
    Errand([Offset(748, 335), Offset(672, 415), Offset(642, 540)], 7.1),
  ];

  /// Bốn ụ tường cho tháp gác, từ trong ra ngoài.
  static const posts = [
    Offset(190, 1330),
    Offset(797, 1330),
    Offset(52, 1330),
    Offset(940, 1330),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final art = ZArt.current.value;
    final scene = art?.picture(sheet);
    if (art == null || scene == null) return;
    final t = clock.value;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(size.width / 1000);
    _gear(canvas, scene, t);
    _smoke(canvas, art, const Offset(115, 806), t, 0);
    _smoke(canvas, art, const Offset(166, 832), t, 1.3);
    _energy(canvas, art, t);
    for (final (i, at) in _lamps.indexed) {
      _glow(canvas, art, at, 62, _amber, .34 + .2 * math.sin(t * 1.7 + i * 2));
    }
    for (final (i, at) in const [
      Offset(257, 353),
      Offset(213, 381),
      Offset(625, 50),
    ].indexed) {
      final on = math.max(0, math.sin(t * 2.4 + i * 1.9));
      _glow(canvas, art, at, 54, _red, .85 * on * on * on);
    }
    _glow(
      canvas,
      art,
      const Offset(505, 190),
      190,
      _cyan,
      .13 + .08 * math.sin(t * 1.3),
    );
    for (final (i, at) in const [
      Offset(693, 965),
      Offset(934, 920),
      Offset(884, 1040),
    ].indexed) {
      _glow(canvas, art, at, 78, _violet, .25 + .2 * math.sin(t * 1.5 + i * 2));
    }
    _sparks(canvas, art, t);
    _arcs(canvas, art, t);
    for (final (i, g) in guards.take(posts.length).indexed) {
      drawTower(
        canvas,
        posts[i],
        112,
        g.type,
        coating: g.coating,
        tier: g.tier,
        apex: g.apex,
        // Nhìn quanh chậm rãi, mỗi tháp một nhịp.
        lean: .1 * math.sin(t * .7 + i * 1.8),
      );
    }
    final walkers = [for (final e in errands) e.spot(t)]
      ..sort((a, b) => a.at.dy.compareTo(b.at.dy));
    for (final w in walkers) {
      _robot(canvas, art, w.at, w.heading, w.loaded, w.moving ? t : 0);
    }
    canvas.restore();
  }

  void _glow(
    Canvas canvas,
    ZArt art,
    Offset at,
    double radius,
    Color color,
    double alpha, {
    BlendMode mode = BlendMode.plus,
  }) {
    if (alpha <= .01) return;
    canvas.drawImageRect(
      art.glow,
      const Rect.fromLTWH(0, 0, 64, 64),
      Rect.fromCircle(center: at, radius: radius),
      Paint()
        ..blendMode = mode
        ..colorFilter = ColorFilter.mode(
          color.withValues(alpha: math.min(1, alpha)),
          BlendMode.modulate,
        ),
    );
  }

  /// Bánh răng trên tường Xưởng máy, lấy đúng mảnh tranh nền rồi quay.
  void _gear(Canvas canvas, ui.Image scene, double t) {
    const at = Offset(131, 1026), r = 43.0;
    final k = scene.width / 1000;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(t * .8)
      ..clipPath(
        Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: r)),
      )
      ..drawImageRect(
        scene,
        Rect.fromCircle(center: at * k, radius: r * k),
        Rect.fromCircle(center: Offset.zero, radius: r),
        Paint()..filterQuality = FilterQuality.medium,
      )
      ..restore();
  }

  void _smoke(Canvas canvas, ZArt art, Offset from, double t, double late) {
    const count = 6, life = 4.0;
    for (var i = 0; i < count; i++) {
      final age = ((t + late) / life + i / count) % 1;
      final at =
          from +
          Offset(
            30 * age + 120 * age * age + 6 * math.sin(age * 6 + i * 2.1),
            -12 - 78 * age,
          );
      final fade = math.min(age * 6, 1) * (1 - age) * .85;
      final r = 17 + 44 * age;
      const grey = Color(0xffb9c6d6);
      _glow(canvas, art, at, r, grey, fade, mode: BlendMode.srcOver);
      _glow(
        canvas,
        art,
        at + Offset(r * .45, r * .22),
        r * .75,
        grey,
        fade * .8,
        mode: BlendMode.srcOver,
      );
    }
  }

  /// Nhịp sáng chạy từ lõi Z theo ống tới từng nhà.
  void _energy(Canvas canvas, ZArt art, double t) {
    _glow(canvas, art, _core, 175, _cyan, .2 + .12 * math.sin(t * 2));
    for (final (i, (from, to)) in _pipes.indexed) {
      final run = (t / 2.8 + i * .37) % 1 * 1.7;
      if (run > 1) continue;
      final fade = math.min(1, math.min(run, 1 - run) * 6);
      for (var k = 0; k < 4; k++) {
        final at = Offset.lerp(from, to, math.max(0, run - k * .07))!;
        _glow(
          canvas,
          art,
          at,
          34 - k * 5,
          k == 0 ? const Color(0xffd8fffa) : _cyan,
          fade * (.8 - k * .18),
        );
      }
    }
  }

  /// Cánh tay máy trong xưởng hàn từng đợt ngắn.
  void _sparks(Canvas canvas, ZArt art, double t) {
    const at = Offset(247, 1036);
    final beat = t % 4.4;
    if (beat > 1.3) return;
    final flicker = .55 + .45 * math.sin(t * 57) * math.sin(t * 31);
    _glow(canvas, art, at, 66, const Color(0xffa8dcff), flicker);
    _glow(canvas, art, at, 20, Colors.white, flicker);
    for (var k = 0; k < 2; k++) {
      final burst = (beat / .34 + k * .5) % 1;
      art.sprite(
        canvas,
        'fx_spark_${(burst * 8).floor().clamp(0, 7)}',
        at,
        118,
        turn: ((t / .34).floor() + k) * 1.9,
        plus: true,
      );
    }
  }

  /// Tia điện nhảy giữa quả cầu và hai cột của Trạm năng lượng.
  void _arcs(Canvas canvas, ZArt art, double t) {
    for (final (i, (from, to)) in const [
      (Offset(722, 450), Offset(792, 418)),
      (Offset(868, 418), Offset(935, 456)),
    ].indexed) {
      if ((t * .9 + i * .5) % 1 > .45) continue;
      final span = to - from;
      art.sprite(
        canvas,
        'fx_arc_${((t * 14).floor() + i * 3) % 8}',
        from + span / 2,
        span.distance * 1.25,
        turn: span.direction,
        plus: true,
        tint: const Color(0xffffe27a),
      );
      _glow(canvas, art, i == 0 ? from : to, 46, _amber, .6);
    }
  }

  void _robot(
    Canvas canvas,
    ZArt art,
    Offset at,
    Offset heading,
    bool loaded,
    double t,
  ) {
    // Ở xa thì nhỏ hơn một chút, đúng phối cảnh của tranh nền.
    final wide = 128 * (.78 + .3 * at.dy / 1500);
    final view = heading.dx.abs() > heading.dy.abs() * .75
        ? 'side'
        : heading.dy > 0
        ? 'down'
        : 'up';
    // Tranh ngang quay sang trái, tranh sau lưng quay sang phải.
    final flip = view == 'side' ? heading.dx > 0 : heading.dx < -.05;
    canvas.drawOval(
      Rect.fromCenter(
        center: at + Offset(0, wide * .2),
        width: wide * .78,
        height: wide * .3,
      ),
      Paint()..color = const Color(0x66000812),
    );
    canvas
      ..save()
      ..translate(at.dx, at.dy + 1.6 * math.sin(t * 15))
      ..scale(flip ? -1 : 1, 1);
    art.draw(canvas, 'bot_${view}_${loaded ? 1 : 0}', Offset.zero, wide);
    canvas.restore();
  }

  @override
  bool shouldRepaint(LifePainter old) =>
      old.clock != clock ||
      old.sheet != sheet ||
      !listEquals(old.guards, guards);
}
