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

/// Z nổi chạy engine riêng nên phải mở màn trong app chính qua Android.
Future<bool> openHealth() => _openScreen('openHealth');
Future<bool> openZDef() => _openScreen('openZDef');

Future<bool> _openScreen(String method) async {
  try {
    return await const MethodChannel('petserve/app')
            .invokeMethod<bool>(method) ??
        false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
