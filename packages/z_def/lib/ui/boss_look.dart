import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/bosses.dart';
import 'art.dart';
import 'boss_cracks.dart';
import 'palette.dart';

extension BossLook on BossKind {
  String get sheet => 'mob_$name';
  Color tone(bool mad) => mad ? const Color(0xffffb02e) : color;
  String atlas(bool mad) => mad ? 'mob_mad' : sheet;
  Color get color => switch (this) {
    BossKind.queen => GcColors.mutation,
    BossKind.eye => const Color(0xff7fd4ff),
    BossKind.giant => const Color(0xffb8ee4a),
    BossKind.hound => const Color(0xffff9a3a),
  };

  /// Vẽ thân trùm một lần. Trạng thái hai bên lấy từ các mục tiêu trong trận.
  bool paint(
    Canvas canvas,
    ZArt art,
    Offset c,
    double width, {
    required int beat,
    Paint? paint,
    bool mad = false,
    bool exposed = false,
    bool shut = false,
    bool split = false,
    bool left = true,
    bool right = true,
    double roar = 0,
    int cracks = 0,
    double pulse = 1,
  }) {
    final k = 1 + .07 * math.sin(roar * math.pi);
    final bare = !left && !right;
    final frame = switch (this) {
      BossKind.queen when mad => '${exposed ? "madx" : "mad"}_${beat % 8}',
      BossKind.queen when roar > 0 =>
        '${exposed ? "queenx" : "queen"}_c${(roar * 4).floor().clamp(0, 3)}',
      BossKind.queen => '${exposed ? "queenx" : "queen"}_${beat % 8}',
      // Mắt nhỏ đã tách ra thì thân không còn cuống mắt, cả lúc mở lẫn nhắm.
      BossKind.eye when shut =>
        '${split ? "eyesolo" : "eyeshut"}_${beat ~/ 3 % 3}',
      BossKind.eye when split => 'eye_${beat % 8}',
      BossKind.eye => 'eyestalk_${beat ~/ 2 % 4}',
      BossKind.giant => '${bare ? "giantx" : "giant"}_${beat % 8}',
      BossKind.hound when bare => 'houndx_${beat % 8}',
      BossKind.hound when roar > 0 => 'houndf_${roar < .35 ? 0 : 1}',
      BossKind.hound => 'hound_${beat % 8}',
    };
    if (cracks < 1) {
      if (!art.draw(canvas, frame, c, width * k, paint: paint)) return false;
    } else {
      canvas.saveLayer(
        Rect.fromCenter(center: c, width: width * 1.1, height: width * 1.1),
        Paint(),
      );
      final drawn = art.draw(canvas, frame, c, width * k, paint: paint);
      if (drawn) {
        BossCracks.paint(
          canvas,
          this,
          c,
          width * k,
          cracks,
          tone(mad),
          mad: mad,
          pulse: pulse,
        );
      }
      canvas.restore();
      if (!drawn) return false;
    }
    // Một bên hỏng trước. Đánh dấu trực tiếp trên bình, đầu hoặc động cơ
    // tương ứng, không ghép hai nửa tranh có kích thước khác nhau.
    if ((mad || this == BossKind.giant || this == BossKind.hound) &&
        (left != right || (mad && bare && !exposed))) {
      for (final side in [-1, 1]) {
        if (side == -1 ? left : right) continue;
        final at =
            c +
            Offset(side * .25, this == BossKind.hound ? -.04 : -.21) * width;
        final r = width * .081;
        canvas.drawCircle(at, r, Paint()..color = GcColors.edge);
        final stroke = Paint()
          ..color = GcColors.enemy
          ..strokeWidth = r * .32
          ..strokeCap = StrokeCap.round;
        for (final sign in [-1, 1]) {
          final delta = Offset(sign * .45, .45) * r;
          canvas.drawLine(at - delta, at + delta, stroke);
        }
      }
    }
    return true;
  }
}

/// Trùm đứng yên trong thẻ, sổ và màn ra mắt.
class BossPortrait extends StatelessWidget {
  const BossPortrait(
    this.kind, {
    super.key,
    required this.size,
    this.mad = false,
    this.hidden = false,
  });
  final BossKind kind;
  final double size;

  /// Chưa gặp thì chỉ thấy bóng.
  final bool hidden, mad;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ValueListenableBuilder(
      valueListenable: ZArt.current,
      builder: (_, art, _) => CustomPaint(
        size: Size.square(size),
        painter: _PortraitPainter(kind, art, hidden, mad),
      ),
    ),
  );
}

class _PortraitPainter extends CustomPainter {
  _PortraitPainter(this.kind, this.art, this.hidden, this.mad)
    : ready = art?.loaded(kind.atlas(mad)) ?? false;
  final BossKind kind;
  final ZArt? art;
  final bool hidden, ready, mad;

  @override
  void paint(Canvas canvas, Size size) {
    final art = this.art;
    if (art == null) return;
    // Tranh Nữ chúa nằm lệch lên một chút so với ba trùm mới.
    final c = size.center(
      Offset(0, kind == BossKind.queen ? 0 : size.width * .04),
    );
    kind.paint(
      canvas,
      art,
      c,
      size.width * 1.2,
      mad: mad,
      beat: 0,
      paint: hidden
          ? (Paint()
              ..filterQuality = FilterQuality.medium
              ..colorFilter = const ColorFilter.mode(
                Color(0xff0b1016),
                BlendMode.srcATop,
              ))
          : null,
    );
  }

  @override
  bool shouldRepaint(_PortraitPainter old) =>
      old.art != art ||
      old.ready != ready ||
      old.mad != mad ||
      old.kind != kind ||
      old.hidden != hidden;
}
