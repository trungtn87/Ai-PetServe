import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'rides.dart';

/// Ảnh bản đồ OpenStreetMap giữ trên máy. Chỉ tải phần đang xem, không tải trước.
abstract final class MapTiles {
  static const maxBytes = 50 * 1000 * 1000;
  static const url = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  static MapCachingProvider _cache() =>
      BuiltInMapCachingProvider.getOrCreateInstance(maxCacheSize: maxBytes);

  static TileProvider network() => NetworkTileProvider(
    // Quy định của OpenStreetMap: app phải tự xưng tên. Không kèm gì của Owner.
    headers: {'User-Agent': 'PetServeZ/2 (Android; ride map)'},
    cachingProvider: _cache(),
    // Mất mạng thì để nền trơn, không báo lỗi.
    silenceExceptions: true,
  );

  static Future<void> clear() =>
      (_cache() as BuiltInMapCachingProvider).destroy(deleteCache: true);
}

/// Các đoạn liền nhau, và các đoạn thiếu nối giữa chúng.
({List<List<LatLng>> solid, List<List<LatLng>> gaps}) rideLines(
  List<RidePoint> points,
) {
  final solid = <List<LatLng>>[];
  final gaps = <List<LatLng>>[];
  RidePoint? last;
  for (final point in points) {
    final here = LatLng(point.lat, point.lon);
    if (last == null || last.segment != point.segment) {
      if (last != null) gaps.add([LatLng(last.lat, last.lon), here]);
      solid.add([here]);
    } else {
      solid.last.add(here);
    }
    last = point;
  }
  return (solid: solid, gaps: gaps);
}

class RideMap extends StatefulWidget {
  const RideMap({super.key, required this.points, this.tiles});

  final List<RidePoint> points;

  /// Test đưa ảnh giả vào đây, không gọi máy chủ thật.
  final TileProvider? tiles;

  @override
  State<RideMap> createState() => _RideMapState();
}

class _RideMapState extends State<RideMap> {
  // TileLayer tự đóng nguồn ảnh khi rời màn.
  late final _tiles = widget.tiles ?? MapTiles.network();
  late final lines = rideLines(widget.points);
  late final all = [for (final p in widget.points) LatLng(p.lat, p.lon)];

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    const color = Color(0xFFB45309);
    return ColoredBox(
      color: tokens.surfaceMuted,
      child: Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              backgroundColor: tokens.surfaceMuted,
              initialCameraFit: CameraFit.coordinates(
                coordinates: all,
                padding: const EdgeInsets.all(28),
                maxZoom: 17,
              ),
              minZoom: 3,
              maxZoom: 19,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: MapTiles.url,
                tileProvider: _tiles,
                maxNativeZoom: 19,
                // Không tải ảnh ngoài vùng đang xem.
                panBuffer: 0,
              ),
              PolylineLayer(
                polylines: [
                  for (final line in lines.solid)
                    if (line.length > 1)
                      Polyline(
                        points: line,
                        strokeWidth: 5,
                        color: color,
                        borderStrokeWidth: 2,
                        borderColor: Colors.white,
                      ),
                  for (final gap in lines.gaps)
                    Polyline(
                      points: gap,
                      strokeWidth: 3,
                      color: color,
                      pattern: StrokePattern.dashed(segments: const [8, 8]),
                    ),
                ],
              ),
              CircleLayer(
                circles: [
                  for (final (point, fill) in [
                    (all.first, const Color(0xFF059669)),
                    (all.last, const Color(0xFFDC2626)),
                  ])
                    CircleMarker(
                      point: point,
                      radius: 7,
                      color: fill,
                      borderStrokeWidth: 2,
                      borderColor: Colors.white,
                    ),
                ],
              ),
            ],
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              color: Colors.white.withValues(alpha: 0.85),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: const Text(
                '© OpenStreetMap contributors',
                style: TextStyle(fontSize: 11, color: Color(0xFF111114)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
