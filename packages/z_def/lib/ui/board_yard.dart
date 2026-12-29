part of 'board_painter.dart';

/// Một loại máy đứng trên boong: rộng [w] × sâu [d] ô, tâm hình cao hơn tâm
/// chân [lift] ô. Máy [tall] chỉ đứng nơi ô phía sau cũng là boong.
typedef _Rig = ({
  String name,
  int w,
  int d,
  double span,
  double lift,
  bool tall,
});

/// Boong máy của khu: thay các khối thép giống nhau bằng sàn máy tối và máy
/// móc riêng. Ô tháp luôn trống. Không đổi trong trận nên vẽ một lần.
extension _Yard on BoardPainter {
  static const _rigs = <_Rig>[
    (name: 'big', w: 2, d: 2, span: 2.3, lift: .23, tall: true),
    (name: 'long', w: 2, d: 1, span: 2.3, lift: .23, tall: true),
    (name: 'tall', w: 1, d: 1, span: 1.3, lift: .37, tall: true),
    (name: 'a', w: 1, d: 1, span: 1.3, lift: .31, tall: true),
    (name: 'b', w: 1, d: 1, span: 1.3, lift: .22, tall: true),
    (name: 'c', w: 1, d: 1, span: 1.3, lift: .15, tall: false),
    (name: 'd', w: 1, d: 1, span: 1.3, lift: .15, tall: false),
  ];

  /// Tranh máy của khu đã nạp. Chưa có thì dùng khối thép như cũ.
  bool get _yardReady => _art?.picture(zone.yard) != null;

  void _yard(
    Canvas canvas,
    bool Function(int column, int row) rock,
    double w,
    double h,
  ) {
    final art = _art!, z = zone.yard;
    bool deck(int c, int r) =>
        c >= 1 && c <= columns && r >= 1 && r < wallRow && rock(c, r);
    Rect at(int c, int r) => Rect.fromLTWH((c - 1) * w, (r - 1) * h, w, h);
    final slots = game.positions.toSet();
    var seed = 7;
    int roll(int n) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      return (seed >> 8) % n;
    }

    // Sinh tồn lúc xếp tháp có ô bẹt hơn tranh: sàn ép vừa ô, máy ép một nửa
    // để vẫn ra dáng đứng.
    final flat = (h / w) * (52 / 49.6), squat = math.sqrt(flat);
    void stamp(String name, Offset c, double width, double press, Paint ink) {
      canvas
        ..save()
        ..translate(c.dx, c.dy)
        ..scale(1, press);
      art.draw(canvas, name, Offset.zero, width, paint: ink);
      canvas.restore();
    }

    // Bóng đổ của boong xuống đường, rồi thành boong phía trước.
    final shade = Paint()
      ..color = const Color(0x66050a14)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * .1);
    for (var r = 1; r < wallRow; r++) {
      for (var c = 1; c <= columns; c++) {
        if (deck(c, r)) {
          seed ^= c * 31 + r * 977;
          canvas.drawRect(at(c, r).inflate(w * .05), shade);
        }
      }
    }
    final floor = Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = ColorFilter.mode(zone.deck, BlendMode.modulate);
    final lip = h * .2;
    for (var r = 1; r < wallRow; r++) {
      for (var c = 1; c <= columns; c++) {
        if (!deck(c, r)) continue;
        final box = at(c, r);
        final kind = const [0, 0, 0, 1, 1, 2, 3][roll(7)];
        stamp('${z}_deck$kind', box.center, w * 1.01, flat, floor);
        if (!deck(c, r + 1) && r + 1 < wallRow) {
          final face = Rect.fromLTWH(box.left, box.bottom, w, lip);
          canvas
            ..drawRect(
              face,
              Paint()
                ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.lerp(zone.trim, Colors.black, .68)!,
                    const Color(0xff10141b),
                  ],
                ).createShader(face),
            )
            ..drawRect(
              Rect.fromLTWH(box.left, box.bottom - 1.2, w, 2.4),
              Paint()..color = zone.trim,
            );
          for (final x in const [.22, .5, .78]) {
            canvas.drawRect(
              Rect.fromCenter(
                center: face.topLeft + Offset(x * w, lip * .58),
                width: w * .13,
                height: lip * .2,
              ),
              Paint()..color = zone.lamp.withValues(alpha: .55),
            );
          }
        }
        final rim = Paint()
          ..color = zone.trim.withValues(alpha: .6)
          ..strokeWidth = 1.6;
        if (c > 1 && !deck(c - 1, r)) {
          canvas.drawLine(box.topLeft, box.bottomLeft, rim);
        }
        if (c < columns && !deck(c + 1, r)) {
          canvas.drawLine(box.topRight, box.bottomRight, rim);
        }
        if (r > 1 && !deck(c, r - 1)) {
          canvas.drawLine(box.topLeft, box.topRight, rim);
        }
      }
    }

    // Xếp máy: máy lớn trước, mỗi loại lớn không quá hai cái một bàn.
    final taken = <int>{};
    final placed = <({_Rig rig, int c, int r})>[];
    bool free(int c, int r) =>
        deck(c, r) &&
        !slots.contains(slotAt(c, r)) &&
        !taken.contains(slotAt(c, r));
    bool near(int c, int r, String name) => placed.any(
      (p) => p.rig.name == name && (p.c - c).abs() <= 2 && (p.r - r).abs() <= 2,
    );
    void put(_Rig rig, int c, int r) {
      placed.add((rig: rig, c: c, r: r));
      for (var x = 0; x < rig.w; x++) {
        for (var y = 0; y < rig.d; y++) {
          taken.add(slotAt(c + x, r + y));
        }
      }
    }

    bool fits(_Rig rig, int c, int r) {
      for (var x = 0; x < rig.w; x++) {
        for (var y = 0; y < rig.d; y++) {
          if (!free(c + x, r + y)) return false;
        }
        if (rig.tall && r > 1 && !deck(c + x, r - 1)) return false;
        if (rig.tall && slots.contains(slotAt(c + x, r - 1))) return false;
      }
      return !near(c, r, rig.name);
    }

    for (final (rig, most) in [(_rigs[0], 2), (_rigs[1], 3)]) {
      final spots = [
        for (var r = 1; r < wallRow; r++)
          for (var c = 1; c <= columns; c++)
            if (fits(rig, c, r)) (c, r),
      ];
      for (var n = 0; n < most && spots.isNotEmpty;) {
        final (c, r) = spots.removeAt(roll(spots.length));
        if (!fits(rig, c, r)) continue;
        put(rig, c, r);
        n++;
      }
    }
    for (var r = 1; r < wallRow; r++) {
      for (var c = 1; c <= columns; c++) {
        // Chừa boong trống xen kẽ cho đỡ rối mắt.
        if (!free(c, r) || roll(100) < 46) continue;
        final rig = _rigs[2 + roll(_rigs.length - 2)];
        if (fits(rig, c, r)) put(rig, c, r);
      }
    }
    placed.sort((a, b) => (a.r + a.rig.d).compareTo(b.r + b.rig.d));
    final body = Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = ColorFilter.mode(zone.rig, BlendMode.modulate);
    for (final p in placed) {
      final foot = Offset(
        (p.c - 1 + p.rig.w / 2) * w,
        (p.r - 1 + p.rig.d / 2) * h,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: foot + Offset(w * .06, h * .34 * p.rig.d),
          width: w * p.rig.w * .96,
          height: h * .34,
        ),
        shade,
      );
      stamp(
        '${z}_${p.rig.name}',
        foot - Offset(0, p.rig.lift * w * squat),
        w * p.rig.span,
        squat,
        body,
      );
    }
  }
}
