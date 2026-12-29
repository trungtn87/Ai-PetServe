import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/bosses.dart';
import 'boss_look.dart';
import 'palette.dart';
import 'steel.dart';

typedef TowerShare = ({
  Widget icon,
  String label,
  String value,
  int? share,
  Color color,
});
typedef Reward = ({
  IconData icon,
  String text,
  String label,
  Color color,
  int? count,
});

/// Dòng thưởng lõi trùm ở màn kết quả.
Reward coreReward(BossKind kind, {int count = 1}) => (
  icon: Icons.hexagon,
  text: '$count lõi ${kind.label}',
  label: kind == BossKind.queen ? 'Dùng để ghép tháp' : 'Mở máy hoặc ghép tháp',
  color: kind.color,
  count: null,
);

/// Phần đầu màn kết quả: sao rơi từng cái, tia sáng quay, thưởng đếm lên.
class ResultHeader extends StatefulWidget {
  const ResultHeader({
    super.key,
    required this.won,
    required this.place,
    this.stars = 0,
    this.badge,
    this.title,
    required this.rewards,
    required this.still,
  });
  final bool won, still;
  final String place;
  final int stars;

  /// Hình thay cho hàng sao ở chế độ không chấm sao.
  final Widget? badge;

  /// Dòng lớn thay cho Chiến thắng hoặc Thất bại.
  final String? title;
  final List<Reward> rewards;

  @override
  State<ResultHeader> createState() => _ResultHeaderState();
}

class _ResultHeaderState extends State<ResultHeader>
    with SingleTickerProviderStateMixin {
  late final play = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.still || MediaQuery.disableAnimationsOf(context)) {
      play.value = 1;
    } else if (play.isDismissed) {
      play.forward();
    }
  }

  @override
  void dispose() {
    play.dispose();
    super.dispose();
  }

  double _part(double from, double to) =>
      ((play.value - from) / (to - from)).clamp(0, 1);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: play,
    builder: (context, _) => Column(
      children: [
        SizedBox(
          height: 132,
          width: double.infinity,
          child: CustomPaint(
            painter: widget.won ? _RayPainter(play.value) : null,
            child: widget.badge != null
                ? Center(child: widget.badge)
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final (i, order) in const [0, 1, 2].indexed)
                        _star(i, order),
                    ],
                  ),
          ),
        ),
        Text(
          widget.title ?? (widget.won ? 'Chiến thắng' : 'Thất bại'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 36,
            height: 1.15,
            fontWeight: FontWeight.w800,
            color: widget.won
                ? GcColors.energy
                : widget.title != null
                ? GcColors.text
                : GcColors.enemy,
            shadows: const [
              Shadow(color: Color(0xff080b10), offset: Offset(0, 3)),
            ],
          ),
        ),
        Text(widget.place, style: const TextStyle(color: GcColors.textMuted)),
        if (widget.rewards.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [for (final r in widget.rewards) _reward(r)],
          ),
        ],
      ],
    ),
  );

  Widget _star(int i, int order) {
    final lit = i < widget.stars;
    final t = _part(.12 + order * .2, .28 + order * .2);
    final size = i == 1 ? 92.0 : 72.0;
    return Padding(
      padding: EdgeInsets.only(bottom: i == 1 ? 18 : 0),
      child: Stack(
        children: [
          _shape(size, const Color(0xff35404d)),
          if (lit && t > 0)
            Transform.scale(
              scale: 1 + .6 * (1 - Curves.easeOut.transform(t)),
              child: Opacity(
                opacity: math.min(1, t * 2),
                child: _shape(size, GcColors.energy),
              ),
            ),
        ],
      ),
    );
  }

  Widget _shape(double size, Color color) => Icon(
    Icons.star_rounded,
    size: size,
    color: color,
    shadows: const [Shadow(color: Color(0xff3a2500), offset: Offset(0, 4))],
  );

  Widget _reward(Reward r) {
    final count = r.count;
    final text = count == null
        ? r.text
        : '+${(count * Curves.easeOut.transform(_part(.6, 1))).round()} ${r.text}';
    return SteelPlate(
      radius: 12,
      outline: r.color.withValues(alpha: .53),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(r.icon, size: 20, color: r.color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: gcNumbers.copyWith(
                    fontSize: count == null ? 14 : 18,
                    fontWeight: FontWeight.w800,
                    color: r.color,
                  ),
                ),
              ),
            ],
          ),
          if (r.label.isNotEmpty)
            Text(
              r.label,
              style: const TextStyle(fontSize: 12, color: GcColors.textMuted),
            ),
        ],
      ),
    );
  }
}

/// Phần đóng góp của từng tháp trong trận.
class ShareRow extends StatelessWidget {
  const ShareRow(this.share, {super.key});
  final TowerShare share;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        share.icon,
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                share.label,
                style: TextStyle(
                  color: share.color,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (share.share case final n?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: LinearProgressIndicator(
                    value: n / 100,
                    minHeight: 9,
                    color: share.color,
                    backgroundColor: GcColors.background,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              Text(share.value, style: const TextStyle(fontSize: 12.5)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _RayPainter extends CustomPainter {
  _RayPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height * .62);
    final reach = size.width * .5;
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          GcColors.energy.withValues(alpha: .32 * math.min(1, t * 3)),
          GcColors.energy.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: c, radius: reach));
    final path = Path();
    for (var i = 0; i < 14; i++) {
      final a = i * 2 * math.pi / 14 + t * .35;
      path
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + math.cos(a) * reach, c.dy + math.sin(a) * reach)
        ..lineTo(
          c.dx + math.cos(a + .2) * reach,
          c.dy + math.sin(a + .2) * reach,
        )
        ..close();
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_RayPainter old) => old.t != t;
}
