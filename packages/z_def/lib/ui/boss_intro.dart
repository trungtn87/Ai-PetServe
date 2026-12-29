import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/bosses.dart';
import '../core/progress.dart';
import 'art.dart';
import 'boss_look.dart';
import 'fx_kit.dart';
import 'palette.dart';

/// Rung máy bằng phản hồi chạm có sẵn của hệ thống, không cần quyền. Tắt
/// được trong Cài đặt; bật Giảm rung thì cũng không rung.
extension Buzz on Progress {
  void buzzHard() {
    if (buzz && !reduced) unawaited(HapticFeedback.heavyImpact());
  }

  void buzzSoft() {
    if (buzz && !reduced) unawaited(HapticFeedback.mediumImpact());
  }
}

/// Nhắc nhỏ rằng cảnh này chạm là qua.
class SkipHint extends StatelessWidget {
  const SkipHint({super.key});
  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: Text(
      'Chạm để bỏ qua',
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: Color(0xccffffff),
        shadows: [Shadow(color: Colors.black, blurRadius: 4)],
      ),
    ),
  );
}

/// Màn ra mắt của trùm, phủ lên bàn đấu: cửa thép bị đập ba lần rồi bật tung,
/// trùm lao ra. Chạm để bỏ qua.
class BossIntro extends StatelessWidget {
  const BossIntro(
    this.kind, {
    super.key,
    required this.time,
    required this.still,
    required this.onSkip,
    this.mad = false,
    required this.tip,
    this.extra,
  });
  final String tip;
  final String? extra;

  /// Tổng thời gian, tính bằng phần triệu giây.
  static const length = 2100000;

  /// Lúc cửa bật tung, tính theo phần đã chạy.
  static const breach = .34;
  final BossKind kind;

  /// Phần đã chạy, từ 0 tới 1.
  final double time;
  final bool still, mad;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final enter = still
        ? 1.0
        : Curves.easeOutBack.transform(((time - breach) / .16).clamp(0, 1));
    final named = still
        ? 1.0
        : Curves.easeOutCubic.transform(
            ((time - breach - .08) / .14).clamp(0, 1),
          );
    final leave = still ? 1.0 : ((1 - time) / .09).clamp(0.0, 1.0);
    return Semantics(
      liveRegion: true,
      button: true,
      label: 'Trùm ${kind.title(mad)}. $tip. ${extra ?? ""} Chạm để đánh ngay',
      excludeSemantics: true,
      child: GestureDetector(
        key: const Key('boss-intro'),
        behavior: HitTestBehavior.opaque,
        onTap: onSkip,
        child: Opacity(
          opacity: leave,
          child: CustomPaint(
            painter: _Rays(kind.tone(mad), still ? 0 : time),
            foregroundPainter: still
                ? null
                : _Doors(ZArt.current.value, kind.tone(mad), time),
            child: LayoutBuilder(
              builder: (context, box) {
                final side = math.min(box.maxWidth * .86, box.maxHeight * .46);
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Trước lúc cửa bật thì chỉ thấy bóng trùm qua khe.
                    Opacity(
                      opacity: still || time >= breach ? 1 : 0,
                      child: Transform.scale(
                        scale: .45 + .55 * enter,
                        child: BossPortrait(kind, mad: mad, size: side),
                      ),
                    ),
                    Transform.translate(
                      offset: Offset((1 - named) * box.maxWidth, 0),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xe60a1018),
                          border: Border.symmetric(
                            horizontal: BorderSide(
                              color: kind.tone(mad),
                              width: 3,
                            ),
                          ),
                        ),
                        child: Column(
                          children: [
                            FittedBox(
                              child: Text(
                                kind.title(mad).toUpperCase(),
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 40,
                                  height: 1.2,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  shadows: [
                                    Shadow(
                                      color: kind.tone(mad),
                                      blurRadius: 14,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Text(
                              tip,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Color.lerp(
                                  kind.tone(mad),
                                  Colors.white,
                                  .45,
                                ),
                              ),
                            ),
                            if (extra case final text?)
                              Text(
                                text,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const SkipHint(),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Rays extends CustomPainter {
  _Rays(this.color, this.time);
  final Color color;
  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = const Color(0xb00a1018));
    final c = size.center(Offset(0, -size.height * .1));
    final far = size.longestSide;
    final paint = Paint()..color = color.withValues(alpha: .16);
    for (var i = 0; i < 14; i++) {
      final a = i * math.pi / 7 + time * .5;
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy)
          ..lineTo(c.dx + math.cos(a) * far, c.dy + math.sin(a) * far)
          ..lineTo(c.dx + math.cos(a + .2) * far, c.dy + math.sin(a + .2) * far)
          ..close(),
        paint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Rays old) => old.time != time || old.color != color;
}

/// Hai cánh cửa thép. Mỗi cú đập làm cửa phồng ra, khe giữa sáng dần.
class _Doors extends CustomPainter {
  _Doors(this.art, this.color, this.time);
  final ZArt? art;
  final Color color;
  final double time;
  static const _hits = [.05, .15, .25];

  @override
  void paint(Canvas canvas, Size size) {
    const breach = BossIntro.breach;
    final c = size.center(Offset(0, -size.height * .1));
    final open = ((time - breach) / .22).clamp(0.0, 1.0);
    final kit = FxKit(art, size.width / 7);
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    if (open < 1) {
      var push = 0.0, heat = 0.0;
      for (final hit in _hits) {
        final u = (time - hit) / .07;
        if (u >= 0) heat += .33;
        if (u >= 0 && u < 1) push = 1 - u;
      }
      final tall = size.height * .56;
      final fly = Curves.easeOutCubic.transform(open);
      for (final side in const [-1.0, 1.0]) {
        canvas
          ..save()
          ..translate(
            c.dx + side * (push * 7 + fly * size.width * .95),
            c.dy - fly * size.height * .06,
          )
          ..rotate(side * (push * .012 + fly * .75))
          ..scale(
            (1 + push * .025 + fly * .5) * side,
            1 + push * .025 + fly * .5,
          );
        _leaf(canvas, size.width * .56, tall, heat, 1 - open * open);
        canvas.restore();
      }
      if (open == 0) {
        art?.sprite(
          canvas,
          'fx_beam',
          c,
          tall * 1.05,
          turn: math.pi / 2,
          alpha: heat * (.5 + .5 * push),
          plus: true,
          tint: color,
        );
        for (final (i, hit) in _hits.indexed) {
          final u = (time - hit) / .12;
          if (u < 0 || u >= 1) continue;
          kit.put(
            canvas,
            'spark',
            u,
            c + Offset(0, (i - 1) * tall * .18),
            size.width * .8,
            turn: i * 2.0,
            plus: true,
          );
        }
      }
    }
    final u = (time - breach) / .3;
    if (u >= 0 && u < 1) {
      kit
        ..put(canvas, 'steel', u, c, size.width * 1.5, turn: .7)
        ..put(canvas, 'steel', u, c, size.width * 1.1, turn: 2.6)
        ..put(canvas, 'spark', u, c, size.width * 1.3, plus: true)
        ..ring(
          canvas,
          c,
          size.width * (.3 + 1.6 * math.sqrt(u)),
          color,
          (1 - u) * .9,
        );
      for (final side in const [-1.0, 1.0]) {
        kit.put(
          canvas,
          'smoke',
          u,
          c + Offset(side * size.width * (.2 + .25 * u), size.height * .14),
          size.width * .8,
          turn: side,
          alpha: .9,
        );
      }
    }
    canvas.restore();
  }

  /// Một cánh cửa, bản lề ở mép phải, khe giữa ở x = 0.
  void _leaf(Canvas canvas, double w, double h, double heat, double alpha) {
    if (alpha <= 0) return;
    final plate = Rect.fromLTWH(0, -h / 2, w, h);
    Color a(Color color) => color.withValues(alpha: color.a * alpha);
    canvas
      ..drawRect(plate.inflate(3), Paint()..color = a(const Color(0xff0b1016)))
      ..drawRect(
        plate,
        Paint()
          ..shader = LinearGradient(
            colors: [
              a(Color.lerp(const Color(0xff5b6b7d), color, heat * .35)!),
              a(const Color(0xff44525f)),
              a(const Color(0xff2a343e)),
            ],
            stops: const [0, .3, 1],
          ).createShader(plate),
      );
    for (var i = 0; i < 4; i++) {
      final panel = Rect.fromLTWH(
        w * .2,
        plate.top + h * (.035 + i * .24),
        w * .72,
        h * .205,
      );
      final shape = RRect.fromRectAndRadius(panel, const Radius.circular(8));
      canvas
        ..drawRRect(
          shape.shift(const Offset(0, 3)),
          Paint()..color = a(const Color(0xff12181f)),
        )
        ..drawRRect(
          shape,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [a(const Color(0xff76879a)), a(const Color(0xff39454f))],
            ).createShader(panel),
        );
      for (final p in [
        panel.topLeft + const Offset(9, 9),
        panel.topRight + const Offset(-9, 9),
        panel.bottomLeft + const Offset(9, -9),
        panel.bottomRight + const Offset(-9, -9),
      ]) {
        canvas
          ..drawCircle(p, 3.6, Paint()..color = a(const Color(0xff141b22)))
          ..drawCircle(
            p - const Offset(.6, .8),
            2.4,
            Paint()..color = a(const Color(0xffa9bac9)),
          );
      }
    }
    // Sọc cảnh báo dọc khe cửa.
    final strip = Rect.fromLTWH(3, plate.top, w * .12, h);
    canvas
      ..save()
      ..clipRect(strip)
      ..drawRect(strip, Paint()..color = a(const Color(0xff1a1f25)));
    final stripe = Paint()..color = a(GcColors.energy);
    final step = w * .16;
    for (var y = strip.top - step; y < strip.bottom + step; y += step) {
      canvas.drawPath(
        Path()
          ..moveTo(strip.left, y)
          ..lineTo(strip.right, y - strip.width)
          ..lineTo(strip.right, y - strip.width + step / 2)
          ..lineTo(strip.left, y + step / 2)
          ..close(),
        stripe,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Doors old) => old.time != time || old.art != art;
}
