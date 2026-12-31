import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../rides.dart';
import '../sleep.dart';
import 'archive.dart';
import 'grid.dart';
import 'rows.dart';

const markKey = 'health.drive.marks', pendingPrefix = 'health.drive.pending.';

class HealthSnapshot {
  HealthSnapshot(
    Map<DateTime, int> history,
    List<Sleep> sleeps,
    List<Ride> done,
  ) : sleeps = sleeps,
      steps = {for (final e in history.entries) serial(e.key): e.value},
      nights = {
        for (final e in groupNights(sleeps).entries) serial(e.key): e.value,
      },
      rides = {for (final r in done) tripKey(r.startMs): r};
  final List<Sleep> sleeps;
  final Map<int, int> steps;
  final Map<int, Night> nights;
  final Map<String, Ride> rides;
}

Map<String, String> marks(SharedPreferences prefs) =>
    Map<String, String>.from(jsonDecode(prefs.getString(markKey) ?? '{}'));

/// Lệnh lưu trước thao tác cục bộ. Lượt đang gửi chỉ xác nhận đúng lệnh đã đọc.
Map<String, String> commands(SharedPreferences prefs) => {
  for (final key in prefs.getKeys())
    if (key.startsWith(pendingPrefix))
      key.substring(pendingPrefix.length): prefs.getString(key)!,
};

class Backup {
  Backup(this.drive, this.local, this.pending, this.store, this.stillCurrent);
  final bool Function() stillCurrent;
  final Archive drive;
  final HealthSnapshot local;
  final Map<String, String> pending;
  final RideStore store;
  late final saved = marks(drive.prefs);
  final dayLines = <int, int>{};
  final remote = <String, Ride>{};
  final tripLines = <String, int>{};
  final recalculate = <int>{};
  final totals = <int, List<Ride>>{};
  bool suggest = false;

  void _index() {
    for (final entry in drive.days.rows.entries) {
      try {
        final day = dayKey(entry.value.first);
        if (dayLines.containsKey(day)) throw const FormatException();
        dayLines[day] = entry.key;
      } on FormatException {
        throw rowProblem(dayTitle, entry.key);
      }
    }
    for (final entry in drive.trips.rows.entries) {
      final Ride trip;
      try {
        trip = parseTrip(entry.value);
      } on FormatException {
        throw rowProblem(tripTitle, entry.key);
      }
      final key = tripKey(trip.startMs);
      if (remote.containsKey(key)) throw rowProblem(tripTitle, entry.key);
      tripLines[key] = entry.key;
      remote[key] = trip;
    }
  }

  Future<void> _trips() async {
    for (final item in pending.entries.where((e) => e.key.startsWith('z-'))) {
      final key = item.key;
      if (local.rides.containsKey(key)) continue;
      recalculate.add(int.parse(item.value.split(':').first));
      saved.remove(key);
      final line = tripLines[key];
      if (line == null) continue;
      final file = drive.trips.rows[line]![10] as String?;
      // Giữ mã trong bảng đến khi xác nhận đã xử lý tệp, kể cả khi gửi lại.
      if (file != null && await drive.route(file, key) != null) {
        await drive.api.trash(file);
      }
      drive.trips.removed.add(line);
      recalculate.add(serial(remote.remove(key)!.start));
    }
    for (final entry in local.rides.entries) {
      final key = entry.key, r = entry.value;
      final stamp = digest(tripCells(r, null));
      if (remote.containsKey(key)) {
        if (digest(tripCells(remote[key]!, null)) == stamp) {
          saved[key] = stamp;
        } else if (saved[key] == null) {
          suggest = true;
        }
        continue;
      }
      if (saved[key] == stamp) continue;
      final points = await store.points(r.id);
      final file = points.isEmpty ? null : await drive.upload(r, points);
      final row = tripCells(r, file);
      drive.trips.patch(null, row.asMap());
      remote[key] = r;
      recalculate.add(serial(r.start));
      saved[key] = stamp;
    }
    for (final entry in remote.entries) {
      (totals[serial(entry.value.start)] ??= []).add(entry.value);
      if (!local.rides.containsKey(entry.key)) suggest = true;
    }
  }

  bool _overlapsLocal(Sleep old) {
    final start = old.start.subtract(old.offset);
    final end = old.end.subtract(old.offset);
    return local.sleeps.any(
      (s) =>
          !s.wrongGuess &&
          s.start.subtract(s.offset).isBefore(end) &&
          s.end.subtract(s.offset).isAfter(start),
    );
  }

  void _days() {
    final first = totals.keys.isEmpty ? null : totals.keys.reduce(min);
    final clear = pending.containsKey('all');
    final deletedTrip = pending.keys.any((k) => k.startsWith('z-'));
    final days = {
      ...local.steps.keys,
      ...local.nights.keys,
      ...totals.keys,
      ...dayLines.keys,
      ...recalculate,
    }.toList()..sort();
    for (final d in days) {
      final index = dayLines[d];
      final old = drive.days.rows[index];
      final changes = <int, Object?>{};
      final steps = local.steps[d];
      final parts = old == null ? null : DayParts(d, old);
      if (parts?.invalidNumbers == true) throw rowProblem(dayTitle, index!);
      final before = parts?.steps;
      // So trực tiếp với bảng, kể cả khi một máy khác vừa ghi số cao hơn.
      if (steps != null && (before == null || steps > before)) {
        changes[1] = steps;
      }
      final nightMark = 'n$d';
      final night = local.nights[d];
      final edited = pending.containsKey('edit$d');
      final owned = saved.containsKey(nightMark);
      final merged =
          night == null &&
          owned &&
          (parts?.sleeps.any(_overlapsLocal) ?? false);
      // Bản cũ đã ghi giấc đoán quá dài. Ô đã sửa tay không còn là giấc đó.
      final wrong =
          night == null &&
          owned &&
          (parts?.sleeps.any((s) => s.wrongGuess) ?? false);
      final erase = clear || pending.containsKey('delete$d') || merged || wrong;
      final hasSleep = sleepFields.any((i) => old?[i] != null);
      final localOnly = drive.prefs.containsKey('health.localClear') && !owned;
      final mayWrite = erase || edited || !hasSleep || owned;
      if (parts?.invalidSleep == true &&
          !erase &&
          !(night != null && mayWrite)) {
        throw rowProblem(dayTitle, index!);
      }
      if (night != null) {
        final values = sleepCells(night);
        final stamp = digest(values);
        if (mayWrite) {
          if (erase ||
              edited ||
              saved[nightMark] != stamp ||
              parts?.invalidSleep == true) {
            // A night is atomic. A missing nap is an empty cell, not a missing night.
            for (final (i, col) in sleepFields.indexed) {
              changes[col] = values[i];
            }
            saved[nightMark] = stamp;
          }
        } else if (!localOnly) {
          if (digest([for (final i in sleepFields) old?[i]]) != stamp) {
            suggest = true;
          } else {
            saved[nightMark] = stamp;
          }
        }
      } else if (erase) {
        for (final col in sleepFields) {
          changes[col] = null;
        }
        saved.remove(nightMark);
      } else if ((parts?.sleeps.any((s) => !s.wrongGuess) ?? false) &&
          !drive.prefs.containsKey('health.localClear')) {
        suggest = true;
      }
      final rides = totals[d] ?? [];
      final active = steps != null || night != null;
      final recalc =
          recalculate.contains(d) ||
          (deletedTrip &&
              (first == null || d < first) &&
              old?[7] == 0 &&
              old?[8] == 0);
      if (recalc ||
          (active &&
              index == null &&
              first != null &&
              d >= first &&
              old?[7] == null &&
              old?[8] == null &&
              old?[9] == null)) {
        // Đếm cả các chuyến chỉ có trên Drive, theo ngày bắt đầu ở múi giờ cũ.
        final afterFirst = first != null && d >= first;
        if (afterFirst || recalc) {
          changes[7] = afterFirst
              ? rides.fold<double>(0, (v, r) => v + r.meters) / 1000
              : null;
          changes[8] = afterFirst ? rides.length : null;
          if (rides.isNotEmpty || recalc) {
            changes[9] = rides.isEmpty
                ? null
                : rides.fold<int>(0, (v, r) => v + r.duration.inMilliseconds) /
                      minuteMs;
          }
        }
      }
      if (changes.isNotEmpty &&
          (index != null || changes.values.any((v) => v != null))) {
        drive.days.patch(index, {if (index == null) 0: d, ...changes});
      }
    }
  }

  Future<void> save() async {
    // Xóa dấu băm bước cũ, không giữ lịch sử từng ngày trong tùy chọn.
    saved.removeWhere((key, _) => key.startsWith('s'));
    _index();
    await _trips();
    _days();
    // Ghi các dòng và xóa chuyến cùng một batch nguyên tử, sau khi đã có mã GPX.
    final requests = [...drive.days.requests(), ...drive.trips.requests()];
    if (!stillCurrent()) return;
    if (!drive.foreground()) throw const HealthPaused();
    await drive.api.sheetsBatchUpdate(drive.sheet, requests);
    // A local clear can finish while the server is acknowledging this batch.
    if (!stillCurrent()) return;
    if (!drive.foreground()) throw const HealthPaused();
    final prefs = drive.prefs;
    if (!await prefs.setString(markKey, jsonEncode(saved))) throw changed;
    for (final e in pending.entries) {
      final key = '$pendingPrefix${e.key}';
      if (prefs.getString(key) == e.value && !await prefs.remove(key)) {
        throw changed;
      }
    }
  }
}
