import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

typedef _Frame = ({ui.Image sheet, Rect source, Offset offset, Size size});

/// Tranh của trận đánh. Thiếu hoặc hỏng tấm nào thì phần đó tự lùi về hình
/// vẽ đơn giản, trận không dừng.
class ZArt {
  ZArt._(this._frames, this.board, this.glow, this._sheets);

  final Map<String, _Frame> _frames;
  final List<ui.Image> _sheets;
  final ui.Image? board;

  /// Đốm sáng trắng mờ dần, nhuộm màu lúc vẽ để không tạo gradient mỗi khung.
  final ui.Image glow;

  static final current = ValueNotifier<ZArt?>(null);
  static const sheets = ['mobs_a', 'mobs_b', 'towers'];
  static int _users = 0;
  static Future<void>? _opening;

  /// Giải nén tranh khi vào Z def, trả bộ nhớ khi màn cuối cùng đóng lại.
  static Future<void> open([AssetBundle? bundle]) {
    _users++;
    if (current.value != null) return Future.value();
    return _opening ??= _load(bundle ?? rootBundle).then((art) {
      _opening = null;
      if (_users > 0) {
        current.value = art;
      } else {
        art._dispose();
      }
    });
  }

  static void close() {
    _users = math.max(0, _users - 1);
    if (_users > 0) return;
    final art = current.value;
    current.value = null;
    art?._dispose();
  }

  void _dispose() {
    for (final s in _sheets) {
      s.dispose();
    }
    board?.dispose();
    glow.dispose();
  }

  static Future<ZArt> _load(AssetBundle bundle) async {
    Future<ui.Image?> image(String name) async {
      try {
        final data = await bundle.load('packages/z_def/assets/art/$name.webp');
        final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
        final frame = await codec.getNextFrame();
        codec.dispose();
        return frame.image;
      } catch (e) {
        debugPrint('Z def thiếu tranh $name: ${e.runtimeType}');
        return null;
      }
    }

    final frames = <String, _Frame>{};
    final loaded = <ui.Image>[];
    await Future.wait([
      for (final name in sheets)
        () async {
          final sheet = await image(name);
          if (sheet == null) return;
          loaded.add(sheet);
          try {
            final index = jsonDecode(
              await bundle.loadString('packages/z_def/assets/art/$name.json'),
            ) as Map<String, dynamic>;
            for (final e in index.entries) {
              final v = (e.value as List).cast<num>();
              frames[e.key] = (
                sheet: sheet,
                source: Rect.fromLTWH(
                  v[0].toDouble(),
                  v[1].toDouble(),
                  v[2].toDouble(),
                  v[3].toDouble(),
                ),
                offset: Offset(v[4].toDouble(), v[5].toDouble()),
                size: Size(v[6].toDouble(), v[7].toDouble()),
              );
            }
          } catch (e) {
            debugPrint('Z def lỗi chỉ mục $name: ${e.runtimeType}');
          }
        }(),
    ]);
    return ZArt._(frames, await image('board'), _glow(), loaded);
  }

  static ui.Image _glow() {
    final recorder = ui.PictureRecorder();
    const center = Offset(32, 32);
    Canvas(recorder).drawCircle(
      center,
      32,
      Paint()
        ..shader = ui.Gradient.radial(center, 32, const [
          Color(0xffffffff),
          Color(0x00ffffff),
        ]),
    );
    final picture = recorder.endRecording();
    final image = picture.toImageSync(64, 64);
    picture.dispose();
    return image;
  }

  bool has(String name) => _frames.containsKey(name);

  /// Vẽ khung [name] vào ô vuông rộng [width] có tâm [center]. Trả về false
  /// khi thiếu khung để nơi gọi vẽ hình thay thế.
  bool draw(
    Canvas canvas,
    String name,
    Offset center,
    double width, {
    Paint? paint,
  }) {
    final f = _frames[name];
    if (f == null) return false;
    final k = width / f.size.width;
    final origin = center - Offset(f.size.width, f.size.height) * (k / 2);
    canvas.drawImageRect(
      f.sheet,
      f.source,
      (origin + f.offset * k) & (f.source.size * k),
      paint ?? _plain,
    );
    return true;
  }

  static final _plain = Paint()..filterQuality = FilterQuality.medium;
}
