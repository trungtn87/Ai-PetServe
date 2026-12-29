import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/bosses.dart';
import '../core/pilot.dart';
import 'art.dart';
import 'boss_look.dart';
import 'palette.dart';
import 'zones.dart';

extension GiftLook on MechGift {
  Color get color => switch (this) {
    MechGift.barrel => GcColors.amberTop,
    MechGift.rate => GcColors.energy,
    MechGift.power => const Color(0xffff7a4a),
    MechGift.rocket => const Color(0xffff5a4a),
    MechGift.bolt => const Color(0xffb48cff),
    MechGift.frost => GcColors.slow,
    MechGift.pierce => const Color(0xffe8f0f8),
    MechGift.drone => const Color(0xff61f2dd),
    MechGift.heal => GcColors.pulse,
    MechGift.shield => const Color(0xff4aa8ff),
  };
  IconData get icon => switch (this) {
    MechGift.barrel => Icons.add_circle,
    MechGift.rate => Icons.fast_forward,
    MechGift.power => Icons.whatshot,
    MechGift.rocket => Icons.rocket_launch,
    MechGift.bolt => Icons.bolt,
    MechGift.frost => Icons.ac_unit,
    MechGift.pierce => Icons.arrow_upward,
    MechGift.drone => Icons.flight,
    MechGift.heal => Icons.healing,
    MechGift.shield => Icons.shield,
  };
}

extension ComboLook on MechCombo {
  Color get color => switch (this) {
    MechCombo.thunder => const Color(0xffc8a8ff),
    MechCombo.hail => const Color(0xff9fe4ff),
    MechCombo.cannon => const Color(0xffff9a5a),
    MechCombo.squad => const Color(0xff61f2dd),
    MechCombo.living => GcColors.pulse,
  };
  IconData get icon => switch (this) {
    MechCombo.thunder => Icons.thunderstorm,
    MechCombo.hail => Icons.severe_cold,
    MechCombo.cannon => Icons.flare,
    MechCombo.squad => Icons.flight_takeoff,
    MechCombo.living => Icons.health_and_safety,
  };
}

extension RigLook on Rig {
  Color get color => switch (this) {
    Rig.gun => GcColors.amberTop,
    Rig.ray => const Color(0xff61e6ff),
    Rig.mortar => const Color(0xffb4ff3a),
    Rig.fire => const Color(0xffff8a3a),
  };

  /// Tấm tranh của máy.
  String get sheet => this == Rig.gun ? 'mech' : 'rigs';

  /// Khung hình bước đi thứ [beat]; máy súng đổi hình theo [stage].
  String frame({int stage = 3, int beat = 0}) =>
      this == Rig.gun ? 'mech${stage}_$beat' : 'rig_${name}_$beat';
}

/// Mỗi tầng một khu, đi vòng qua năm khu.
Zone zoneOf(int floor) => Zone.values[(floor - 1) % Zone.values.length];

Set<String> mechSheets(int floor) => {
  for (final r in Rig.values) r.sheet,
  'hub_parts',
  'road_props',
  if (BossKind.at(floor - 1) == BossKind.queen) 'mob_larva',
  BossKind.at(floor - 1).sheet,
  zoneOf(floor).board,
  zoneOf(floor).chiefFrame,
  for (final p in Prey.values)
    if (p.type case final t?) 'mob_${t.name}',
};

/// Chữ vẽ trên bàn, dàn một lần rồi dùng lại cho mọi khung hình.
class MechLabels {
  MechLabels(this.family);
  final String? family;
  final _done = <(String, double, Color, double), TextPainter>{};

  void draw(
    Canvas canvas,
    String text,
    Offset center,
    double size, {
    Color color = Colors.white,
    double width = 400,
    String? font,
  }) {
    final t = _done[(text, size, color, width)] ??= TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: font ?? family,
          fontSize: size,
          height: 1.12,
          color: color,
          fontWeight: font == null ? FontWeight.w800 : null,
          shadows: const [
            Shadow(
              color: Color(0xcc000000),
              offset: Offset(0, 1.5),
              blurRadius: 2,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: width);
    t.paint(canvas, center - Offset(t.width / 2, t.height / 2));
  }

  void icon(Canvas canvas, IconData icon, Offset c, double size, Color color) =>
      draw(
        canvas,
        String.fromCharCode(icon.codePoint),
        c,
        size,
        color: color,
        font: icon.fontFamily,
      );

  void dispose() {
    for (final t in _done.values) {
      t.dispose();
    }
    _done.clear();
  }
}

/// Vẽ một ván Lái máy. Chỉ đọc trạng thái trận.
class MechPainter extends CustomPainter {
  MechPainter(this.run, this.labels, {required this.still, super.repaint});
  final PilotRun run;
  final MechLabels labels;

  /// Owner bật Giảm rung và nhấp nháy.
  final bool still;

  /// Cỡ một ô. Màn thấp thì thu lại để vẫn thấy quái từ xa.
  static double cellOf(Size size) =>
      math.min(size.width / pilotWidth, size.height / 15);

  ZArt? get _art => ZArt.current.value;
  static final _smooth = Paint()..filterQuality = FilterQuality.medium;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = cellOf(size);
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      // Neo theo đáy: máy luôn nằm sát ngón tay, phần dư nằm phía trên.
      ..translate(
        (size.width - cell * pilotWidth) / 2,
        size.height - cell * pilotHeight,
      );
    final hurt = run.tick - run.hurtAt;
    if (!still && hurt < 12) {
      canvas.translate(math.sin(run.tick * 1.5) * 3 * (1 - hurt / 12), 0);
    }
    _floor(canvas, size, cell);
    for (final g in run.gates) {
      _gate(canvas, g, cell);
    }
    for (final c in run.cells) {
      _powerCell(canvas, Offset(c.x, c.y) * cell, cell);
    }
    // Lửa và tia nằm dưới quái, vệt báo và đạn tím luôn nằm trên.
    if (run.rig == Rig.fire) _flame(canvas, cell);
    if (run.rig == Rig.ray) _ray(canvas, cell);
    _cannon(canvas, cell);
    _prey(canvas, cell, size);
    _badges(canvas, cell);
    for (final b in run.bombs) {
      _bomb(canvas, b, cell);
    }
    for (final s in run.shots) {
      s.rocket ? _rocket(canvas, s, cell) : _bullet(canvas, s, cell);
    }
    // Tên món nằm trên quái và đạn của mình để luôn đọc được lúc chọn cổng.
    for (final g in run.gates) {
      _gate(canvas, g, cell, text: true);
    }
    for (final h in run.hazards) {
      h.rock ? _rock(canvas, h, cell) : _hazard(canvas, h, cell);
    }
    for (final s in run.spits) {
      final p = Offset(s.x, s.y) * cell;
      _glow(canvas, p, cell * .41, const Color(0xffc04aff), .95);
      canvas
        ..drawCircle(p, cell * .16, Paint()..color = const Color(0xff7a1fd0))
        ..drawCircle(
          p - Offset(cell * .04, cell * .05),
          cell * .07,
          Paint()..color = const Color(0xfff0c8ff),
        );
    }
    _mech(canvas, cell);
    for (final s in run.sparks) {
      _spark(canvas, s, cell);
    }
    _combo(canvas, size, cell);
    if (run.bossAt == null &&
        run.tick % (sceneSeconds * pilotHz) < 2 * pilotHz) {
      labels.draw(
        canvas,
        run.scene.label,
        Offset(cell * pilotWidth / 2, cell * pilotHeight - size.height + 155),
        cell * .45,
        color: GcColors.energy,
      );
    }
    canvas.restore();
  }

  void _glow(
    Canvas canvas,
    Offset c,
    double r,
    Color color, [
    double a = 1,
    BlendMode mode = BlendMode.plus,
  ]) {
    final art = _art;
    if (art == null || a <= 0) return;
    canvas.drawImageRect(
      art.glow,
      const Rect.fromLTWH(0, 0, 64, 64),
      Rect.fromCircle(center: c, radius: r),
      Paint()
        ..blendMode = mode
        ..colorFilter = ColorFilter.mode(
          color.withValues(alpha: a.clamp(0, 1)),
          BlendMode.modulate,
        ),
    );
  }

  /// Sàn trôi xuống nên máy như đang tiến lên. Phần giữa của tranh sàn lặp
  /// đúng theo ô gạch.
  void _floor(Canvas canvas, Size size, double cell) {
    const from = 103.6, tall = 545.6, wide = 412.0;
    final image = _art?.picture(zoneOf(run.arena).board);
    final width = math.max(size.width, cell * pilotWidth);
    final left = (cell * pilotWidth - width) / 2;
    final top = cell * pilotHeight - size.height;
    final room = Rect.fromLTRB(
      left - 4,
      math.min(0, top),
      left + width + 4,
      cell * pilotHeight,
    );
    canvas.drawRect(room, Paint()..color = GcColors.floor);
    if (image != null) {
      final k = image.width / wide;
      final source = Rect.fromLTWH(
        0,
        from * k,
        image.width.toDouble(),
        tall * k,
      );
      final h = tall * width / wide;
      final shift = (run.tick * 2.1 / pilotHz * cell * .9) % h;
      for (var y = shift - h; y < room.bottom; y += h) {
        if (y + h < room.top) continue;
        canvas.drawImageRect(
          image,
          source,
          Rect.fromLTWH(left, y, width, h + 1),
          _smooth,
        );
      }
    }
    canvas.drawRect(room, Paint()..color = const Color(0x5707162a));
  }

  /// [text] chỉ vẽ lớp chữ và biểu tượng, còn lại chỉ vẽ khung cổng.
  void _gate(Canvas canvas, GiftGate g, double cell, {bool text = false}) {
    final y = g.y * cell;
    for (var i = 0; i < 2; i++) {
      final gift = i == 0 ? g.left : g.right;
      // Cổng không chọn biến mất khi đã đi qua, cổng chọn mờ dần.
      if (g.taken != null && g.taken != i && g.y > 12.6) continue;
      final fade = g.taken == null ? 1.0 : 1 - ((g.y - 12.1) / 2).clamp(0, 1);
      if (fade <= 0) continue;
      final box = Rect.fromLTWH(
        cell * (i == 0 ? .37 : 3.6),
        y - cell * 1.05,
        cell * 3.03,
        cell * 1.7,
      );
      if (fade < 1) {
        canvas.saveLayer(
          box.inflate(cell * .3),
          Paint()..color = Color.fromRGBO(0, 0, 0, fade.toDouble()),
        );
      }
      if (text) {
        _gateText(canvas, g, i, box, cell);
        if (fade < 1) canvas.restore();
        continue;
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(box, Radius.circular(cell * .16)),
        Paint()
          ..shader = ui.Gradient.linear(box.topCenter, box.bottomCenter, [
            const Color(0xd909182b),
            Color.lerp(GcColors.ink, gift.color, .28)!,
          ]),
      );
      final post = Size(cell * .24, box.height + cell * .26);
      for (final x in [box.left, box.right - post.width]) {
        _bar(
          canvas,
          Offset(x, box.top - cell * .13) & post,
          Color.lerp(GcColors.deck, gift.color, .72)!,
        );
      }
      _bar(
        canvas,
        Rect.fromLTWH(box.left, box.top - cell * .2, box.width, cell * .2),
        gift.color,
      );
      final track = Rect.fromLTWH(
        box.left + cell * .3,
        box.bottom - cell * .13,
        box.width - cell * .6,
        cell * .15,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(track, Radius.circular(cell * .06)),
        Paint()..color = GcColors.background,
      );
      if (g.load[i] > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              track.left,
              track.top,
              track.width * g.load[i] / GiftGate.requiredTicks,
              track.height,
            ),
            Radius.circular(cell * .06),
          ),
          Paint()..color = GcColors.energy,
        );
      }
      if (fade < 1) canvas.restore();
    }
  }

  void _gateText(Canvas canvas, GiftGate g, int i, Rect box, double cell) {
    final gift = i == 0 ? g.left : g.right;
    // Nền tối mờ tách chữ khỏi con quái hoặc luồng đạn ngay phía sau.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          box.left + cell * .26,
          box.top + cell * 1.03,
          box.right - cell * .26,
          box.top + cell * 1.47,
        ),
        Radius.circular(cell * .12),
      ),
      Paint()..color = const Color(0xb3081420),
    );
    labels
      ..icon(
        canvas,
        gift.icon,
        Offset(box.center.dx, box.top + cell * .55),
        cell * .58,
        Colors.white,
      )
      ..draw(
        canvas,
        gift.label,
        Offset(box.center.dx, box.top + cell * 1.25),
        cell * .28,
        width: box.width - cell * .5,
      );
    if (g.full(i)) {
      final c = box.topRight + Offset(-.52, .51) * cell;
      canvas.drawCircle(c, cell * .39, Paint()..color = GcColors.energy);
      labels.draw(canvas, '×2', c, cell * .37, color: GcColors.background);
    }
    if (g.taken == null) _match(canvas, gift, box, cell);
  }

  /// Bảng nhỏ trên cổng: món này hợp với món đang có thành gì.
  void _match(Canvas canvas, MechGift gift, Rect box, double cell) {
    final combo = run.completes(gift);
    if (combo == null) return;
    final tag = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(box.center.dx, box.top - cell * .55),
        width: box.width,
        height: cell * .56,
      ),
      Radius.circular(cell * .16),
    );
    _glow(canvas, box.center, cell * 1.9, GcColors.energy, .5);
    canvas
      ..drawRRect(tag, Paint()..color = const Color(0xf0402c08))
      ..drawRRect(
        tag,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = GcColors.energy,
      );
    labels.draw(
      canvas,
      'Ghép: ${combo.label}',
      tag.center,
      cell * .29,
      color: GcColors.energy,
      width: box.width,
    );
  }

  /// Phát Đại pháo xuyên cột, nằm dưới quái và đạn tím.
  void _cannon(Canvas canvas, double cell) {
    final age = (run.tick - run.cannonAt) / 18;
    if (age < 0 || age >= 1) return;
    final x = run.cannonX * cell, fade = 1 - age;
    for (final (k, color, a) in const [
      (1.0, Color(0xffff7a2a), .4),
      (.6, Color(0xffffb05a), .6),
      (.22, Colors.white, .9),
    ]) {
      final half = PilotRun.cannonHalf * cell * k * (.5 + fade * .5);
      canvas.drawRect(
        Rect.fromLTRB(x - half, -cell * 2, x + half, (mechRow - .8) * cell),
        Paint()..color = color.withValues(alpha: a * fade),
      );
    }
    _glow(
      canvas,
      Offset(x, (mechRow - 1) * cell),
      cell * 1.6,
      const Color(0xffffc27a),
      fade,
    );
  }

  void _bar(Canvas canvas, Rect r, Color color) {
    final shape = RRect.fromRectAndRadius(r, const Radius.circular(4));
    canvas
      ..drawRRect(shape, Paint()..color = color)
      ..drawRRect(
        shape.deflate(.7),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = GcColors.edge,
      );
  }

  /// Chữ đếm quái hạ liền nhau, ngay dưới thanh trùm.
  void _combo(Canvas canvas, Size size, double cell) {
    final age = run.tick - run.comboAt;
    if (still || run.combo < 10 || age < 0 || age > pilotHz) return;
    final fade = (2 - age * 2 / pilotHz).clamp(0.0, 1.0);
    labels.draw(
      canvas,
      'Hạ liền ${run.combo ~/ 5 * 5}!',
      Offset(cell * pilotWidth / 2, cell * pilotHeight - size.height + 118),
      cell * .5,
      // Độ mờ chia nấc để không phải dàn lại chữ mỗi khung hình.
      color: GcColors.energy.withValues(alpha: (fade * 5).ceil() / 5),
    );
  }

  /// Vệt báo trước rồi tới đòn thật của ba trùm mới.
  void _hazard(Canvas canvas, Hazard h, double cell) {
    if (run.tick < h.shown) return;
    final color = h.kind.color, live = h.live(run.tick);
    const top = -2.0;
    Rect lane(double from, double to) =>
        Rect.fromLTRB(from * cell, top * cell, to * cell, pilotHeight * cell);
    final x = live ? h.at(run.tick) : h.x, half = h.width / 2;
    if (!live) {
      final u = (run.tick - h.shown) / (h.from - h.shown);
      final beat = still ? .6 : .45 + .3 * math.sin(run.tick * .45);
      final area = lane(
        math.min(h.x, h.x + h.sweep) - half,
        math.max(h.x, h.x + h.sweep) + half,
      );
      canvas.drawRect(
        area,
        Paint()..color = const Color(0xffff3b30).withValues(alpha: beat * .34),
      );
      // Mép vệt đầy dần tới lúc đánh.
      canvas.drawRect(
        Rect.fromLTWH(
          area.left,
          cell * (_warnRow + 1.1),
          area.width * u,
          cell * .14,
        ),
        Paint()..color = const Color(0xffff6a5a),
      );
      labels.icon(
        canvas,
        h.sweep > 0
            ? Icons.keyboard_double_arrow_right
            : h.sweep < 0
            ? Icons.keyboard_double_arrow_left
            : Icons.warning_rounded,
        Offset(area.center.dx, cell * _warnRow),
        cell * .9,
        const Color(0xffffd0c8),
      );
      return;
    }
    final fade = h.kind == BossKind.eye
        ? 1.0
        : 1 - (run.tick - h.from) / (h.to - h.from) * .6;
    // Vùng đập rộng nửa bàn thì không lóe trắng cho đỡ chói.
    final wide = h.width > 2;
    for (final (k, tone, a) in [
      (1.0, color, .35),
      (.66, color, wide ? .25 : .6),
      (.3, Colors.white, wide ? .12 : .85),
    ]) {
      canvas.drawRect(
        lane(x - half * k, x + half * k),
        Paint()..color = tone.withValues(alpha: a * fade),
      );
    }
    _glow(
      canvas,
      Offset(x, mechRow) * cell,
      cell * (half + .8),
      color,
      wide ? fade * .5 : fade,
    );
  }

  static const _warnRow = 9.6;

  /// Đá của tầng Mưa đá: bóng đỏ lớn dần ở hàng của máy rồi đá rơi xuống.
  void _rock(Canvas canvas, Hazard h, double cell) {
    final u = ((run.tick - h.shown) / (h.from - h.shown)).clamp(0.0, 1.0);
    final c = Offset(h.x, mechRow) * cell, r = cell * h.width * .5;
    canvas
      ..drawRect(
        Rect.fromLTRB(c.dx - r, -cell * 2, c.dx + r, c.dy),
        Paint()..color = Color.fromRGBO(255, 59, 48, .08 + u * .1),
      )
      ..drawOval(
        Rect.fromCenter(center: c, width: r * 2 * u, height: r * u),
        Paint()..color = const Color(0x88ff3b30),
      )
      ..drawOval(
        Rect.fromCenter(center: c, width: r * 2, height: r),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xffff6a5a),
      );
    if (u < .6) {
      labels.icon(
        canvas,
        Icons.warning_rounded,
        Offset(h.x, _warnRow) * cell,
        cell * .8,
        const Color(0xffffd0c8),
      );
    }
    final fall = ((run.tick - h.from + 26) / 26).clamp(0.0, 1.0);
    if (fall <= 0) return;
    final p = Offset(c.dx, c.dy - (1 - fall * fall) * cell * 13);
    final late = h.live(run.tick) ? (run.tick - h.from) / (h.to - h.from) : 0.0;
    if (late > 0) _glow(canvas, c, r * (1.2 + late), const Color(0xffffb27a));
    final wide = r * 3 * (1 - late * .5);
    if (_art?.draw(canvas, 'rock', p, wide) != true) {
      canvas.drawCircle(
        p,
        wide * .36,
        Paint()..color = const Color(0xff8a7762),
      );
    }
  }

  /// Tia của Máy tia: ba lớp sáng, rìa mờ để vẫn thấy sàn và đạn tím.
  void _ray(Canvas canvas, double cell) {
    final x = run.x * cell, w = run.rayHalf * cell;
    var top = -cell * 2;
    for (final e in run.prey) {
      if (e.steel &&
          (e.x - run.x).abs() < run.rayHalf + e.radius &&
          e.y < 11.6) {
        top = math.max(top, e.y * cell);
      }
    }
    final beat = still ? 1.0 : .92 + .08 * math.sin(run.tick * .6);
    for (final (k, inner, a) in const [
      (2.1, Color(0xff2fb8ff), .42),
      (1.1, Color(0xff61e6ff), .7),
      (.42, Colors.white, .95),
    ]) {
      final half = w * k * beat;
      canvas.drawRect(
        Rect.fromLTRB(x - half, top, x + half, (mechRow - .95) * cell),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(x - half, 0),
            Offset(x + half, 0),
            [
              inner.withValues(alpha: 0),
              inner.withValues(alpha: a),
              inner.withValues(alpha: a),
              inner.withValues(alpha: 0),
            ],
            const [0, .35, .65, 1],
          ),
      );
    }
    _glow(
      canvas,
      Offset(x, (mechRow - 1) * cell),
      cell * .7,
      const Color(0xff9af0ff),
    );
  }

  /// Ba luồng lửa: đốm sáng bay lên, vàng gần máy, đỏ mờ dần ở xa.
  void _flame(Canvas canvas, double cell) {
    const reach = mechRow - PilotRun.flameTop;
    final from = Offset(run.x, mechRow - .7) * cell;
    for (final side in const [-1, 0, 1]) {
      for (var i = 0; i < 13; i++) {
        final u = still
            ? (i + .5) / 13
            : (i / 13 + run.tick * .02 + (side + 1) * .03) % 1;
        final sway = still ? 0 : math.sin(i * 2.4 + run.tick * .2) * .14;
        final p =
            from +
            Offset(
              (side * run.flameHalf(u) * .72 + sway) * cell,
              -u * (reach - .7) * cell,
            );
        _glow(
          canvas,
          p,
          cell * (.3 + u * .95),
          Color.lerp(const Color(0xffffe08a), const Color(0xffff3a12), u)!,
          (1 - u * .75) * .9,
          // Lửa phủ lên sàn chứ không cộng sáng, để sàn xanh vẫn ra màu lửa.
          BlendMode.srcOver,
        );
      }
    }
  }

  void _bomb(Canvas canvas, Bomb b, double cell) {
    final t = ((run.tick - b.from) / (b.at - b.from)).clamp(0.0, 1.0);
    final to = Offset(b.x, b.y) * cell;
    final from = Offset(b.startX, mechRow - .9) * cell;
    final p =
        Offset.lerp(from, to, t)! -
        Offset(0, math.sin(t * math.pi) * cell * 1.5);
    canvas.drawCircle(
      to,
      cell * run.bombReach * (.45 + .4 * t),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Rig.mortar.color.withValues(alpha: .55),
    );
    _glow(canvas, p, cell * .5, Rig.mortar.color, .8);
    canvas
      ..drawCircle(p, cell * .24, Paint()..color = const Color(0xff1a2a10))
      ..drawCircle(p, cell * .17, Paint()..color = Rig.mortar.color);
  }

  void _powerCell(Canvas canvas, Offset p, double cell) {
    _glow(canvas, p, cell * .44, GcColors.energy, .8);
    _bar(
      canvas,
      Rect.fromCenter(center: p, width: cell * .37, height: cell * .47),
      GcColors.energy,
    );
    labels.icon(canvas, Icons.bolt, p, cell * .34, const Color(0xff4a2c00));
  }

  void _badges(Canvas canvas, double cell) {
    for (final e in run.prey) {
      final gift = e.gift;
      if (gift == null) continue;
      final box = e.kind == Prey.crate;
      final p = Offset(e.x, e.y - (box ? 0 : .65)) * cell;
      canvas.drawCircle(p, cell * .48, Paint()..color = gift.color);
      canvas.drawCircle(p, cell * .43, Paint()..color = GcColors.background);
      labels.icon(canvas, gift.icon, p, cell * .5, Colors.white);
      if (box) {
        labels.draw(
          canvas,
          gift.label,
          Offset(e.x.clamp(1.2, 5.8), e.y + .96) * cell,
          cell * .28,
          color: gift.color,
          width: cell * 2.4,
        );
      }
    }
  }

  void _prey(Canvas canvas, double cell, Size size) {
    // Màn thấp: vẽ trùm lùi xuống một chút để không khuất sau thanh máu.
    final sink = math.max(0.0, pilotHeight - size.height / cell + .6);
    final all = [...run.prey]..sort((a, b) => a.y.compareTo(b.y));
    final shade = Paint()..color = const Color(0x55000000);
    for (final e in all) {
      if (e.steel && e.elite && e.y >= 4) {
        final rect = Rect.fromLTRB(
          (e.x - .95) * cell,
          e.y * cell,
          (e.x + .95) * cell,
          mechRow * cell,
        );
        canvas.drawRect(rect, Paint()..color = const Color(0x55ff3929));
        labels.icon(
          canvas,
          Icons.warning_rounded,
          Offset(e.x, mechRow - 2) * cell,
          cell * .75,
          GcColors.enemy,
        );
      }
      if (e.kind.flies) continue;
      canvas.drawOval(
        Rect.fromCenter(
          center:
              Offset(e.x, e.y + e.radius * .75 + (e.boss ? sink : 0)) * cell,
          width: e.radius * cell * 2.1,
          height: e.radius * cell * .8,
        ),
        shade,
      );
    }
    final roar = run.sparks
        .where((s) => s.kind == SparkKind.roar)
        .lastOrNull
        ?.tick;
    for (final e in all) {
      final p = Offset(e.x, e.y + (e.boss ? sink : 0)) * cell;
      final struck = run.tick - e.hitAt < 4;
      // Trùm trúng đạn liên tục nên chỉ sáng nhẹ, không chớp trắng cả con.
      final tint = struck && !still
          ? Color(e.boss ? 0x26ffffff : 0x99ffffff)
          : e.slow > 0
          ? const Color(0x667fdcff)
          : null;
      final paint = tint == null
          ? _smooth
          : (Paint()
              ..filterQuality = FilterQuality.medium
              ..colorFilter = ColorFilter.mode(tint, BlendMode.srcATop));
      if (e.kind == Prey.pod) continue;
      if (e.boss && run.raging) {
        _glow(
          canvas,
          p,
          cell * 3,
          const Color(0xfffa2020),
          still ? .7 : .7 + .14 * math.sin(run.tick * .12),
        );
      }
      if (e.boss && run.bossKind != BossKind.queen) {
        final art = _art, age = run.tick - (roar ?? -100);

        if (art != null &&
            run.bossKind.paint(
              canvas,
              art,
              p,
              (e.kind.span + .7) * cell,
              beat: run.tick ~/ 8,
              paint: paint,

              split: run.raging,
              left: !run.armed || run.podAlive(-1),
              right: !run.armed || run.podAlive(1),
              roar: age < 32 ? (age + 1) / 33 : 0,
            )) {
          continue;
        }
      }
      final prop = switch (e.kind) {
        Prey.heavy when e.elite => (
          '${zoneOf(run.arena).chiefFrame}_${((e.y * 14).floor() + e.id) % 8}',
          e.span,
        ),
        Prey.egg => ('hatch_h${run.tick ~/ 7 % 4}', 1.9),
        Prey.crate => ('road_crate', 2.2),
        Prey.drum => ('road_drum_${run.tick ~/ 15 % 2}', 1.9),
        Prey.block => (e.elite ? 'road_anvil' : 'road_block', 2.55),
        Prey.thief => ('road_thief_${run.tick ~/ 7 % 4}', 2.6),
        _ => null,
      };
      final frame =
          prop?.$1 ??
          switch (e.kind.type) {
            null when roar != null && run.tick - roar < 32 =>
              'queen_c${(run.tick - roar) ~/ 8}',
            null => 'queen_${run.tick ~/ 8 % 8}',
            final t when e.kind.flies =>
              '${t.name}_${(run.tick ~/ 4 + e.id) % 8}',
            final t => '${t.name}_${((e.y * 14).floor() + e.id) % 8}',
          };
      final drawn =
          _art?.draw(
            canvas,
            frame,
            p,
            (prop?.$2 ?? e.span) * cell,
            paint: paint,
          ) ??
          false;
      if (!drawn) {
        canvas.drawCircle(
          p,
          e.radius * cell,
          Paint()
            ..color = switch (e.kind.type) {
              null => GcColors.mutation,
              final t => GcColors.robot(t),
            },
        );
      }
      if (e.boss || e.hp >= e.maxHp) continue;
      final w = e.radius * cell * 1.7;
      final bar = Rect.fromCenter(
        center: p - Offset(0, e.radius * cell * 1.45),
        width: w,
        height: 5,
      );
      canvas
        ..drawRect(bar, Paint()..color = const Color(0xcc10151b))
        ..drawRect(
          Rect.fromLTWH(
            bar.left + 1,
            bar.top + 1,
            (w - 2) * (e.hp / e.maxHp).clamp(0, 1),
            3,
          ),
          Paint()..color = GcColors.enemy,
        );
    }
    for (final e in all.where((e) => e.kind == Prey.pod)) {
      final center = Offset(e.x, e.y + sink) * cell;
      if (run.bossKind == BossKind.eye || run.bossKind == BossKind.queen) {
        _art?.draw(canvas, 'road_pod', center, 2.1 * cell, paint: _smooth);
      }
      canvas.drawCircle(
        center,
        cell * .79,
        Paint()
          ..color = const Color(0xffff982f)
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
      final bar = Rect.fromCenter(
        center: center - Offset(0, cell * .98),
        width: cell * 1.35,
        height: 5,
      );
      canvas.drawRect(bar, Paint()..color = GcColors.background);
      canvas.drawRect(
        Rect.fromLTWH(bar.left, bar.top, bar.width * e.hp / e.maxHp, 5),
        Paint()..color = GcColors.enemy,
      );
    }
  }

  void _bullet(Canvas canvas, PilotShot s, double cell) {
    final p = Offset(s.x, s.y) * cell;
    final tail = Offset(s.vx, s.vy) * (cell / 51);
    final hot = run.surge > 0;
    canvas
      ..drawLine(
        p,
        p - tail,
        Paint()
          ..strokeWidth = cell * .09
          ..strokeCap = StrokeCap.round
          ..color = Color(hot ? 0xccff8a2a : 0xbfffb52a),
      )
      ..drawLine(
        p,
        p - tail * .55,
        Paint()
          ..strokeWidth = cell * .045
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xfffff6d0),
      );
  }

  void _rocket(Canvas canvas, PilotShot s, double cell) {
    final p = Offset(s.x, s.y) * cell, a = math.atan2(s.vy, s.vx);
    final back = Offset(-math.cos(a), -math.sin(a)) * cell;
    _glow(canvas, p + back * .24, cell * .34, const Color(0xffff7a1a));
    for (var i = 1; i < 5; i++) {
      canvas.drawCircle(
        p + back * (.2 + i * .15),
        cell * (.034 + i * .027),
        Paint()..color = Color.fromRGBO(190, 196, 204, .34 - i * .06),
      );
    }
    canvas
      ..save()
      ..translate(p.dx, p.dy)
      ..rotate(a)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(-cell * .19, -cell * .076, cell * .34, cell * .152),
          Radius.circular(cell * .06),
        ),
        Paint()..color = const Color(0xffe8eef4),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cell * .07, -cell * .076, cell * .14, cell * .152),
          Radius.circular(cell * .06),
        ),
        Paint()..color = const Color(0xffe5391f),
      )
      ..restore();
  }

  void _mech(Canvas canvas, double cell) {
    final p = Offset(run.x, mechRow) * cell;
    canvas.drawOval(
      Rect.fromCenter(
        center: p + Offset(0, cell * .65),
        width: cell * 1.77,
        height: cell * .58,
      ),
      Paint()..color = const Color(0x66000000),
    );
    if (run.surge > 0) {
      _glow(canvas, p, cell * 1.63, const Color(0xffffa21a), .7);
    }
    final firing = run.tick - run.firedAt < 4;
    final gun = run.rig == Rig.gun;
    // Chân vẫn bước khi bắn. Lửa đầu nòng được vẽ thêm bên dưới.
    final frame = run.rig.frame(stage: run.stage, beat: run.tick ~/ 6 % 8);
    canvas
      ..save()
      ..translate(p.dx, p.dy)
      ..rotate((run.velocity * .016).clamp(-.16, .16));
    final drawn =
        _art?.draw(
          canvas,
          frame,
          Offset.zero,
          cell * ((gun ? 2.55 : 3.15) + run.stage * .14),
          paint: run.tick - run.hurtAt < 8
              ? (Paint()
                  ..filterQuality = FilterQuality.medium
                  ..colorFilter = const ColorFilter.mode(
                    Color(0x88ff4a3a),
                    BlendMode.srcATop,
                  ))
              : null,
        ) ??
        false;
    if (!drawn) {
      canvas.drawCircle(
        Offset.zero,
        cell * .7,
        Paint()..color = GcColors.amberTop,
      );
    }
    canvas.restore();
    if (gun && firing && !still) {
      for (final side in const [-1, 1]) {
        _glow(
          canvas,
          p + Offset(side * cell * .64, -cell * .6),
          cell * .4,
          const Color(0xffffd98a),
        );
      }
    }
    if (run.shield > 0) {
      canvas.drawOval(
        Rect.fromCenter(center: p, width: cell * 2.3, height: cell * 2.38),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = run.has(MechCombo.living)
              ? const Color(0xcc8cff6a)
              : const Color(0xaa6ac4ff),
      );
    }
    for (var i = 0; i < run.flock; i++) {
      final o =
          p +
          Offset(
            PilotRun.droneAt(i) * cell,
            cell * ((i < 2 ? -.4 : .05) + math.sin(run.tick / 14 + i) * .08),
          );
      _glow(canvas, o, cell * .4, const Color(0xff61f2dd), .6);
      _bar(
        canvas,
        Rect.fromCenter(center: o, width: cell * .44, height: cell * .27),
        const Color(0xffc3ced9),
      );
      for (final side in const [-1, 1]) {
        canvas.drawOval(
          Rect.fromCenter(
            center: o + Offset(side * cell * .29, -cell * .09),
            width: cell * .34,
            height: cell * .09,
          ),
          Paint()..color = const Color(0x99dff6ff),
        );
      }
    }
  }

  void _spark(Canvas canvas, Spark s, double cell) {
    final a = (run.tick - s.tick) / 40;
    if (a >= 1) return;
    final p = Offset(s.x, s.y) * cell, r = s.radius * cell;
    switch (s.kind) {
      case SparkKind.blast:
        _glow(canvas, p, r * (.7 + a), const Color(0xffff8a2a), 1 - a);
        _glow(canvas, p, r * .5, const Color(0xfffff2c0), 1 - a * 1.4);
        canvas.drawCircle(
          p,
          r * (.3 + a * .7),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3 * (1 - a)
            ..color = Color.fromRGBO(255, 236, 180, 1 - a),
        );
      case SparkKind.splat:
        for (var i = 0; i < 8; i++) {
          canvas.drawCircle(
            p + Offset.fromDirection(i * .785 + s.x * 3, r * (.4 + a * 1.5)),
            r * .22 * (1 - a),
            Paint()
              ..color = (i.isEven ? GcColors.pulse : const Color(0xff6fb52a))
                  .withValues(alpha: 1 - a),
          );
        }
        _glow(canvas, p, r * 1.6, GcColors.pulse, (1 - a) * .7);
      case SparkKind.bolt:
        if (a < .5) _bolt(canvas, s, cell, 1 - a * 2);
      case SparkKind.struck:
        if (!still) {
          _glow(canvas, p, cell * (1 + a), const Color(0xffc04aff), 1 - a);
        }
      case SparkKind.gift:
        _glow(canvas, p, cell * (1.1 + a * 2), const Color(0xffffe27a), 1 - a);
        labels.draw(
          canvas,
          s.gift!.label,
          p - Offset(0, cell * (1.56 + a * .58)),
          cell * .34,
          color: const Color(0xffffe27a),
        );
      case SparkKind.combo:
        final color = s.combo!.color;
        _glow(canvas, p, cell * (1.6 + a * 3), color, 1 - a);
        canvas.drawCircle(
          p,
          cell * (1 + a * 2.6),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5 * (1 - a)
            ..color = color.withValues(alpha: 1 - a),
        );
        labels.draw(
          canvas,
          '${s.combo!.label}!',
          p - Offset(0, cell * (2.3 + a * .6)),
          cell * .52,
          color: color,
        );
      case SparkKind.ice:
        _shard(canvas, p, cell, a);
      case SparkKind.pickup:
        _glow(canvas, p, cell * 1.2, GcColors.energy, 1 - a);
      case SparkKind.roar:
        break;
    }
  }

  /// Mảnh băng rơi xuống con quái rồi vỡ.
  void _shard(Canvas canvas, Offset p, double cell, double a) {
    const cold = Color(0xff9fe4ff);
    if (a < .25) {
      final c = p - Offset(0, cell * (1 - a * 4) * 2.2);
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy + cell * .4)
          ..lineTo(c.dx - cell * .15, c.dy - cell * .1)
          ..lineTo(c.dx, c.dy - cell * .4)
          ..lineTo(c.dx + cell * .15, c.dy - cell * .1)
          ..close(),
        Paint()..color = const Color(0xffe6f8ff),
      );
      return;
    }
    final u = (a - .25) / .75;
    _glow(canvas, p, cell * (.6 + u * .4), cold, 1 - u);
    for (var i = 0; i < 6; i++) {
      canvas.drawCircle(
        p + Offset.fromDirection(i * 1.047 + .4, cell * (.2 + u * .5)),
        cell * .07 * (1 - u),
        Paint()..color = const Color(0xffe6f8ff),
      );
    }
  }

  void _bolt(Canvas canvas, Spark s, double cell, double alpha) {
    final from = Offset(s.x, s.y) * cell, to = Offset(s.toX, s.toY) * cell;
    // Giảm nhấp nháy thì tia đứng yên một hình.
    final rng = math.Random(s.tick + (still ? 0 : run.tick ~/ 4) + s.x.round());
    final path = Path()..moveTo(from.dx, from.dy);
    for (var i = 1; i < 7; i++) {
      final q = Offset.lerp(from, to, i / 7)!;
      path.lineTo(
        q.dx + (rng.nextDouble() - .5) * cell * .37,
        q.dy + (rng.nextDouble() - .5) * cell * .37,
      );
    }
    path.lineTo(to.dx, to.dy);
    for (final (width, color, a) in const [
      (9.0, Color(0xffa070ff), .4),
      (4.0, Color(0xffc8a8ff), 1.0),
      (1.6, Colors.white, 1.0),
    ]) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color.withValues(alpha: a * alpha),
      );
    }
    _glow(canvas, to, cell * .5, const Color(0xffb48cff), alpha);
  }

  @override
  bool shouldRepaint(MechPainter old) =>
      old.run != run || old.still != still || old.labels != labels;
}
