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

List<Sleep> readNight(int day, Cells row) {
  if (!sleepFields.any((i) => row[i] != null)) return [];
  Sleep span(
    DateTime start,
    DateTime end,
    Object? offset,
    Object? manual,
    Object? partial,
  ) {
    _require(
      manual is bool &&
          partial is bool &&
          end.isAfter(start) &&
          end.difference(start).inMilliseconds <= dayMs &&
          serial(end) == day,
    );
    return Sleep(
      id: 0,
      start: start,
      end: end,
      offset: Duration(milliseconds: zone(offset)),
      manual: manual as bool,
      partial: partial as bool,
    );
  }

  final main = span(
    fromSerial(amount(row[3], 73051)),
    fromSerial(amount(row[4], 73051)),
    row[10],
    switch (row[5]) {
      'máy đoán' => false,
      'bạn đã sửa' => true,
      _ => null,
    },
    row[11],
  );
  _require(
    (amount(row[2], 1440) * minuteMs).round() == main.duration.inMilliseconds,
  );
  final result = [main];
  if (row[6] != null) {
    final raw = row[6] as String;
    _require(raw.length <= 16000);
    final items = jsonDecode(raw) as List;
    _require(items.length <= 100);
    DateTime time(Object? v) => DateTime.fromMillisecondsSinceEpoch(
      integer(v, 946598400000, 4102531200000),
      isUtc: true,
    );
    for (final item in items) {
      _require(item is List && item.length == 5);
      final nap = span(time(item[0]), time(item[1]), item[2], item[3], item[4]);
      _require(
        nap.duration <= main.duration &&
            !result.any(
              (s) => s.start.isBefore(nap.end) && s.end.isAfter(nap.start),
            ),
      );
      result.add(nap);
    }
  }
  return result;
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
  int skipped = 0;
  int get routes => paths.length + deferred.length;

  static Future<RestorePlan> inspect(Archive a) async {
    final plan = RestorePlan(a.sheet, _revision(a));
    final seen = <int>{};
    final pending = commands(a.prefs);
    for (final row in a.days.rows.values) {
      try {
        final day = dayKey(row.first);
        _require(!seen.contains(day));
        final steps = row[1] == null ? null : integer(row[1], 0, 1000000);
        if (row[7] != null) amount(row[7], 10000);
        if (row[8] != null) integer(row[8], 0, 10000);
        if (row[9] != null) amount(row[9], 10080);
        final sleeps = readNight(day, row);
        seen.add(day);
        if (steps != null) plan.steps[day] = steps;
        if (!pending.containsKey('all') && !pending.containsKey('delete$day')) {
          plan.sleeps.addAll(sleeps);
        }
        plan.dates.add(day);
      } catch (_) {
        plan.skipped++;
      }
    }
    var buffered = 0;
    for (final row in a.trips.rows.values) {
      final Ride ride;
      try {
        ride = parseTrip(row);
        _require(!plan.rides.containsKey(ride.startMs));
      } catch (_) {
        plan.skipped++;
        continue;
      }
      if (pending.containsKey(tripKey(ride.startMs))) continue;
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
    return plan;
  }

  Future<void> copy(Archive a) async {
    if (a.sheet != book || revision != _revision(a)) {
      throw const HealthProblem(
        'Bảng đã thay đổi. Hãy xem lại trước khi chép.',
      );
    }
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
      if (!a.foreground()) throw changed;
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
      if (!a.foreground()) throw changed;
      if (pending.containsKey(tripKey(r.startMs))) continue;
      var points = paths[r.startMs] ?? const <RidePoint>[];
      final later = deferred[r.startMs];
      if (later != null) {
        final (file, stamp) = later;
        points = await _download(a, file, r);
        if (points.isNotEmpty && digest(writeRoute(points)) != stamp) {
          throw changed;
        }
      }
      await channel.invokeMethod<bool>('ride', {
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
    }
    await a.prefs.remove('health.localClear');
    await a.prefs.setBool('health.drive.suggest', false);
  }
}
