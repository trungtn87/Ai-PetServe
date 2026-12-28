import 'package:flutter/services.dart';

/// Một chuyến đạp đã ghi. Giờ lấy theo múi giờ lúc bắt đầu.
class Ride {
  const Ride({
    required this.id,
    required this.start,
    required this.end,
    required this.duration,
    required this.meters,
    required this.segments,
    this.offset = Duration.zero,
  });

  factory Ride.fromMap(Map<Object?, Object?> map) {
    final offset = map['offset']! as int;
    DateTime local(String key) => DateTime.fromMillisecondsSinceEpoch(
      (map[key]! as int) + offset,
      isUtc: true,
    );
    return Ride(
      id: map['id']! as int,
      start: local('startedAt'),
      end: local('endedAt'),
      duration: Duration(milliseconds: map['duration']! as int),
      meters: (map['distance']! as num).toDouble(),
      segments: map['segments']! as int,
      offset: Duration(milliseconds: offset),
    );
  }

  final int id;
  final DateTime start;
  final DateTime end;
  final Duration duration;
  final double meters;
  final int segments;
  final Duration offset;
  int get startMs => start.millisecondsSinceEpoch - offset.inMilliseconds;
  int get endMs => end.millisecondsSinceEpoch - offset.inMilliseconds;

  /// Mất GPS hoặc bị ngắt giữa chừng, km chưa tính đoạn đó.
  bool get hasGap => segments > 1;
}

class RideStatus {
  const RideStatus({
    this.state = 'idle',
    this.meters = 0,
    this.duration = Duration.zero,
    this.waiting = false,
    this.short,
  });

  factory RideStatus.fromMap(Map<Object?, Object?> map) => RideStatus(
    state: map['state']! as String,
    meters: (map['distance']! as num).toDouble(),
    duration: Duration(milliseconds: map['duration']! as int),
    waiting: map['waiting']! as bool,
    short: map['short'] == null
        ? null
        : Ride.fromMap(map['short']! as Map<Object?, Object?>),
  );

  /// idle, recording hoặc interrupted (Z bị tắt khi đang ghi).
  final String state;
  final double meters;
  final Duration duration;
  final bool waiting;

  /// Chuyến quá ngắn đang chờ Owner chọn lưu hay bỏ.
  final Ride? short;
}

class RidePoint {
  const RidePoint(this.lat, this.lon, this.segment);
  final double lat;
  final double lon;
  final int segment;
}

/// Nguồn chuyến đạp. Việc ghi GPS và lưu nằm ở Android.
class RideStore {
  const RideStore();
  static const _channel = MethodChannel('petserve/rides');

  Future<RideStatus> status() async => RideStatus.fromMap(
    (await _channel.invokeMapMethod<Object?, Object?>('status'))!,
  );

  /// recording, busy, denied, coarse (chỉ cho vị trí gần đúng) hoặc gps (đang tắt).
  Future<String> start() async =>
      (await _channel.invokeMethod<String>('start'))!;

  Future<void> finish() => _channel.invokeMethod<void>('finish');
  Future<void> keep(int id) => _channel.invokeMethod<void>('keep', id);
  Future<void> delete(int id) => _channel.invokeMethod<void>('delete', id);
  Future<void> openSettings(String kind) =>
      _channel.invokeMethod<void>('settings', kind);

  Future<List<Ride>> list() async => [
    for (final row in (await _channel.invokeListMethod<Object?>('list'))!)
      Ride.fromMap(row! as Map<Object?, Object?>),
  ];

  Future<List<RidePoint>> points(int id) async {
    final map = (await _channel.invokeMapMethod<Object?, Object?>(
      'points',
      id,
    ))!;
    final place = map['place']! as List<double>;
    final segment = map['segment']! as List<int>;
    return [
      for (var i = 0; i < segment.length; i++)
        RidePoint(place[i * 2], place[i * 2 + 1], segment[i]),
    ];
  }
}

String formatDistance(double meters) => meters < 1000
    ? '${meters.round()} m'
    : '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';

String formatDuration(Duration value) {
  if (value.inMinutes < 1) return '${value.inSeconds} giây';
  final hours = value.inHours;
  final minutes = value.inMinutes % 60;
  if (hours == 0) return '$minutes phút';
  return minutes == 0 ? '$hours giờ' : '$hours giờ $minutes phút';
}

/// Đồng hồ khi đang ghi: 12:05 hoặc 1:02:05.
String formatClock(Duration value) {
  String two(int n) => n.toString().padLeft(2, '0');
  final tail = '${two(value.inMinutes % 60)}:${two(value.inSeconds % 60)}';
  return value.inHours == 0 ? tail : '${value.inHours}:$tail';
}

String? formatSpeed(double meters, Duration duration) {
  if (duration.inSeconds < 1) return null;
  final speed = meters / duration.inMilliseconds * 3600;
  return '${speed.toStringAsFixed(1).replaceAll('.', ',')} km/giờ';
}

const weekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

String formatDay(DateTime day) =>
    '${weekdays[day.weekday - 1]} ${day.day}/${day.month}/${day.year}';

String formatTime(DateTime at) =>
    '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
