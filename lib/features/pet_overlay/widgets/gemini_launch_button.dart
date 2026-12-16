import 'package:material_ui/material_ui.dart';

class GeminiLaunchButton extends StatelessWidget {
  const GeminiLaunchButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Mở Gemini',
      child: Semantics(
        button: true,
        label: 'Mở Gemini',
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: const SizedBox.square(
              dimension: 34,
              child: Center(
                child: CustomPaint(
                  size: Size.square(20),
                  painter: _GeminiMarkPainter(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GeminiMarkPainter extends CustomPainter {
  const _GeminiMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final path = Path()
      ..moveTo(center.dx, 0)
      ..quadraticBezierTo(center.dx, center.dy, size.width, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, size.height)
      ..quadraticBezierTo(center.dx, center.dy, 0, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, 0)
      ..close();
    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF4285F4), Color(0xFF9B72CB), Color(0xFFD96570)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Offset.zero & size);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_GeminiMarkPainter oldDelegate) => false;
}
