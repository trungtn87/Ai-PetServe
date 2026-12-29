import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:xml/xml_events.dart';

import '../../google_drive/drive_api_client.dart';
import '../rides.dart';
import '../sleep.dart';
import 'archive.dart';
import 'backup.dart';
import 'grid.dart';
import 'rows.dart';

void _require(bool valid) {
  if (!valid) throw const FormatException();
}

/// Đọc đúng tập con GPX do Z ghi. Không mở liên kết, DTD hay tham chiếu thực thể.
List<RidePoint> parseRoute(String xml, int count) {
  _require(xml.length <= gpxLimit && !xml.contains('<!') && !xml.contains('&'));
  const path = ['gpx', 'trk', 'trkseg', 'trkpt'];
  var depth = 0, segment = -1;
  final points = <RidePoint>[];
  for (final e in parseEvents(
    xml,
    validateNesting: true,
    validateDocument: true,
  )) {
    if (e is XmlStartElementEvent) {
      _require(depth < path.length && e.name == path[depth]);
      final attrs = {for (final a in e.attributes) a.name: a.value};
      _require(attrs.length == e.attributes.length);
      switch (depth) {
        case 0:
          _require(
            attrs['version'] == '1.1' &&
                attrs['xmlns'] == 'http://www.topografix.com/GPX/1/1',
          );
        case 1:
          _require(segment == -1);
        case 2:
          segment++;
          _require(segment < count && !e.isSelfClosing);
        case 3:
          final lat = double.tryParse(attrs['lat'] ?? ''),
              lon = double.tryParse(attrs['lon'] ?? '');
          _require(
            lat != null &&
                lat.abs() <= 90 &&
                lon != null &&
                lon.abs() <= 180 &&
                points.length < 150000,
          );
          points.add(RidePoint(lat!, lon!, segment));
      }
      if (!e.isSelfClosing) depth++;
    } else if (e is XmlEndElementEvent) {
      depth--;
      if (depth == 2) _require(points.lastOrNull?.segment == segment);
    } else {
      _require(
        e is XmlDeclarationEvent ||
            (e is XmlTextEvent && e.value.trim().isEmpty),
      );
    }
  }
  _require(segment + 1 == count && points.isNotEmpty && depth == 0);
  return points;
}

Future<List<RidePoint>> _download(Archive a, String file, Ride ride) async {
  try {
    final meta = await a.route(file, tripKey(ride.startMs));
    if (meta == null ||
        integer(int.tryParse(meta['size'].toString()), 0, gpxLimit) == 0) {
      return [];
    }
    final response = await a.api.send(
      'GET',
      files(file).replace(queryParameters: {'alt': 'media'}),
    );
    try {
      return parseRoute(utf8.decode(response.bodyBytes), ride.segments);
    } catch (_) {
      return [];
    }
  } on DriveApiException catch (e) {
    if (e.statusCode == 404) return [];
    rethrow;
  } on FormatException {
    return [];
  }
}

/// Bản xem trước chỉ giữ dữ liệu trong RAM. Đường dài vượt bộ đệm được
/// kiểm tra lại theo dấu sau khi bấm Chép về.
class RestorePlan {
  RestorePlan(this.book, this.revision);
  final String revision;
  static String _revision(Archive a) =>
      digest([a.days.rows.values.toList(), a.trips.rows.values.toList()]);
  final String book;
  final steps = <int, int>{};
  final sleeps = <Sleep>[];
  final rides = <int, Ride>{};
  final dates = <int>{};
  final paths = <int, List<RidePoint>>{};
  final deferred = <int, (String, String)>{};
  int added = 0,
      filled = 0,
      existing = 0,
      missing = 0,
      conflicts = 0,
      blocked = 0;
  String get result =>
      'Đã thêm $added chuyến · Bổ sung $filled đường đi · Đã có $existing chuyến · Thiếu GPX trên Drive $missing · Xung đột $conflicts · Đang xóa $blocked';
  int _initialBlocked = 0;
  int skipped = 0;
  String? firstProblem;

  void _skip(String tab, int line) {
    skipped++;
    firstProblem ??= rowProblem(tab, line).message;
  }

  int get routes => paths.length + deferred.length;

  static Future<RestorePlan> inspect(Archive a) async {
    final plan = RestorePlan(a.sheet, _revision(a));
    final seen = <int>{};
    final pending = commands(a.prefs);
    for (final entry in a.days.rows.entries) {
      final row = entry.value;
      final int day;
      try {
        day = dayKey(row.first);
        _require(seen.add(day));
      } on FormatException {
        plan._skip(dayTitle, entry.key);
        continue;
      }
      final parts = DayParts(day, row);
      if (parts.invalidNumbers || parts.invalidSleep) {
        plan._skip(dayTitle, entry.key);
        if (parts.steps == null && parts.sleeps.isEmpty) continue;
      }
      if (parts.steps != null) plan.steps[day] = parts.steps!;
      if (!pending.containsKey('all') && !pending.containsKey('delete$day')) {
        plan.sleeps.addAll(parts.sleeps);
      }
      plan.dates.add(day);
    }
    // Android refuses overlapping inserts. Offer edited and longer sleeps first.
    plan.sleeps.sort((a, b) {
      if (a.manual != b.manual) return a.manual ? -1 : 1;
      return b.duration.compareTo(a.duration);
    });
    var buffered = 0;
    for (final entry in a.trips.rows.entries) {
      final row = entry.value;
      final Ride ride;
      try {
        ride = parseTrip(row);
        _require(!plan.rides.containsKey(ride.startMs));
      } catch (_) {
        plan._skip(tripTitle, entry.key);
        continue;
      }
      if (pending.containsKey(tripKey(ride.startMs))) {
        plan.blocked++;
        continue;
      }
      plan.rides[ride.startMs] = ride;
      plan.dates.add(serial(ride.start));
      final file = row[10] as String?;
      if (file == null) continue;
      final points = await _download(a, file, ride);
      if (points.isEmpty) continue;
      if (buffered + points.length <= 150000) {
        plan.paths[ride.startMs] = points;
        buffered += points.length;
      } else {
        plan.deferred[ride.startMs] = (file, digest(writeRoute(points)));
      }
    }
    plan._initialBlocked = plan.blocked;
    return plan;
  }

  Future<void> copy(Archive a) async {
    if (a.sheet != book || revision != _revision(a)) {
      throw const HealthProblem(
        'Bảng đã thay đổi. Hãy xem lại trước khi chép.',
      );
    }
    added = filled = existing = missing = conflicts = 0;
    blocked = _initialBlocked;
    await a.check();
    const channel = MethodChannel('petserve/health_restore');
    await channel.invokeMethod<void>('steps', {
      'days': [
        for (final e in steps.entries)
          {
            'day': fromSerial(e.key).toIso8601String().substring(0, 10),
            'steps': e.value,
          },
      ],
    });
    final pending = commands(a.prefs);
    for (final s in sleeps) {
      if (!a.foreground()) throw const HealthPaused();
      if (pending.containsKey('all') ||
          pending.containsKey('delete${serial(s.day)}')) {
        continue;
      }
      await channel.invokeMethod<bool>('sleep', {
        'start': s.start.subtract(s.offset).millisecondsSinceEpoch,
        'end': s.end.subtract(s.offset).millisecondsSinceEpoch,
        'offset': s.offset.inMilliseconds,
        'manual': s.manual,
        'partial': s.partial,
      });
    }
    for (final r in rides.values) {
      if (!a.foreground()) throw const HealthPaused();
      if (pending.containsKey(tripKey(r.startMs))) {
        blocked++;
        continue;
      }
      var points = paths[r.startMs] ?? const <RidePoint>[];
      final later = deferred[r.startMs];
      if (later != null) {
        final (file, stamp) = later;
        points = await _download(a, file, r);
        if (points.isNotEmpty && digest(writeRoute(points)) != stamp) {
          throw changed;
        }
      }
      await a.check();
      if (commands(a.prefs).containsKey(tripKey(r.startMs))) {
        blocked++;
        continue;
      }
      final outcome = await channel.invokeMethod<String>('ride', {
        'start': r.startMs,
        'end': r.endMs,
        'offset': r.offset.inMilliseconds,
        'duration': r.duration.inMilliseconds,
        'distance': r.meters,
        'count': r.segments,
        'place': Float64List.fromList([
          for (final p in points) ...[p.lat, p.lon],
        ]),
        'segments': Int32List.fromList([for (final p in points) p.segment]),
      });
      switch (outcome) {
        case 'inserted':
          added++;
        case 'existing':
          existing++;
        case 'filled':
          filled++;
        case 'pending':
          blocked++;
        case 'conflict':
          conflicts++;
        default:
          throw changed;
      }
      if (points.isEmpty && outcome != 'pending') missing++;
    }
    await a.prefs.remove('health.localClear');
    await a.prefs.setBool('health.drive.suggest', false);
  }
}
