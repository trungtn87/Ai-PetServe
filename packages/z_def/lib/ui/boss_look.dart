import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/bosses.dart';
import 'art.dart';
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

  /// Vẽ trùm vào ô vuông rộng [width] có tâm [c]. Các bộ phận là tranh rời
  /// nên hỏng bộ phận nào thì chỉ đổi tranh bộ phận đó. Trả về false khi
  /// chưa có tranh.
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
  }) {
    void put(String name, [double k = 1]) =>
        art.draw(canvas, name, c, width * k, paint: paint);
    // Lúc ra chiêu thì phình lên một nhịp.
    final k = 1 + .07 * math.sin(roar * math.pi);
    switch (this) {
      case BossKind.queen when mad:
        if (!art.ready('mad_0')) return false;
        put(left ? 'engl' : 'engl_x');
        put(right ? 'engr' : 'engr_x');
        put('${exposed ? "madx" : "mad"}_${beat % 8}');
      case BossKind.queen:
        return art.draw(
          canvas,
          roar > 0
              ? 'queen_c${(roar * 4).floor().clamp(0, 3)}'
              : 'queen_${beat % 8}',
          c,
          width,
          paint: paint,
        );
      case BossKind.eye:
        if (!art.ready('eye_0')) return false;
        if (!split) put('eyestalk_${beat ~/ 2 % 4}', k);
        put(shut ? 'eyeshut_${beat ~/ 3 % 3}' : 'eye_${beat % 8}', k);
      case BossKind.giant:
        if (!art.ready('giant_0')) return false;
        put(left ? 'tankl' : 'tankl_x', k);
        put(right ? 'tankr' : 'tankr_x', k);
        put('giant_${beat % 8}', k);
      case BossKind.hound:
        if (!art.ready('hound_0')) return false;
        String head(String side, bool alive) => !alive
            ? 'hound${side}_x'
            : roar > 0
            ? 'hound${side}_f'
            : 'hound${side}_${(beat + side.codeUnitAt(0)) ~/ 2 % 4}';
        put('hound_${beat % 8}');
        put(head('l', left));
        put(head('r', right));
        put(head('m', true));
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
