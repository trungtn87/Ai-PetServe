part of 'play_screen.dart';

class _FusionDrag {
  int? pointer;
  Offset origin = Offset.zero, finger = Offset.zero;
  Tower? source, target;
  bool moved = false, steering = false;
  void clear() {
    pointer = null;
    source = target = null;
    steering = false;
  }
}

extension _FusionControls on PlayScreenState {
  // Theo dõi từ lúc chạm. Pan mặc định cần đi tới 36 điểm mới nhận.
  void _down(PointerDownEvent e) {
    if (_drag.pointer != null || paused) return;
    _drag
      ..pointer = e.pointer
      ..origin = e.localPosition
      ..moved = false;
  }

  void _movePointer(PointerMoveEvent e, Size size) {
    if (_drag.pointer != e.pointer || paused || widget is DeputyPlay) return;
    final point = e.localPosition;
    if (!_drag.moved) {
      final start = _drag.origin;
      if ((point - start).distance <= 12) return;
      final c = (start.dx * columns / size.width).floor() + 1;
      final row = (start.dy * wallRow / size.height).floor() + 1;
      final t = game.at(slotAt(c, row));
      if (_mode != _Mode.select || (!game.fusionOpen && !_driving)) return;
      _drag.moved = true;
      if (game.fusionOpen && t != null && t.readyToFuse && !t.surged) {
        _drag.source = t;
      } else if (_driving) {
        _drag.steering = true;
      } else if (t != null) {
        _updateDrag(() {
          _notice = t.paired
              ? 'Tháp này đã ghép'
              : t.surged
              ? 'Không thể nhập Siêu tháp'
              : t.battleLevel < 3
              ? 'Nâng lên cấp 3 để ghép'
              : 'Tháp đang tạm ngừng';
        });
      }
    }
    if (_drag.steering && _driving) _drive(point, size);
    final add = _drag.source;
    if (add == null) return;
    Tower? closest;
    var distance = .78;
    if ((Offset.zero & size).contains(point)) {
      for (final slot in game.positions) {
        final dx = point.dx * columns / size.width - slotColumn(slot) + .5;
        final dy = point.dy * wallRow / size.height - slotRow(slot) + .5;
        final d = Offset(dx, dy).distance;
        final t = game.at(slot);
        if (d < distance && t != null) {
          closest = t;
          distance = d;
        }
      }
    }
    final keep = closest != null && game.canFuse(closest, add) ? closest : null;
    _updateDrag(() {
      _drag
        ..finger = point
        ..target = keep;
    });
  }

  void _dropPointer(int pointer, {bool cancel = false}) {
    if (pointer != _drag.pointer) return;
    final add = _drag.source, keep = _drag.target;
    _drag.clear();
    if (add == null) return;
    _updateDrag(() {
      if (!cancel &&
          !paused &&
          keep != null &&
          game.fuse(keep.slot, add.slot)) {
        _clear();
        selected = keep.slot;
        game.progress.buzzSoft();
      }
    });
  }

  Widget _fusionPanel(Tower add) {
    final keep = _drag.target;
    final f = keep == null ? null : recipeFor(keep.type, add.type);
    final reverse = keep == null ? null : recipeFor(add.type, keep.type);
    final known = game.progress.recipes.contains(f);
    final title = keep == null
        ? 'Kéo lên tháp sáng viền'
        : known
        ? f!.label
        : pairedName(keep.type, add.type);
    final other =
        reverse?.label ?? (keep == null ? '' : pairedName(add.type, keep.type));
    return SizedBox(
      height: 172,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TowerIcon(
                keep?.type ?? add.type,
                coating: game.progress.command.paint(keep?.type ?? add.type),
                size: 60,
                fusion: known ? f : null,
                tier: keep?.appearance ?? add.appearance,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: _fit(
                  Text(
                    title,
                    style: const TextStyle(
                      color: GcColors.energy,
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (keep != null) ...[
            _fit(
              // Phông của Z không có ký tự mũi tên nên dùng biểu tượng.
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: 'Tiêu hao ${add.type.label}'),
                    const WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Icon(
                          Icons.arrow_forward,
                          size: 18,
                          color: GcColors.core,
                        ),
                      ),
                    ),
                    TextSpan(text: 'Giữ ${keep.type.label}'),
                  ],
                ),
                style: const TextStyle(
                  color: GcColors.core,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _fit(Text(add.type.effectOn(keep.type))),
            if (known) _fit(Text(f!.effect)),
            if (f != null && !known)
              _fit(Text('Học ${f.label} để ra ghép hiếm')),
            _fit(
              Text(
                'Kéo ngược lại để ra $other',
                style: const TextStyle(color: GcColors.pulse),
              ),
            ),
          ] else
            _fit(const Text('Thả ngoài tháp để hủy')),
        ],
      ),
    );
  }
}
