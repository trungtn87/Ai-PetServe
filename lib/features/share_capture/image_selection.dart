import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

class ImageSelection extends StatefulWidget {
  const ImageSelection({
    super.key,
    required this.bytes,
    required this.aspect,
    required this.selection,
    required this.onChanged,
  });
  final Uint8List bytes;
  final double aspect;
  final Rect selection;
  final ValueChanged<Rect>? onChanged;
  @override
  State<ImageSelection> createState() => _ImageSelectionState();
}

class _ImageSelectionState extends State<ImageSelection> {
  int? _pointer;
  Offset? _anchor;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = math.min(
        box.maxWidth,
        MediaQuery.sizeOf(context).height * .50 * widget.aspect,
      );
      final height = width / widget.aspect;
      Offset point(Offset p) =>
          Offset((p.dx / width).clamp(0, 1), (p.dy / height).clamp(0, 1));
      final r = widget.selection;
      final rect = Rect.fromLTRB(
        r.left * width,
        r.top * height,
        r.right * width,
        r.bottom * height,
      );
      return Center(
        // Keep vertical drags inside the photo out of the parent scroll view.
        child: RawGestureDetector(
          gestures: {
            EagerGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                  EagerGestureRecognizer.new,
                  (_) {},
                ),
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) {
              if (_pointer != null || widget.onChanged == null) return;
              _pointer = event.pointer;
              _anchor = point(event.localPosition);
              widget.onChanged!(Rect.zero);
            },
            onPointerMove: (event) {
              if (event.pointer != _pointer || widget.onChanged == null) return;
              final selection = Rect.fromPoints(
                _anchor!,
                point(event.localPosition),
              );
              widget.onChanged!(
                selection.width * width >= 6 && selection.height * height >= 6
                    ? selection
                    : Rect.zero,
              );
            },
            onPointerUp: (event) {
              if (event.pointer == _pointer) _pointer = null;
            },
            onPointerCancel: (event) {
              if (event.pointer == _pointer) {
                _pointer = null;
                widget.onChanged?.call(Rect.zero);
              }
            },
            child: SizedBox(
              width: width,
              height: height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(
                    widget.bytes,
                    fit: BoxFit.fill,
                    gaplessPlayback: true,
                    semanticLabel: 'Ảnh trước khi đọc',
                  ),
                  if (!rect.isEmpty)
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _SelectionPainter(
                          rect,
                          Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _SelectionPainter extends CustomPainter {
  const _SelectionPainter(this.rect, this.color);
  final Rect rect;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(rect),
      Paint()..color = const Color(0x88000000),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_SelectionPainter old) =>
      old.rect != rect || old.color != color;
}
