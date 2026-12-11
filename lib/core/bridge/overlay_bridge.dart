import 'dart:async';
import 'dart:convert';

import 'package:flutter_overlay_window/flutter_overlay_window.dart';

import 'overlay_message.dart';

/// Contract for bidirectional communication between the main app and overlay.
abstract interface class OverlayBridge {
  Stream<OverlayMessage> get messages;

  Future<void> send(OverlayMessage message);

  Future<void> dispose();
}

/// [OverlayBridge] implementation backed by `flutter_overlay_window`.
class FlutterOverlayBridge implements OverlayBridge {
  FlutterOverlayBridge() {
    _subscription = FlutterOverlayWindow.overlayListener.listen((
      dynamic rawData,
    ) {
      final json = _decode(rawData);
      if (json != null) {
        _controller.add(OverlayMessage.fromJson(json));
      }
    }, onError: _controller.addError);
  }

  /// Accepts both JSON strings and raw maps.
  static Map<String, dynamic>? _decode(dynamic raw) {
    try {
      if (raw is String) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } else if (raw is Map) {
        return Map<String, dynamic>.from(raw);
      }
    } catch (_) {}
    return null;
  }

  final StreamController<OverlayMessage> _controller =
      StreamController<OverlayMessage>.broadcast();
  StreamSubscription<dynamic>? _subscription;

  @override
  Stream<OverlayMessage> get messages => _controller.stream;

  @override
  Future<void> send(OverlayMessage message) async {
    // JSON string is the most stable payload across both isolates.
    await FlutterOverlayWindow.shareData(jsonEncode(message.toJson()));
  }

  @override
  Future<void> dispose() async {
    await _subscription?.cancel();
    await _controller.close();
  }
}
