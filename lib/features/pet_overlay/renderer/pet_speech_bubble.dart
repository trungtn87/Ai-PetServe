import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

/// Compact theme-aware speech bubble displayed above the Pet (max 2 lines).
class PetSpeechBubble extends StatelessWidget {
  const PetSpeechBubble({super.key, required this.text, this.maxWidth = 172});

  final String text;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    final fillColor = tokens.surface;
    final borderColor = tokens.borderStrong;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: fillColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor, width: 1.2),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 13,
                height: 1.3,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
        CustomPaint(
          size: const Size(14, 7),
          painter: _TailPainter(
            fillColor: fillColor,
            borderColor: borderColor,
          ),
        ),
      ],
    );
  }
}

class _TailPainter extends CustomPainter {
  const _TailPainter({required this.fillColor, required this.borderColor});

  final Color fillColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = fillColor);
    canvas.drawPath(
      path,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    // Hide the top edge so the tail merges with the bubble border.
    canvas.drawLine(
      const Offset(1.2, 0),
      Offset(size.width - 1.2, 0),
      Paint()
        ..color = fillColor
        ..strokeWidth = 2.4,
    );
  }

  @override
  bool shouldRepaint(covariant _TailPainter oldDelegate) {
    return oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor;
  }
}
