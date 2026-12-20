import 'dart:io';

import 'package:flutter/services.dart';

/// Phần Android của Trạm ở nhà: dịch vụ giữ máy thức và xin bỏ tiết kiệm pin.
class StationPlatform {
  const StationPlatform();

  static const MethodChannel _channel = MethodChannel('petserve/station');

  bool get supported => Platform.isAndroid;

  Future<void> startKeepAlive() async {
    if (supported) await _channel.invokeMethod<bool>('start');
  }

  Future<void> stopKeepAlive() async {
    if (supported) await _channel.invokeMethod<bool>('stop');
  }

  Future<bool> isKeepAliveRunning() async =>
      supported && (await _channel.invokeMethod<bool>('isRunning') ?? false);

  /// Z mini: Owner đã bật trạm và chưa tắt, nên mở app hay khởi động máy thì chạy lại trạm.
  /// PetServe Z chưa có lệnh này thì trả về false.
  Future<bool> wantsAutostart() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('autostart') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> isIgnoringBatteryOptimizations() async =>
      supported && (await _channel.invokeMethod<bool>('isIgnoringBatteryOptimizations') ?? false);

  Future<void> requestIgnoreBatteryOptimizations() async {
    if (supported) await _channel.invokeMethod<bool>('requestIgnoreBatteryOptimizations');
  }
}

/// Địa chỉ Tailscale nằm trong dải 100.64.0.0/10.
bool isTailscaleAddress(String address) {
  final parts = address.split('.');
  if (parts.length != 4) return false;
  for (final part in parts) {
    final value = int.tryParse(part, radix: 10);
    if (value == null || value < 0 || value > 255 || value.toString() != part) return false;
  }
  final second = int.parse(parts[1]);
  return parts[0] == '100' && second >= 64 && second <= 127;
}

/// Tìm địa chỉ Tailscale của điện thoại này. Null nếu Tailscale chưa bật.
Future<String?> findTailscaleAddress() async {
  try {
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    for (final nic in interfaces) {
      for (final address in nic.addresses) {
        if (isTailscaleAddress(address.address)) return address.address;
      }
    }
  } on Object {
    return null;
  }
  return null;
}
