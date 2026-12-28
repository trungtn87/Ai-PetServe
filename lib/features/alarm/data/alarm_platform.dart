import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AlarmPlatform {
  AlarmPlatform({MethodChannel? channel})
    : channel = channel ?? const MethodChannel('com.petserve/alarm') {
    this.channel.setMethodCallHandler((call) async {
      if (call.method == 'onCountdownChanged') {
        _countdowns.add(null);
        return;
      }
      if (call.arguments is Map) {
        _events.add(Map<String, dynamic>.from(call.arguments as Map));
      }
    });
  }
  static final instance = AlarmPlatform();
  final MethodChannel channel;
  final _countdowns = StreamController<void>.broadcast();
  Stream<void> get countdownChanges => _countdowns.stream;
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get events => _events.stream;
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<T?> invoke<T>(String method, [Map<String, dynamic>? args]) =>
      channel.invokeMethod<T>(method, args);
  Future<Map<String, dynamic>?> active() async {
    final value = await invoke<Map>('getActiveAlarm');
    return value == null ? null : Map<String, dynamic>.from(value);
  }

  Future<List<Map<String, dynamic>>> list() async =>
      (await invoke<List>('listAlarms') ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
  Future<Map<String, bool>> permissions() async => Map<String, bool>.from(
    await invoke<Map>('checkRequiredPermissions') ?? {},
  );
}
