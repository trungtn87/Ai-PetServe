import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

typedef _Frame = ({String sheet, Rect source, Offset offset, Size size});

class _Current extends ValueNotifier<ZArt?> {
  _Current() : super(null);
  void ping() => notifyListeners();
}

/// Tranh của trận đánh, chia tấm nhỏ theo từng loài quái, từng tháp và từng
/// khu. Tấm nào cần mới giải nén, rời trận thì trả bộ nhớ. Thiếu hoặc hỏng
/// tấm nào thì phần đó tự lùi về hình đơn giản, trận không dừng.
class ZArt {
  ZArt._(this._bundle, this._frames, this.glow, this._pinned);

  final AssetBundle _bundle;
  final Map<String, _Frame> _frames;
  final _images = <String, ui.Image>{};
  final _loading = <String, Future<void>>{};
  final _failed = <String>{};
  final bool _pinned;
  bool _closed = false;

  /// Đốm sáng trắng mờ dần, nhuộm màu lúc vẽ để không tạo gradient mỗi khung.
  final ui.Image glow;

  /// Tấm luôn giữ khi còn ở trong Z def: tháp cấp thấp, lõi Z, khối và rãnh.
  static const base = 'base';

  /// Lửa, khói, sét, băng của mọi đòn đánh. Trận nào cũng cần nên luôn giữ.
  static const effects = 'fx';

  static final _current = _Current();
  static ValueListenable<ZArt?> get current => _current;
  static int _users = 0;
  static Future<void>? _opening;
  static Object? _owner;
  static Set<String> _focus = const {};

  /// Mở mục lục và tấm nền tảng khi vào Z def, trả bộ nhớ khi màn cuối đóng.
  /// [all] nạp sẵn mọi tấm, chỉ dùng cho test chụp ảnh.
  static Future<void> open({AssetBundle? bundle, bool all = false}) {
    _users++;
    if (_current.value != null) return Future.value();
    return _opening ??= _load(bundle ?? rootBundle, all).then((art) {
      _opening = null;
      if (_users > 0) {
        _current.value = art;
        for (final name in _focus) {
          unawaited(art._fetch(name));
        }
      } else {
        art._dispose();
      }
    });
  }

  static void close() {
    _users = math.max(0, _users - 1);
    if (_users > 0) return;
    final art = _current.value;
    _current.value = null;
    art?._dispose();
  }

  /// Trận của [owner] cần các tấm này. Tấm khác được trả bộ nhớ.
  static void focus(Object owner, Set<String> sheets) {
    _owner = owner;
    _focus = sheets;
    _current.value?._keep(sheets);
  }

  // Mượn thêm tranh khi mở Chỉ huy trên màn hiện tại.
  static void Function() supplement(Set<String> extra) {
    final owner = _owner, previous = _focus;
    _focus = {...previous, ...extra};
    _current.value?._keep(_focus);
    return () {
      if (_owner != owner) return;
      _focus = previous;
      _current.value?._keep(previous);
    };
  }

  /// Màn trận đóng lại. Trận mới đã nhận chỗ thì giữ nguyên tấm của trận mới.
  static void release(Object owner) {
    if (_owner != owner) return;
    _owner = null;
    _focus = const {};
    _current.value?._keep(const {});
  }

  /// Còn tấm nào của trận đang giải nén không.
  bool get busy => _focus.any(_loading.containsKey);

  void _keep(Set<String> sheets) {
    if (_pinned) return;
    for (final name in [..._images.keys]) {
      if (name != base && name != effects && !sheets.contains(name)) {
        _images.remove(name)!.dispose();
      }
    }
    for (final name in sheets) {
      unawaited(_fetch(name));
    }
  }

  void _dispose() {
    _closed = true;
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
    glow.dispose();
  }

  static Future<ZArt> _load(AssetBundle bundle, bool all) async {
    final frames = <String, _Frame>{};
    final names = <String>{base};
    try {
      final index = jsonDecode(
        await bundle.loadString('packages/z_def/assets/art/index.json'),
      ) as Map<String, dynamic>;
      try {
        index.addAll(
          jsonDecode(
            await bundle.loadString('packages/z_def/assets/herds/index.json'),
          ) as Map<String, dynamic>,
        );
      } catch (e) {
        debugPrint('Z def thiếu mục lục quái theo khu: ${e.runtimeType}');
      }
      for (final sheet in index.entries) {
        names.add(sheet.key);
        for (final e in (sheet.value as Map<String, dynamic>).entries) {
          final v = [for (final n in e.value as List) (n as num).toDouble()];
          frames[e.key] = (
            sheet: sheet.key,
            source: Rect.fromLTWH(v[0], v[1], v[2], v[3]),
            offset: Offset(v[4], v[5]),
            size: Size(v[6], v[7]),
          );
        }
      }
    } catch (e) {
      debugPrint('Z def lỗi mục lục tranh: ${e.runtimeType}');
    }
    final art = ZArt._(bundle, frames, _glow(), all);
    await Future.wait([
      for (final name in all ? names : {base, effects}) art._fetch(name),
    ]);
    return art;
  }

  Future<void> _fetch(String name) {
    if (_closed || _images.containsKey(name) || _failed.contains(name)) {
      return Future.value();
    }
    return _loading[name] ??= () async {
      ui.Image? image;
      try {
        final folder = name.startsWith('herd_') ? 'herds' : 'art';
        final data = await _bundle.load(
          'packages/z_def/assets/$folder/$name.webp',
        );
        final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
        image = (await codec.getNextFrame()).image;
        codec.dispose();
      } catch (e) {
        _failed.add(name);
        debugPrint('Z def thiếu tranh $name: ${e.runtimeType}');
      }
      unawaited(_loading.remove(name));
      if (_closed) {
        image?.dispose();
        return;
      }
      if (image != null) _images[name] = image;
      if (_current.value == this) _current.ping();
    }();
  }

  /// Tấm nguyên khổ như sàn của một khu; null khi chưa nạp xong hoặc hỏng.
  ui.Image? picture(String name) {
    final image = _images[name];
    if (image == null) unawaited(_fetch(name));
    return image;
  }

  bool failed(String name) => _failed.contains(name);
  bool loaded(String name) => _images.containsKey(name);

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

  Iterable<String> get frames => _frames.keys;
  bool has(String name) => _frames.containsKey(name);

  /// Khung có trong mục lục và tấm của nó đã nạp; chưa nạp thì bắt đầu nạp.
  bool ready(String name) {
    final f = _frames[name];
    return f != null && picture(f.sheet) != null;
  }

  /// Vẽ khung [name] vào ô vuông rộng [width] có tâm [center]. Trả về false
  /// khi thiếu khung hoặc tấm chưa nạp xong để nơi gọi vẽ hình thay thế.
  bool draw(
    Canvas canvas,
    String name,
    Offset center,
    double width, {
    Paint? paint,
  }) {
    final f = _frames[name];
    if (f == null) return false;
    final sheet = picture(f.sheet);
    if (sheet == null) return false;
    final k = width / f.size.width;
    final origin = center - Offset(f.size.width, f.size.height) * (k / 2);
    canvas.drawImageRect(
      sheet,
      f.source,
      (origin + f.offset * k) & (f.source.size * k),
      paint ?? _plain,
    );
    return true;
  }

  /// Vẽ một hình mà phần trên [pivot] xô ngang theo [lean] và nén còn [press],
  /// phần dưới đứng yên. Dùng cho tháp nghiêng về mục tiêu trên bệ cố định.
  bool leaning(
    Canvas canvas,
    String name,
    Offset center,
    double width, {
    required double lean,
    double press = 1,
    double pivot = .64,
    Paint? paint,
  }) {
    final f = _frames[name];
    if (f == null) return false;
    final sheet = picture(f.sheet);
    if (sheet == null) return false;
    final k = width / f.size.width;
    final to =
            (center -
                Offset(f.size.width, f.size.height) * (k / 2) +
                f.offset * k) &
            (f.source.size * k),
        ink = paint ?? _plain;
    final cut = (f.size.height * pivot - f.offset.dy).clamp(
      1.0,
      f.source.height - 1,
    );
    final y = to.top + cut * k;
    canvas.drawImageRect(
      sheet,
      Rect.fromLTRB(
        f.source.left,
        f.source.top + cut,
        f.source.right,
        f.source.bottom,
      ),
      Rect.fromLTRB(to.left, y, to.right, to.bottom),
      ink,
    );
    canvas
      ..save()
      ..transform(
        (Matrix4.identity()
              ..setEntry(0, 1, -lean)
              ..setEntry(0, 3, lean * y)
              ..setEntry(1, 1, press)
              ..setEntry(1, 3, y - press * y))
            .storage,
      )
      // Lấn xuống một điểm ảnh để chỗ nối không hở.
      ..drawImageRect(
        sheet,
        Rect.fromLTRB(
          f.source.left,
          f.source.top,
          f.source.right,
          f.source.top + cut + 1,
        ),
        Rect.fromLTRB(to.left, to.top, to.right, y + k),
        ink,
      )
      ..restore();
    return true;
  }

  Paint _ink(Color? tint, bool plus, double alpha) {
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if (plus) paint.blendMode = BlendMode.plus;
    if (tint == null) {
      paint.color = Color.fromRGBO(255, 255, 255, alpha.clamp(0, 1));
    } else {
      paint.colorFilter = ColorFilter.mode(
        tint.withValues(alpha: (tint.a * alpha).clamp(0, 1)),
        BlendMode.modulate,
      );
    }
    return paint;
  }

  /// Dán một hình hiệu ứng, xoay [turn] và nhuộm [tint]. [plus] cộng sáng vào
  /// phần đã vẽ. [flat] nhỏ hơn 1 thì hình nằm bẹp xuống sàn.
  bool sprite(
    Canvas canvas,
    String name,
    Offset center,
    double width, {
    double turn = 0,
    double flat = 1,
    double alpha = 1,
    bool plus = false,
    Color? tint,
  }) {
    final f = _frames[name];
    final sheet = f == null ? null : picture(f.sheet);
    if (f == null || sheet == null) return false;
    if (alpha <= 0 || width <= 0) return true;
    final k = width / f.size.width;
    final box =
        (Offset(f.size.width, f.size.height) * (-k / 2) + f.offset * k) &
        (f.source.size * k);
    final paint = _ink(tint, plus, alpha);
    if (turn == 0 && flat == 1) {
      canvas.drawImageRect(sheet, f.source, box.shift(center), paint);
      return true;
    }
    canvas
      ..save()
      ..transform(_turned(center, turn, flat))
      ..drawImageRect(sheet, f.source, box, paint)
      ..restore();
    return true;
  }

  static Float64List _turned(Offset at, double turn, [double flat = 1]) {
    final c = math.cos(turn), s = math.sin(turn);
    return Float64List(16)
      ..[0] = c
      ..[1] = s * flat
      ..[4] = -s
      ..[5] = c * flat
      ..[10] = 1
      ..[12] = at.dx
      ..[13] = at.dy
      ..[15] = 1;
  }

  /// Vẽ một lượt nhiều bản của cùng một dải hình, cùng cỡ và màu. Mỗi chỗ là
  /// đầu bên phải của dải và hướng của nó.
  bool swarm(
    Canvas canvas,
    String name,
    Iterable<(Offset, double)> heads,
    double length,
    Color tint,
  ) {
    final f = _frames[name];
    final sheet = f == null ? null : picture(f.sheet);
    if (f == null || sheet == null) return false;
    final places = [
      for (final (p, way) in heads)
        RSTransform.fromComponents(
          rotation: way,
          scale: length / f.size.width,
          anchorX: f.size.width - f.offset.dx,
          anchorY: f.size.height / 2 - f.offset.dy,
          translateX: p.dx,
          translateY: p.dy,
        ),
    ];
    if (places.isEmpty) return true;
    canvas.drawAtlas(
      sheet,
      places,
      List.filled(places.length, f.source),
      null,
      null,
      null,
      _ink(tint, true, 1),
    );
    return true;
  }

  /// Kéo một dải hình từ [from] tới [to], dày [width], luôn cộng sáng.
  bool strip(
    Canvas canvas,
    String name,
    Offset from,
    Offset to,
    double width,
    Color tint, {
    double alpha = 1,
  }) {
    final f = _frames[name];
    final sheet = f == null ? null : picture(f.sheet);
    if (f == null || sheet == null) return false;
    final way = to - from, length = way.distance;
    if (alpha <= 0 || length < 1) return true;
    final kx = length / f.size.width, ky = width / f.size.height;
    canvas
      ..save()
      ..transform(_turned(from, way.direction))
      ..drawImageRect(
        sheet,
        f.source,
        Rect.fromLTWH(
          f.offset.dx * kx,
          f.offset.dy * ky - width / 2,
          f.source.width * kx,
          f.source.height * ky,
        ),
        _ink(tint, true, alpha),
      )
      ..restore();
    return true;
  }

  static final _plain = Paint()..filterQuality = FilterQuality.medium;
}
