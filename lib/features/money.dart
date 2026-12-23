import 'package:flutter/services.dart';

Future<bool> openMoney([String command = '']) async {
  try {
    await const MethodChannel('petserve/app')
        .invokeMethod<void>('openMoney', command);
    return true;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

/// Mở app PetServe Z ở màn Sức khỏe. Z nổi chạy engine riêng nên phải qua Android.
Future<bool> openHealth() async {
  try {
    return await const MethodChannel('petserve/app')
            .invokeMethod<bool>('openHealth') ??
        false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
