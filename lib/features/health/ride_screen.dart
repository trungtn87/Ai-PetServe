import 'dart:async';

import 'package:flutter_map/flutter_map.dart' show TileProvider;
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'ride_map.dart';
import 'rides.dart';
import 'drive/health_drive.dart';
import 'drive/rows.dart';

/// Một chuyến đạp. Trả về true khi Owner đã xóa chuyến.
class RideScreen extends StatefulWidget {
  const RideScreen({
    super.key,
    this.drive,
    required this.ride,
    this.store = const RideStore(),
    this.tiles,
  });

  final Ride ride;
  final RideStore store;
  final TileProvider? tiles;

  final HealthDrive? drive;

  @override
  State<RideScreen> createState() => _RideScreenState();
}

class _RideScreenState extends State<RideScreen> {
  late final Future<List<RidePoint>> _points = widget.store.points(
    widget.ride.id,
  );
  bool _deleting = false;

  Future<void> _delete() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa chuyến này?'),
        content: const Text(
          'Đường đi trên máy cũng bị xóa. Bản trên Drive cũng vào thùng rác.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Giữ lại'),
          ),
          TextButton(
            key: const Key('ride-delete-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await (widget.drive ?? HealthDrive.shared).change(
        tripKey(widget.ride.startMs),
        () => widget.store.delete(widget.ride.id),
        day: serial(widget.ride.start),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa xóa được chuyến này.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PetServeTokens.of(context);
    final ride = widget.ride;
    final speed = formatSpeed(ride.meters, ride.duration);
    Widget metric(String value, String label) => Expanded(
      child: Column(
        children: [
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
          ),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(formatDay(ride.start))),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: FutureBuilder<List<RidePoint>>(
                future: _points,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Center(
                      child: Text('Không đọc được đường đi.'),
                    );
                  }
                  final points = snapshot.data;
                  if (points == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (points.isEmpty) {
                    return const Center(
                      child: Text('Chuyến này không có đường đi.'),
                    );
                  }
                  return RideMap(points: points, tiles: widget.tiles);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(PetServeSpace.lg),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      metric(formatDistance(ride.meters), 'Quãng đường'),
                      metric(formatDuration(ride.duration), 'Thời gian'),
                      metric(speed ?? 'Chưa có', 'Trung bình, cả lúc dừng'),
                    ],
                  ),
                  const SizedBox(height: PetServeSpace.md),
                  Text(
                    '${formatTime(ride.start)} đến ${formatTime(ride.end)}',
                    style: TextStyle(color: tokens.textSecondary),
                  ),
                  if (ride.hasGap)
                    Padding(
                      padding: const EdgeInsets.only(top: PetServeSpace.sm),
                      child: Text(
                        'Có đoạn mất GPS hoặc bị ngắt, vẽ nét đứt. Số km chưa tính đoạn đó.',
                        key: const Key('ride-gap'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: tokens.textSecondary),
                      ),
                    ),
                  TextButton.icon(
                    key: const Key('ride-delete'),
                    onPressed: _deleting ? null : () => unawaited(_delete()),
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('Xóa chuyến'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
