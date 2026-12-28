import 'dart:convert';

import '../rides.dart';
import '../sleep.dart';

const dayTitle = 'Theo ngày', tripTitle = 'Chuyến đạp';
const dayHeaders = [
  'Ngày',
  'Bước',
  'Ngủ (phút)',
  'Đi ngủ',
  'Thức dậy',
  'Nguồn giờ ngủ',
  'Giấc phụ',
  'Km đạp',
  'Số chuyến',
  'Phút đạp',
  'Lệch giờ (ms)',
  'Thiếu đoạn',
];
const tripHeaders = [
  'Ngày',
  'Bắt đầu',
  'Km',
  'Phút',
  'Mất GPS',
  'Mã chuyến',
  'Bắt đầu (ms)',
  'Kết thúc (ms)',
  'Lệch giờ (ms)',
  'Số đoạn',
  'Mã tệp đường đi',
];
const sleepFields = [2, 3, 4, 5, 6, 10, 11];

typedef Cells = List<Object?>;
const dayMs = Duration.millisecondsPerDay;
const minuteMs = Duration.millisecondsPerMinute;

int serial(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ dayMs +
    25569;
double timestamp(DateTime d) => d.millisecondsSinceEpoch / dayMs + 25569;
DateTime fromSerial(num v) => DateTime.fromMillisecondsSinceEpoch(
  ((v - 25569) * dayMs).round(),
  isUtc: true,
);

String tripKey(int ms) => 'z-$ms';
String routeName(DateTime start, {bool seconds = false}) {
  final time = formatTime(start).replaceAll(':', '');
  final suffix = seconds ? start.second.toString().padLeft(2, '0') : '';
  return '${start.toIso8601String().substring(0, 10)} $time$suffix.gpx';
}

Cells tripCells(Ride r, String? file) => [
  serial(r.start),
  timestamp(r.start),
  r.meters / 1000,
  r.duration.inMilliseconds / minuteMs,
  r.hasGap ? 'có' : 'không',
  tripKey(r.startMs),
  r.startMs,
  r.endMs,
  r.offset.inMilliseconds,
  r.segments,
  file,
];

Cells sleepCells(Night n) => [
  n.main.duration.inMilliseconds / minuteMs,
  timestamp(n.main.start),
  timestamp(n.main.end),
  n.main.manual ? 'bạn đã sửa' : 'máy đoán',
  if (n.naps.isEmpty)
    null
  else
    jsonEncode([
      for (final nap in n.naps)
        [
          nap.start.millisecondsSinceEpoch,
          nap.end.millisecondsSinceEpoch,
          nap.offset.inMilliseconds,
          nap.manual,
          nap.partial,
        ],
    ]),
  n.main.offset.inMilliseconds,
  n.main.partial,
];

bool validId(Object? value) =>
    value is String && RegExp(r'^[a-zA-Z0-9_-]{1,200}$').hasMatch(value);
int integer(Object? v, int min, int max) {
  if (v is! num || !v.isFinite || v < min || v > max || v != v.toInt()) {
    throw const FormatException();
  }
  return v.toInt();
}

int dayKey(Object? v) => integer(v, 36526, 73050);
int zone(Object? v) => integer(v, -14 * 3600000, 14 * 3600000);
double amount(Object? v, double max) {
  if (v is! num || !v.isFinite || v < 0 || v > max) {
    throw const FormatException();
  }
  return v.toDouble();
}

List<Sleep> readNight(int day, Cells row) {
  void require(bool valid) {
    if (!valid) throw const FormatException();
  }

  if (!sleepFields.any((i) => row[i] != null)) return [];
  Sleep span(
    DateTime start,
    DateTime end,
    Object? offset,
    Object? manual,
    Object? partial,
  ) {
    require(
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
  require(
    (amount(row[2], 1440) * minuteMs).round() == main.duration.inMilliseconds,
  );
  final result = [main];
  if (row[6] != null) {
    final raw = row[6];
    if (raw is! String) throw const FormatException();
    require(raw.length <= 16000);
    final items = jsonDecode(raw);
    if (items is! List) throw const FormatException();
    require(items.length <= 100);
    DateTime time(Object? v) => DateTime.fromMillisecondsSinceEpoch(
      integer(v, 946598400000, 4102531200000),
      isUtc: true,
    );
    for (final item in items) {
      require(item is List && item.length == 5);
      final nap = span(time(item[0]), time(item[1]), item[2], item[3], item[4]);
      require(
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

/// Each part can be recovered independently from an otherwise damaged day.
class DayParts {
  DayParts(int day, Cells row) {
    try {
      if (row[1] != null) steps = integer(row[1], 0, 1000000);
      if (row[7] != null) amount(row[7], 10000);
      if (row[8] != null) integer(row[8], 0, 10000);
      if (row[9] != null) amount(row[9], 10080);
    } on FormatException {
      invalidNumbers = true;
    }
    try {
      sleeps = readNight(day, row);
    } on FormatException {
      invalidSleep = true;
    }
  }

  int? steps;
  List<Sleep> sleeps = const [];
  bool invalidNumbers = false, invalidSleep = false;
}

Ride parseTrip(Cells row) {
  final start = integer(row[6], 946598400000, 4102531200000);
  final end = integer(row[7], start, start + 7 * dayMs);
  final offset = zone(row[8]);
  final ride = Ride(
    id: 0,
    start: DateTime.fromMillisecondsSinceEpoch(start + offset, isUtc: true),
    end: DateTime.fromMillisecondsSinceEpoch(end + offset, isUtc: true),
    offset: Duration(milliseconds: offset),
    duration: Duration(milliseconds: (amount(row[3], 1440) * minuteMs).round()),
    meters: amount(row[2], 3000) * 1000,
    segments: integer(row[9], 1, 50000),
  );
  if (dayKey(row[0]) != serial(ride.start) ||
      row[5] != tripKey(start) ||
      fromSerial(amount(row[1], 73051)) != ride.start ||
      row[4] != (ride.hasGap ? 'có' : 'không') ||
      (row[10] != null && !validId(row[10]))) {
    throw const FormatException();
  }
  return ride;
}

const gpxLimit = 8 * 1024 * 1024;
String writeRoute(List<RidePoint> points) {
  final out = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<gpx xmlns="http://www.topografix.com/GPX/1/1" version="1.1" creator="PetServe Z"><trk>',
  );
  var segment = -1;
  for (final p in points) {
    if (p.segment != segment) {
      if (segment >= 0) out.write('</trkseg>');
      out.write('<trkseg>');
      segment = p.segment;
    }
    out.write('<trkpt lat="${p.lat}" lon="${p.lon}"/>');
  }
  if (segment >= 0) out.write('</trkseg>');
  out.write('</trk></gpx>');
  if (out.length > gpxLimit) throw const FormatException();
  return out.toString();
}
