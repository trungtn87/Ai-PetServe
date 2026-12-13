import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../drive_hub/drive_hub_service.dart';
import 'alarm_storage.dart';

class BriefingRepository {
  BriefingRepository(this.storage, this.hub);
  final AlarmStorage storage;
  final DriveHubService hub;
  Future<List<Map<String, dynamic>>> cached() async {
    final rows = await (await storage.database).query(
      'hub_briefing',
      where: 'scope = ?',
      whereArgs: [(await hub.configLoader()).cacheScope],
    );
    if (rows.isEmpty) return [];
    return _today(
      (jsonDecode(rows.first['payload'] as String) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
  }

  List<Map<String, dynamic>> _today(List<Map<String, dynamic>> tasks) {
    final now = DateTime.now();
    final today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    return tasks
        .where(
          (t) =>
              t['date'] == today &&
              !const {
                'DONE',
                'COMPLETED',
                'CANCELLED',
              }.contains(t['status']?.toString().trim().toUpperCase()),
        )
        .take(5)
        .toList();
  }

  Future<List<Map<String, dynamic>>> refresh() async {
    final source = await hub.configLoader();
    final tasks = await hub.fetchPriorityTasks();
    if (!source.matches(await hub.configLoader())) {
      throw StateError('Hub đã thay đổi.');
    }
    await (await storage.database).insert('hub_briefing', {
      'scope': source.cacheScope,
      'payload': jsonEncode(tasks),
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return _today(tasks);
  }

  Future<void> rememberTask(
    String title,
    String ai, {
    String? id,
    String? scope,
  }) async {
    scope ??= (await hub.configLoader()).cacheScope;
    final now = DateTime.now();
    final date =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    await (await storage.database).transaction((txn) async {
      final rows = await txn.query(
        'hub_briefing',
        where: 'scope = ?',
        whereArgs: [scope],
      );
      final tasks = rows.isEmpty
          ? <Map<String, dynamic>>[]
          : (jsonDecode(rows.first['payload'] as String) as List)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
      tasks.removeWhere(
        (t) => t['date'] != date || (id != null && t['id'] == id),
      );
      tasks.add({
        'id': id ?? 'local_${now.microsecondsSinceEpoch}',
        'title': title,
        'ai': ai,
        'date': date,
        'status': 'PENDING',
        'priority': 3,
      });
      tasks.sort(
        (a, b) => ((a['priority'] as num?) ?? 3).compareTo(
          (b['priority'] as num?) ?? 3,
        ),
      );
      await txn.insert('hub_briefing', {
        'scope': scope,
        'payload': jsonEncode(tasks.take(100).toList()),
        'updated_at': now.millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }
}
