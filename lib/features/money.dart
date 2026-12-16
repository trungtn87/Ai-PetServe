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
