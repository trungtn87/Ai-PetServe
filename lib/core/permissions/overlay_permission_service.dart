import 'package:flutter_overlay_window/flutter_overlay_window.dart';

/// Contract for checking and requesting Android system overlay permission.
abstract interface class OverlayPermissionService {
  Future<bool> isGranted();

  Future<bool> request();
}

/// [OverlayPermissionService] backed by `flutter_overlay_window`.
class FlutterOverlayPermissionService implements OverlayPermissionService {
  const FlutterOverlayPermissionService();

  @override
  Future<bool> isGranted() {
    return FlutterOverlayWindow.isPermissionGranted();
  }

  @override
  Future<bool> request() async {
    final result = await FlutterOverlayWindow.requestPermission();
    return result ?? false;
  }
}
