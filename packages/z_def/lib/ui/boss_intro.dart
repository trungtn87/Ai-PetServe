import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/bosses.dart';
import '../core/progress.dart';
import 'boss_look.dart';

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

/// Màn ra mắt của trùm, phủ lên bàn đấu. Chạm để bỏ qua.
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
  static const length = 1500000;
  final BossKind kind;

  /// Phần đã chạy, từ 0 tới 1.
  final double time;
  final bool still, mad;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final enter = still
        ? 1.0
        : Curves.easeOutBack.transform((time / .22).clamp(0, 1));
    final leave = still ? 1.0 : ((1 - time) / .12).clamp(0.0, 1.0);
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
            child: LayoutBuilder(
              builder: (context, box) {
                final side = math.min(box.maxWidth * .86, box.maxHeight * .46);
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Transform.scale(
                      scale: .5 + .5 * enter,
                      child: BossPortrait(kind, mad: mad, size: side),
                    ),
                    Transform.translate(
                      offset: Offset((1 - enter) * box.maxWidth, 0),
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
