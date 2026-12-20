import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/game.dart';
import '../core/game_map.dart';
import '../core/replay.dart';
import 'board_painter.dart';
import 'game_data.dart';
import 'palette.dart';
import 'play_screen.dart';
import 'records.dart';

/// Màn vào game: chọn một trong 3 map, mỗi thẻ có kết quả tốt nhất.
class GiuCongHome extends StatefulWidget {
  const GiuCongHome({super.key, this.storage, this.loader, this.seedSource});

  /// Cách lưu kết quả trên máy. Thiếu thì chỉ giữ trong lúc mở game.
  final GiuCongStorage? storage;

  /// Đọc số liệu và map; mặc định đọc từ asset của gói.
  final Future<GiuCongData> Function()? loader;

  /// Seed cho ván mới; mặc định lấy theo đồng hồ.
  final int Function()? seedSource;

  @override
  State<GiuCongHome> createState() => _GiuCongHomeState();
}

class _GiuCongHomeState extends State<GiuCongHome> {
  late final GiuCongStorage _storage = widget.storage ?? MemoryGiuCongStorage();
  GiuCongData? _data;
  GiuCongRecords _records = GiuCongRecords();
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final data = await (widget.loader ?? loadGiuCongData)();
      final records = GiuCongRecords.decode(await _storage.read());
      if (!mounted) return;
      setState(() {
        _data = data;
        _records = records;
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<bool> _save(Replay replay, BestResult result) async {
    final best = _records.add(replay, result);
    await _storage.write(_records.encode());
    if (mounted) setState(() {});
    return best;
  }

  int _seed() => widget.seedSource?.call() ?? DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF;

  void _open(GameMap map) {
    final data = _data!;
    unawaited(Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PlayScreen(config: data.config, map: map, seed: _seed(), onFinished: _save),
    )));
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Theme(
      data: Theme.of(context).copyWith(brightness: Brightness.dark),
      child: Scaffold(
        backgroundColor: GcColors.background,
        appBar: AppBar(
          backgroundColor: GcColors.background,
          foregroundColor: GcColors.text,
          title: const Text('Giữ Cổng — Đấu AI'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(data?.config.label.replaceFirst('Giữ Cổng ', '') ?? '',
                    style: const TextStyle(color: GcColors.textMuted)),
              ),
            ),
          ],
        ),
        body: DefaultTextStyle.merge(
          style: const TextStyle(color: GcColors.text),
          child: _error != null
              ? Center(child: Text('Không mở được game: $_error', textAlign: TextAlign.center))
              : data == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      children: [
                        const Text(
                          'Trước mỗi đợt AI báo trước cánh sẽ đánh. Đọc báo trước rồi đặt tháp cho đúng chỗ.',
                          style: TextStyle(color: GcColors.textMuted),
                        ),
                        const SizedBox(height: 14),
                        for (final map in data.maps) ...[
                          _MapCard(
                            game: Game(config: data.config, map: map, seed: 0),
                            best: _records.best[map.id],
                            onTap: () => _open(map),
                          ),
                          const SizedBox(height: 12),
                        ],
                        for (final entry in data.rejected.entries)
                          Text('Map ${entry.key} hỏng nên không chơi được: ${entry.value}',
                              style: const TextStyle(color: GcColors.enemy)),
                      ],
                    ),
        ),
      ),
    );
  }
}

class _MapCard extends StatelessWidget {
  const _MapCard({required this.game, required this.best, required this.onTap});

  final Game game;
  final BestResult? best;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final map = game.map;
    final best = this.best;
    final bestText = best == null
        ? 'Chưa chơi'
        : best.won
            ? 'Tốt nhất: thắng, lõi còn ${best.coreHp}/${game.config.coreHp}'
            : 'Tốt nhất: thua';
    return Material(
      color: GcColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: GcColors.panelBorder),
      ),
      child: InkWell(
        key: Key('gc-map-${map.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              SizedBox(
                width: 72,
                height: 90,
                child: IgnorePointer(
                  child: CustomPaint(painter: BoardPainter(
                      game: game,
                      alpha: 0,
                      highlightBuild: false,
                      textStyle: DefaultTextStyle.of(context).style,
                    )),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Map ${map.order} · ${map.name}',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(
                      bestText,
                      style: TextStyle(
                        color: best?.won == true ? GcColors.core : GcColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('3 đợt · ${map.slots.length} ô xây',
                        style: const TextStyle(color: GcColors.textMuted, fontSize: 12)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: GcColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
