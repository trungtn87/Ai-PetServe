import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../alarm/data/alarm_storage.dart';
import '../personal_memory/note_store.dart';
import '../pet_overlay/pet_menu_items.dart';
import '../pet_overlay/voice_input.dart';

enum MemoryGroup {
  alarms(
    'Báo thức',
    'Lịch chép về sẽ tắt. Kiểm tra giờ và quyền trước khi bật.',
  ),
  tasks(
    'Công việc và lịch nhắc',
    'Z sẽ đăng ký lại các lời nhắc. Hãy kiểm tra quyền thông báo và giờ hẹn.',
  ),
  words('Tiến độ từ vựng', 'Chỉ lấy tiến độ học, không chép phiên báo thức.'),
  settings(
    'Cài đặt cá nhân',
    'Giao diện, menu pet, giọng đọc và mục tiêu bước chân. Mở lại Z sau khi chép.',
  ),
  notes(
    'Ghi chú riêng',
    'Chỉ lưu bản mã trên Drive. Giữ mật khẩu để dùng trên máy khác.',
  );

  const MemoryGroup(this.label, this.info);
  final String label, info;
  String get filename => 'z-$name.v1.json';
  int count(Map data) => this == settings
      ? data.length
      : (data[this == tasks ? 'tasks' : 'rows'] as List).length;
}

typedef Payload = Map<String, dynamic>;

class MemoryIssue implements Exception {
  const MemoryIssue(this.message);
  final String message;
}

const occupied = MemoryIssue('Máy đã có dữ liệu. Giữ nguyên cả hai bản.');
const stale = MemoryIssue('Dữ liệu vừa thay đổi. Hãy xem lại trước khi chép.');

/// A stable representation across SQLite, MethodChannel and JSON key ordering.
String canonical(Object? value) {
  Object? ordered(Object? v) => switch (v) {
    Map m => {
      for (final key in m.keys.cast<String>().toList()..sort())
        key: ordered(m[key]),
    },
    List a => a.map(ordered).toList(),
    _ => v,
  };
  return jsonEncode(ordered(value));
}

abstract interface class LocalMemory {
  Future<Payload> read(MemoryGroup group);
  Future<String> restore(MemoryGroup group, Payload data);
}

class DeviceMemory implements LocalMemory {
  DeviceMemory(this.alarms, {NoteStore? notes}) : notes = notes ?? NoteStore();
  final AlarmStorage alarms;
  final NoteStore notes;
  static const channel = MethodChannel('com.petserve/alarm');
  static const _keys = [
    'app_theme_mode',
    'pet_menu_items',
    'daily_menu',
    'voice.rate',
    'voice.language',
    'health_step_goal',
  ];
  static const _wordKeys = [
    'vocab_id',
    'used_count',
    'last_seen_at',
    'last_sentence',
    'last_corrected',
  ];

  @override
  Future<Payload> read(MemoryGroup group) async {
    switch (group) {
      case MemoryGroup.alarms:
        return {
          'rows': (await channel.invokeListMethod<dynamic>(
            'readMemoryAlarms',
          ))!,
        };
      case MemoryGroup.tasks:
        return (await channel.invokeMapMethod<String, dynamic>(
          'readMemoryTasks',
        ))!;
      case MemoryGroup.words:
        return {
          'rows': await (await alarms.database).query(
            'vocab_progress',
            columns: _wordKeys,
            orderBy: 'vocab_id',
          ),
        };
      case MemoryGroup.settings:
        final prefs = await SharedPreferences.getInstance();
        await prefs.reload();
        final data = {
          for (final k in _keys)
            if (prefs.containsKey(k)) k: prefs.get(k),
        };
        _validate(data);
        return data;
      case MemoryGroup.notes:
        return {'rows': await notes.archiveRows()};
    }
  }

  static void _validate(Payload data) {
    for (final MapEntry(:key, :value) in data.entries) {
      final ok = switch (key) {
        'app_theme_mode' => const ['light', 'system', 'dark'].contains(value),
        'pet_menu_items' =>
          value is String &&
              value.length <= 512 &&
              value
                  .split(',')
                  .every(
                    (s) =>
                        PetMenuItem.byId(s.replaceFirst(RegExp('^-'), '')) !=
                        null,
                  ),
        'daily_menu' => value is bool,
        'voice.language' => VoiceInput.languages.containsValue(value),
        'voice.rate' => value is num && value >= 0.5 && value <= 2,
        'health_step_goal' => value is int && value > 0 && value <= 1000000,
        _ => false,
      };
      if (!ok) throw const FormatException();
    }
  }

  // Existing values are kept. Fail before writing any key on a collision.
  Future<void> _settings(Payload data) async {
    _validate(data);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (data.keys.any((k) => prefs.containsKey(k) && prefs.get(k) != data[k])) {
      throw occupied;
    }
    final added = <String>[];
    try {
      for (final MapEntry(:key, :value) in data.entries) {
        if (prefs.containsKey(key)) continue;
        added.add(key);
        final saved = await switch (value) {
          String v => prefs.setString(key, v),
          bool v => prefs.setBool(key, v),
          num v when key == 'voice.rate' => prefs.setDouble(key, v.toDouble()),
          int v => prefs.setInt(key, v),
          _ => throw const FormatException(),
        };
        if (!saved) throw const FormatException();
      }
    } catch (_) {
      for (final key in added.reversed) {
        if (prefs.get(key) == data[key]) await prefs.remove(key);
      }
      rethrow;
    }
  }

  @override
  Future<String> restore(MemoryGroup group, Payload data) async {
    if (group != MemoryGroup.settings && group.count(await read(group)) > 0) {
      throw occupied;
    }
    switch (group) {
      case MemoryGroup.alarms:
        await channel.invokeMethod<String>('restoreMemoryAlarms', {
          'alarms': data['rows'],
        });
        return group.info;
      case MemoryGroup.tasks:
        final mode = await channel.invokeMethod<String>('restoreMemoryTasks', {
          'data': data,
        });
        if (mode != 'exact') {
          return 'Đã chép việc. Mở Việc để kiểm tra quyền và giờ nhắc.';
        }
      case MemoryGroup.words:
        await (await alarms.database).transaction((txn) async {
          if ((await txn.query('vocab_progress', limit: 1)).isNotEmpty) {
            throw occupied;
          }
          for (final row in data['rows'] as List) {
            final item = Map<String, Object?>.from(row as Map);
            if (item.length != _wordKeys.length ||
                !_wordKeys.every(item.containsKey) ||
                (item['vocab_id'] as String).trim().isEmpty ||
                (item['used_count'] as int) < 0 ||
                item['last_seen_at'] != null && item['last_seen_at'] is! int ||
                [
                  item['last_sentence'],
                  item['last_corrected'],
                ].nonNulls.any((v) => v is! String)) {
              throw const FormatException();
            }
            await txn.insert('vocab_progress', item);
          }
        });
      case MemoryGroup.settings:
        await _settings(data);
        return group.info;
      case MemoryGroup.notes:
        await notes.restoreEmpty(data['rows'] as List);
    }
    return 'Đã chép ${group.count(data)} mục về máy.';
  }
}
