import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'art.dart';
import 'palette.dart';

/// Bộ hiệu ứng chung của Chiến dịch, Sinh tồn và Lái máy. Mỗi hàm chỉ dán vài
/// hình dựng sẵn nên trận đông vẫn nhẹ.
class FxKit {
  FxKit(this.art, this.cell);
  final ZArt? art;
  final double cell;

  // Nhiều đòn chụm một chỗ thì đòn sau mờ dần, để không cháy trắng che quái.
  final _heat = <(int, int), int>{};
  double dim(Offset p) {
    final spot = ((p.dx / cell / 1.2).round(), (p.dy / cell / 1.2).round());
    final n = _heat[spot] = (_heat[spot] ?? 0) + 1;
    return 1 / (1 + (n - 1) * (n - 1) * .9);
  }

  static const _count = {
    'fire': 12,
    'smoke': 10,
    'spark': 8,
    'steel': 7,
    'ice': 8,
    'acid': 8,
    'zap': 8,
  };

  /// Hình [name] ở đoạn [t] của vụ nổ, 0 là lúc vừa chạm, 1 là tan hết.
  bool put(
    Canvas canvas,
    String name,
    double t,
    Offset c,
    double size, {
    double turn = 0,
    double alpha = 1,
    bool plus = false,
    Color? tint,
  }) {
    final n = _count[name]!;
    return art?.sprite(
          canvas,
          'fx_${name}_${(t * n).floor().clamp(0, n - 1)}',
          c,
          size,
          turn: turn,
          alpha: alpha,
          plus: plus,
          tint: tint,
        ) ??
        false;
  }

  void ring(Canvas canvas, Offset c, double size, Color color, double alpha) =>
      art?.sprite(
        canvas,
        'fx_ring',
        c,
        size,
        flat: .75,
        alpha: alpha,
        plus: true,
        tint: color,
      );

  /// Ngọn lửa đứng trên [base], cao [tall]. [beat] đổi hình liếm lên.
  void flame(
    Canvas canvas,
    Offset base,
    double tall,
    int beat, [
    double alpha = 1,
  ]) {
    if (art?.sprite(
          canvas,
          'fx_flame_${beat % 6}',
          base - Offset(0, tall * .46),
          tall * .72,
          alpha: alpha,
        ) !=
        true) {
      canvas.drawOval(
        Rect.fromCenter(
          center: base - Offset(0, tall * .4),
          width: tall * .4,
          height: tall * .8,
        ),
        Paint()..color = const Color(0xffff8a2a).withValues(alpha: alpha),
      );
    }
  }

  /// Vụ nổ rộng [size]: cầu lửa, khói, vòng ép, mảnh văng và tia lửa.
  void boom(
    Canvas canvas,
    Offset c,
    double size,
    double t,
    int seed, {
    double dim = 1,
    bool still = false,
  }) {
    if (still) {
      put(canvas, 'fire', .55, c, size * 1.5, alpha: 1 - t);
      return;
    }
    final rich = !FrameMeter.lite;
    put(
      canvas,
      'smoke',
      t,
      c - Offset(0, size * .1 * t),
      size * 1.75,
      turn: seed * 1.3,
    );
    put(
      canvas,
      'fire',
      t,
      c - Offset(0, size * .12 * t),
      size * 1.5,
      turn: seed * .9,
      alpha: math.max(.55, dim),
    );
    ring(
      canvas,
      c,
      size * (.5 + 2 * math.sqrt(t)),
      const Color(0xffffd9a0),
      (.8 - t * 1.7).clamp(0, 1) * dim,
    );
    if (!rich) return;
    put(canvas, 'steel', t, c, size * 1.9, turn: seed * 1.0);
    put(
      canvas,
      'spark',
      t,
      c,
      size * 2.1,
      turn: seed * .4,
      plus: true,
      alpha: dim,
    );
  }

  /// Tia liền từ [from] tới [to]: quầng ngoài, thân và lõi trắng.
  void beam(
    Canvas canvas,
    Offset from,
    Offset to,
    double wide,
    Color color,
    double alpha,
  ) {
    if (art?.strip(
          canvas,
          'fx_beam',
          from,
          to,
          wide * 1.9,
          color,
          alpha: alpha * .55,
        ) !=
        true) {
      canvas.drawLine(
        from,
        to,
        Paint()
          ..strokeWidth = wide * .3
          ..color = color.withValues(alpha: alpha.clamp(0, 1)),
      );
      return;
    }
    art!
      ..strip(canvas, 'fx_beam', from, to, wide, color, alpha: alpha)
      ..strip(
        canvas,
        'fx_beam',
        from,
        to,
        wide * .42,
        Colors.white,
        alpha: alpha,
      );
  }

  /// Tia sét nối hai điểm, [frame] đổi thì tia giật sang hình khác.
  void arc(
    Canvas canvas,
    Offset from,
    Offset to,
    double wide,
    int frame,
    Color color,
    double alpha,
  ) {
    if (art?.strip(
          canvas,
          'fx_arc_${frame % 8}',
          from,
          to,
          wide,
          Color.lerp(color, Colors.white, .7)!,
          alpha: alpha,
        ) !=
        true) {
      canvas.drawLine(
        from,
        to,
        Paint()
          ..strokeWidth = 2
          ..color = color.withValues(alpha: alpha.clamp(0, 1)),
      );
      return;
    }
    art!.strip(
      canvas,
      'fx_beam',
      from,
      to,
      wide * .7,
      color,
      alpha: alpha * .4,
    );
  }

  /// Vệt đạn sáng, đầu ở [head], đuôi ở [tail].
  void tracer(
    Canvas canvas,
    Offset tail,
    Offset head,
    double wide,
    Color color, [
    double alpha = 1,
  ]) {
    if (art?.strip(
          canvas,
          'fx_tracer',
          tail,
          head,
          wide,
          color,
          alpha: alpha,
        ) !=
        true) {
      canvas.drawLine(
        tail,
        head,
        Paint()
          ..strokeWidth = 3
          ..color = color.withValues(alpha: alpha.clamp(0, 1)),
      );
    }
  }

  /// Luồng lửa phun liên tục. [at] trả về chỗ và cỡ của cụm lửa ở đoạn 0..1,
  /// [shift] tăng dần thì lửa trôi đi.
  void jet(
    Canvas canvas,
    (Offset, double) Function(double u, int i) at,
    int count,
    double shift,
  ) {
    final glow = art?.glow;
    for (final under in [true, false]) {
      for (var i = 0; i < count; i++) {
        final u = (i / count + shift) % 1;
        final (p, size) = at(u, i);
        if (!under) {
          put(
            canvas,
            'fire',
            .1 + u * .55,
            p,
            size,
            turn: i * 1.7 + u * 1.6,
            alpha: (1 - u * u) * .9,
          );
        } else if (glow != null) {
          // Nền ấm mờ lấp khe giữa các cụm, để lửa liền một luồng.
          canvas.drawImageRect(
            glow,
            const Rect.fromLTWH(0, 0, 64, 64),
            Rect.fromCircle(center: p, radius: size * .62),
            Paint()
              ..colorFilter = ColorFilter.mode(
                Color.lerp(
                  const Color(0xffffc65a),
                  const Color(0xffff4a12),
                  u,
                )!.withValues(alpha: (1 - u * .6) * .8),
                BlendMode.modulate,
              ),
          );
        }
      }
    }
  }

  void muzzle(
    Canvas canvas,
    Offset p,
    double direction,
    double size,
    int seed, [
    double alpha = 1,
  ]) => art?.sprite(
    canvas,
    'fx_muzzle_${seed % 3}',
    p + Offset.fromDirection(direction, size * .3),
    size,
    turn: direction + math.pi / 2,
    plus: true,
    alpha: alpha,
  );
}

/// Đồng hồ khung hình. Bật trong Cài đặt của Z def, tắt khi đóng ứng dụng.
/// Máy vẽ chậm liên tục thì tự bớt mảnh văng và quầng sáng cho tới hết trận.
abstract final class FrameMeter {
  static final show = ValueNotifier(false);
  static final reading = ValueNotifier<(double, double)?>(null);
  static bool lite = false;
  static int _watching = 0, _slow = 0;
  static final _spans = <double>[];

  static void watch() {
    lite = false;
    _slow = 0;
    _spans.clear();
    if (_watching++ == 0) {
      SchedulerBinding.instance.addTimingsCallback(observe);
    }
  }

  static void leave() {
    _watching = math.max(0, _watching - 1);
    if (_watching > 0) return;
    SchedulerBinding.instance.removeTimingsCallback(observe);
    lite = false;
    reading.value = null;
  }

  static void observe(List<FrameTiming> timings) {
    for (final t in timings) {
      add(
        math.max(
              t.buildDuration.inMicroseconds,
              t.rasterDuration.inMicroseconds,
            ) /
            1000,
      );
    }
  }

  /// Mỗi 60 khung chốt một lần. Ba lần liền quá 15 ms thì chuyển sang gọn.
  static void add(double ms) {
    _spans.add(ms);
    if (_spans.length < 60) return;
    final mean = _spans.reduce((a, b) => a + b) / _spans.length;
    reading.value = (mean, _spans.reduce(math.max));
    _spans.clear();
    _slow = mean > 15 ? _slow + 1 : 0;
    if (_slow >= 3) lite = true;
  }
}

/// Nhãn nhỏ trên sân: thời gian vẽ trung bình và lâu nhất của một khung.
class FrameTag extends StatelessWidget {
  const FrameTag({super.key});
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ListenableBuilder(
      listenable: Listenable.merge([FrameMeter.show, FrameMeter.reading]),
      builder: (context, _) {
        final r = FrameMeter.reading.value;
        if (!FrameMeter.show.value || r == null) return const SizedBox();
        return ColoredBox(
          color: const Color(0xcc0a121c),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Text(
              'Vẽ ${r.$1.toStringAsFixed(1)} ms · lâu nhất ${r.$2.round()} ms'
              '${FrameMeter.lite ? ' · gọn' : ''}',
              style: TextStyle(
                fontSize: 11,
                color: r.$1 > 11 ? GcColors.enemy : GcColors.core,
              ),
            ),
          ),
        );
      },
    ),
  );
}
