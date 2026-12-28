import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/storage/connection_storage.dart';
import '../alarm/data/alarm_storage.dart';
import '../alarm/data/briefing_repository.dart';
import 'daily_data.dart';

/// Only the existing morning flow supplies a repository with network access.
class DriveSection extends StatefulWidget {
  const DriveSection({super.key, this.morning, required this.clock});
  final BriefingRepository? morning;
  final DateTime Function() clock;
  @override
  State<DriveSection> createState() => _DriveSectionState();
}

class _DriveSectionState extends State<DriveSection>
    with AutomaticKeepAliveClientMixin {
  // Scrolling the morning list away and back must not fetch Drive a second time.
  @override
  bool get wantKeepAlive => true;

  static final _storage = AlarmStorage();
  BriefingCache? _cache;
  String? _status;
  bool _failed = false;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    final repo = widget.morning;
    final config =
        repo?.hub.configLoader ?? const PetServeConnectionStorage().readConfig;
    Future<BriefingCache> read() => BriefingRepository.readCache(
      repo?.storage ?? _storage,
      config,
      widget.clock(),
    );
    try {
      final source = await config();
      try {
        final cached = await read();
        if (!mounted) return;
        if (!source.matches(cached.source)) throw StateError('Đã đổi kết nối.');
        if (!source.isConfigured && cached.updated == null) {
          setState(() => _offline = true);
          return;
        }
        setState(() {
          _cache = cached;
          _status = cached.updated == null
              ? 'Chưa có bản lưu.'
              : 'Bản lưu trên máy';
        });
      } catch (_) {
        if (repo == null ||
            !source.isConfigured ||
            !source.matches(await config())) {
          rethrow;
        }
      }
      if (repo == null || !source.isConfigured || !mounted) return;
      try {
        await repo.refresh();
        final fresh = await read();
        if (!mounted) return;
        if (!source.matches(fresh.source)) throw StateError('Đã đổi kết nối.');
        setState(() {
          _cache = fresh;
          _status = 'Đã đồng bộ';
        });
      } catch (_) {
        final current = await config();
        if (!mounted) return;
        if (!source.matches(current)) {
          setState(() {
            _cache = null;
            _status = 'Đã đổi tài khoản. Mở lại để xem.';
          });
          return;
        }
        setState(() {
          _failed = true;
          _status = _cache?.updated == null
              ? 'Chưa đọc được Drive.'
              : 'Không kết nối được. Bản lưu có thể đã cũ';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _cache = null;
          _status = 'Chưa đọc được dữ liệu Drive.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_offline) return const SizedBox.shrink();
    final cache = _cache;
    final updated = cache?.updated;
    final old =
        updated != null && calendarDay(updated) != calendarDay(widget.clock());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Drive · Chỉ xem', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          [
            if (old && _failed) 'Không kết nối được',
            if (old) 'Bản lưu đã cũ' else _status ?? 'Đang đọc bản lưu…',
            if (updated != null) shortStamp(wallStamp(updated)),
          ].join(' · '),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (cache != null &&
            updated != null &&
            cache.tasks.isEmpty &&
            !old &&
            !_failed)
          const Text('Không có việc Drive hôm nay.'),
        for (final row in cache?.tasks ?? const [])
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.cloud_outlined),
            title: Text(row['title']?.toString() ?? ''),
            subtitle: Text(row['ai']?.toString() ?? ''),
          ),
      ],
    );
  }
}
