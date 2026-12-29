import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/config.dart' hide Element;
import '../core/config.dart' as config show Element;
import 'art.dart';
import 'palette.dart';
import 'steel.dart';

/// Chữ đậm có bóng dưới, dùng trên nút màu và tiêu đề lớn.
const lifted = [Shadow(color: Color(0x99000000), offset: Offset(0, 1.5))];

/// Số ván còn được thưởng đủ trong ngày của một chế độ chơi phụ.
String dailyAllowance(int left) => left > 0
    ? 'Hôm nay còn $left ván thưởng đủ'
    : 'Hết ván thưởng đủ hôm nay, mỗi ván nhận một phần ba';

/// Tấm thép bấm được, chạm vào thì lún xuống. Nhận [child] bất kỳ, giữ vùng
/// chạm ít nhất 44 điểm.
class SteelTap extends StatefulWidget {
  const SteelTap({
    super.key,
    required this.child,
    required this.onTap,
    this.colors = GcColors.steel,
    this.radius = 14,
    this.outline,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    this.tooltip,
    this.selected,
  });
  final Widget child;
  final VoidCallback? onTap;
  final List<Color> colors;
  final double radius;
  final Color? outline;
  final EdgeInsets padding;
  final String? tooltip;
  final bool? selected;

  @override
  State<SteelTap> createState() => _SteelTapState();
}

class _SteelTapState extends State<SteelTap>
    with SingleTickerProviderStateMixin {
  late final _sink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 60),
    reverseDuration: const Duration(milliseconds: 130),
  );
  bool _held = false;

  /// Chạm rất nhanh thì vẫn lún hết rồi mới nảy lên, để mắt kịp thấy.
  void _press(bool down) {
    _held = down;
    if (down) {
      _sink.forward().whenCompleteOrCancel(() {
        if (mounted && !_held) _sink.reverse();
      });
    } else if (_sink.isCompleted) {
      _sink.reverse();
    }
  }

  @override
  void dispose() {
    _sink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    final face = Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(widget.radius),
        onTap: widget.onTap,
        onTapDown: on ? (_) => _press(true) : null,
        onTapUp: on ? (_) => _press(false) : null,
        onTapCancel: on ? () => _press(false) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Padding(padding: widget.padding, child: widget.child),
        ),
      ),
    );
    final body = Semantics(
      button: true,
      enabled: on,
      selected: widget.selected,
      child: Opacity(
        opacity: on ? 1 : .5,
        child: AnimatedBuilder(
          animation: _sink,
          child: face,
          builder: (_, child) => SteelPlate(
            colors: widget.colors,
            radius: widget.radius,
            outline: widget.outline,
            press: _sink.value,
            child: child!,
          ),
        ),
      ),
    );
    return widget.tooltip == null
        ? body
        : Tooltip(message: widget.tooltip, child: body);
  }
}

/// Nút thép vừa chữ dùng trong thẻ, cùng kiểu lún với nút chính.
class SteelButton extends StatelessWidget {
  const SteelButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.colors = GcColors.amber,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
  });
  final VoidCallback? onPressed;
  final Widget child;
  final List<Color> colors;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SteelTap(
    onTap: onPressed,
    colors: colors,
    radius: 12,
    padding: padding,
    child: Center(
      widthFactor: 1,
      heightFactor: 1,
      child: DefaultTextStyle.merge(
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w800,
          color: colors.first == GcColors.amberTop
              ? GcColors.ink
              : GcColors.text,
        ),
        child: child,
      ),
    ),
  );
}

/// Nút phụ có viền thành tấm thép, cũng lún khi giữ.
final steelOutlined = OutlinedButtonThemeData(
  style: ButtonStyle(
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? GcColors.textMuted
          : GcColors.text,
    ),
    side: const WidgetStatePropertyAll(BorderSide.none),
    minimumSize: const WidgetStatePropertyAll(Size(64, 44)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    ),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    backgroundBuilder: (_, states, child) => Opacity(
      opacity: states.contains(WidgetState.disabled) ? .5 : 1,
      child: SteelPlate(
        radius: 12,
        colors: GcColors.steel,
        press: states.contains(WidgetState.pressed) ? 1 : 0,
        child: child ?? const SizedBox(),
      ),
    ),
  ),
);

/// Nút chính cuối màn. Chữ dài thì thu lại chứ không tràn.
class MainButton extends StatelessWidget {
  const MainButton(
    this.label, {
    super.key,
    required this.onTap,
    this.sub,
    this.icon,
    this.colors = GcColors.amber,
  });
  final String label;
  final String? sub;
  final IconData? icon;
  final VoidCallback? onTap;
  final List<Color> colors;

  Color get _ink =>
      colors.first == GcColors.amberTop ? GcColors.ink : GcColors.text;

  @override
  Widget build(BuildContext context) => SteelTap(
    onTap: onTap,
    colors: colors,
    radius: 13,
    child: Center(
      heightFactor: 1,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 26, color: _ink),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: sub == null
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
                if (sub case final text?)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      text,
                      maxLines: 1,
                      style: TextStyle(fontSize: 12.5, color: _ink),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Thanh trên của mọi màn ngoài trận: quay lại, tên màn, linh kiện.
class TopBar extends StatelessWidget {
  const TopBar({
    super.key,
    required this.title,
    required this.parts,
    required this.onBack,
    this.actions = const [],
  });
  final String title;
  final int parts;
  final VoidCallback onBack;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xff192d45), Color(0xff101f31)],
      ),
      border: Border(bottom: BorderSide(color: GcColors.panelBorder)),
    ),
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
    child: Row(
      children: [
        SteelTap(
          tooltip: 'Quay lại',
          onTap: onBack,
          padding: const EdgeInsets.all(8),
          child: const Icon(Icons.arrow_back_ios_new_rounded, size: 22),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 21,
                  color: GcColors.text,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SteelPlate(
          radius: 12,
          colors: const [GcColors.ink, GcColors.background],
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SizedBox(
            height: 44,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 118),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    const Icon(Icons.memory, color: GcColors.energy, size: 19),
                    const SizedBox(width: 5),
                    Text(
                      '$parts',
                      semanticsLabel: '$parts linh kiện',
                      style: gcNumbers.copyWith(
                        fontWeight: FontWeight.bold,
                        color: GcColors.energy,
                        fontSize: 17,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        for (final a in actions) ...[const SizedBox(width: 8), a],
      ],
    ),
  );
}

/// Số đỏ báo có việc làm được ngay.
class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key, this.label = 'nâng cấp mua được'});
  final int count;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(
      color: const Color(0xffcd4d39),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: GcColors.background, width: 1.5),
    ),
    child: Text(
      count > 9 ? '9+' : '$count',
      semanticsLabel: '$count $label',
      textAlign: TextAlign.center,
      textScaler: TextScaler.noScaling,
      style: const TextStyle(
        fontSize: 11.5,
        height: 1.25,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      ),
    ),
  );
}

class StarRow extends StatelessWidget {
  const StarRow(this.count, {super.key, this.size = 17});
  final int count;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$count trên 3 sao',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Icon(
            Icons.star_rounded,
            size: size,
            color: i < count ? GcColors.energy : GcColors.panelBorder,
          ),
      ],
    ),
  );
}

/// Nhãn nhỏ có nền cùng màu chữ.
class Tag extends StatelessWidget {
  const Tag(this.text, this.color, {super.key, this.icon});
  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .18),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 3),
        ],
        Flexible(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Một khung tranh đứng yên. [plain] là màu khối tròn khi thiếu tranh.
class ArtIcon extends StatelessWidget {
  const ArtIcon(
    this.frame, {
    super.key,
    this.size = 56,
    this.zoom = 1,
    this.plain = GcColors.mutation,
  });
  ArtIcon.robot(RobotType type, {super.key, this.size = 56})
    : frame = '${type.name}_0',
      zoom = 1.3,
      plain = GcColors.robot(type);
  final String frame;
  final double size, zoom;
  final Color plain;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _ArtPainter(frame, zoom, plain),
  );
}

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.frame, this.zoom, this.plain) : super(repaint: ZArt.current);
  final String frame;
  final double zoom;
  final Color plain;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final done = ZArt.current.value?.draw(
      canvas,
      frame,
      c,
      size.shortestSide * zoom,
    );
    if (done != true) {
      canvas.drawCircle(c, size.shortestSide * .3, Paint()..color = plain);
    }
  }

  @override
  bool shouldRepaint(_ArtPainter old) =>
      old.frame != frame || old.zoom != zoom || old.plain != plain;
}

/// Vòng tiến độ quanh một nút tròn.
class RingPainter extends CustomPainter {
  const RingPainter(this.value, this.color, {this.selected = false});
  final double value;
  final Color color;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.shortestSide / 2;
    if (selected) {
      canvas.drawCircle(
        c,
        r + 4,
        Paint()
          ..color = GcColors.energy.withValues(alpha: .55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }
    canvas.drawCircle(c, r, Paint()..color = GcColors.edge);
    canvas.drawCircle(
      c,
      r - 1.5,
      Paint()..color = selected ? const Color(0xff5a4a12) : GcColors.panel,
    );
    final arc = Rect.fromCircle(center: c, radius: r - 4);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = GcColors.edge;
    canvas.drawCircle(c, r - 4, line);
    if (value > 0) {
      canvas.drawArc(
        arc,
        -math.pi / 2,
        2 * math.pi * value.clamp(0, 1),
        false,
        line
          ..color = color
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(RingPainter old) =>
      old.value != value || old.color != color || old.selected != selected;
}

Tag fears(config.Element e) => Tag('Sợ ${e.label}', GcColors.element(e));

/// Một hình đứng trên sàn của khu, có quầng sáng phía sau.
class Showcase extends StatelessWidget {
  const Showcase({
    super.key,
    required this.board,
    required this.frame,
    this.glow = const Color(0x99ffa21a),
  });
  final String board, frame;
  final Color glow;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: CustomPaint(
        size: Size(
          box.maxWidth,
          math.min(box.maxWidth * .72, MediaQuery.sizeOf(context).height * .31),
        ),
        painter: _ShowcasePainter(board, frame, glow),
      ),
    ),
  );
}

class _ShowcasePainter extends CustomPainter {
  _ShowcasePainter(this.board, this.frame, this.light)
    : super(repaint: ZArt.current);
  final String board, frame;
  final Color light;

  @override
  void paint(Canvas canvas, Size size) {
    final art = ZArt.current.value, image = art?.picture(board);
    final room = Offset.zero & size;
    canvas.drawRect(room, Paint()..color = GcColors.deck);
    if (image != null) {
      final w = image.width.toDouble();
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, w * .5, w, w * size.height / size.width),
        room,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    canvas.drawRect(room, Paint()..color = const Color(0x55000814));
    final c = size.center(Offset.zero);
    if (art != null) {
      canvas.drawImageRect(
        art.glow,
        const Rect.fromLTWH(0, 0, 64, 64),
        Rect.fromCircle(center: c, radius: size.height * .75),
        Paint()
          ..blendMode = BlendMode.plus
          ..colorFilter = ColorFilter.mode(light, BlendMode.modulate),
      );
    }
    canvas.drawOval(
      Rect.fromCenter(
        center: c + Offset(0, size.height * .33),
        width: size.height * .8,
        height: size.height * .2,
      ),
      Paint()..color = const Color(0x77000000),
    );
    if (art?.draw(canvas, frame, c, size.height * 1.32) != true) {
      canvas.drawCircle(
        c,
        size.height * .3,
        Paint()..color = GcColors.amberTop,
      );
    }
  }

  @override
  bool shouldRepaint(_ShowcasePainter old) =>
      old.board != board || old.frame != frame;
}
