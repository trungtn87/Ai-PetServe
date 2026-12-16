import 'dart:convert';

import 'package:flutter/services.dart';

/// Một nút bấm được trên màn hình app ở trạm. [x], [y] là tâm nút theo tỉ lệ 0..1.
class ScreenButton {
  const ScreenButton({required this.text, required this.x, required this.y});

  final String text;
  final double x;
  final double y;

  Map<String, Object?> toJson() => <String, Object?>{'text': text, 'x': x, 'y': y};

  static ScreenButton? fromJson(Object? json) {
    if (json is! Map) return null;
    final text = json['text'];
    final x = json['x'];
    final y = json['y'];
    if (text is! String || text.isEmpty || x is! num || y is! num) return null;
    return ScreenButton(text: text, x: x.toDouble(), y: y.toDouble());
  }
}

/// Ảnh chụp màn hình app ở trạm, kèm các nút đọc được.
class ScreenFrame {
  const ScreenFrame({required this.jpeg, required this.width, required this.height, required this.buttons, required this.at});

  final Uint8List jpeg;
  final int width;
  final int height;
  final List<ScreenButton> buttons;
  final int at;

  Map<String, Object?> toJson() => <String, Object?>{
        'jpeg': base64Encode(jpeg),
        'width': width,
        'height': height,
        'buttons': <Object?>[for (final b in buttons) b.toJson()],
        'at': at,
      };

  static ScreenFrame? fromJson(Object? json) {
    if (json is! Map) return null;
    final jpeg = json['jpeg'];
    final width = json['width'];
    final height = json['height'];
    final at = json['at'];
    final buttons = json['buttons'];
    if (jpeg is! String || width is! int || height is! int || at is! int || width <= 0 || height <= 0) return null;
    try {
      return ScreenFrame(
        jpeg: base64Decode(jpeg),
        width: width,
        height: height,
        at: at,
        buttons: <ScreenButton>[
          if (buttons is List)
            for (final b in buttons)
              if (ScreenButton.fromJson(b) case final ScreenButton button) button,
        ],
      );
    } on FormatException {
      return null;
    }
  }
}

/// Ảnh chụp thô từ máy.
class ScreenCapture {
  const ScreenCapture({required this.jpeg, required this.width, required this.height});

  final Uint8List jpeg;
  final int width;
  final int height;
}

/// Phần máy của trạm cho R2. Mỗi hàm trả về mã lỗi (chuỗi) hoặc null khi làm được.
/// Mã lỗi: OFF, LOCKED, OTHER_APP, NOT_INSTALLED, NO_BUTTON, OLD_ANDROID, BUSY, BAD_POINT, FAILED.
abstract class ScreenControlPlatform {
  Future<bool> isEnabled();
  Future<void> openSettings();
  Future<String?> openApp(String package);
  Future<(ScreenCapture?, String?)> capture(String package);
  Future<(List<ScreenButton>, String?)> buttons(String package);
  Future<String?> tap(String package, double x, double y);
  Future<String?> press(String package, String text);
}

class AndroidScreenControlPlatform implements ScreenControlPlatform {
  const AndroidScreenControlPlatform();

  static const MethodChannel _channel = MethodChannel('petserve/station');

  /// Ảnh rộng tối đa 720 điểm, JPEG chất lượng 60: đủ đọc chữ, nhẹ khi đi qua Tailscale.
  static const int maxWidth = 720;
  static const int quality = 60;

  Future<Map<String, Object?>> _call(String method, Map<String, Object?> args) async {
    try {
      return await _channel.invokeMapMethod<String, Object?>(method, args) ?? const <String, Object?>{'ok': false, 'code': 'FAILED'};
    } on PlatformException {
      return const <String, Object?>{'ok': false, 'code': 'FAILED'};
    } on MissingPluginException {
      return const <String, Object?>{'ok': false, 'code': 'FAILED'};
    }
  }

  static String? _code(Map<String, Object?> map) => map['ok'] == true ? null : (map['code'] as String? ?? 'FAILED');

  @override
  Future<bool> isEnabled() async => await _channel.invokeMethod<bool>('screenEnabled') ?? false;

  @override
  Future<void> openSettings() => _channel.invokeMethod<bool>('openScreenSettings');

  @override
  Future<String?> openApp(String package) async => _code(await _call('screenOpen', <String, Object?>{'package': package}));

  @override
  Future<(ScreenCapture?, String?)> capture(String package) async {
    final map = await _call('screenShot', <String, Object?>{'package': package, 'maxWidth': maxWidth, 'quality': quality});
    final code = _code(map);
    if (code != null) return (null, code);
    final jpeg = map['jpeg'];
    final width = map['width'];
    final height = map['height'];
    if (jpeg is! Uint8List || width is! int || height is! int) return (null, 'FAILED');
    return (ScreenCapture(jpeg: jpeg, width: width, height: height), null);
  }

  @override
  Future<(List<ScreenButton>, String?)> buttons(String package) async {
    final map = await _call('screenButtons', <String, Object?>{'package': package});
    final code = _code(map);
    if (code != null) return (const <ScreenButton>[], code);
    final list = map['buttons'];
    return (
      <ScreenButton>[
        if (list is List)
          for (final b in list)
            if (ScreenButton.fromJson(b) case final ScreenButton button) button,
      ],
      null,
    );
  }

  @override
  Future<String?> tap(String package, double x, double y) async =>
      _code(await _call('screenTap', <String, Object?>{'package': package, 'x': x, 'y': y}));

  @override
  Future<String?> press(String package, String text) async =>
      _code(await _call('screenPress', <String, Object?>{'package': package, 'text': text}));
}
