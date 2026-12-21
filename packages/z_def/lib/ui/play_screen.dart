import 'dart:async';

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/game.dart';
import 'board_painter.dart';
import 'palette.dart';

abstract interface class ZDefStorage {
  Future<int?> read();
  Future<void> saveBest(int hp);
}

class ZDefHome extends StatefulWidget {
  const ZDefHome({super.key, required this.storage});
  final ZDefStorage storage;

  @override
  State<ZDefHome> createState() => _HomeState();
}

class _HomeState extends State<ZDefHome> {
  late final _scenario = rootBundle
      .loadString('packages/z_def/assets/config.json')
      .then(Scenario.parse);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _scenario,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        return PlayScreen(
          scenario: snapshot.requireData,
          storage: widget.storage,
        );
      }
      return Scaffold(
        appBar: AppBar(title: const Text('Z def')),
        body: Center(
          child: snapshot.hasError
              ? const Text('Không mở được bài thử.')
              : const CircularProgressIndicator(),
        ),
      );
    },
  );
}

enum _Mode { select, move, strike, focus }

String _number(num value) => value.toStringAsFixed(value % 1 == 0 ? 0 : 1);

class PlayScreen extends StatefulWidget {
  const PlayScreen({
    super.key,
    required this.scenario,
    required this.storage,
    this.seed = 1,
  });
  final Scenario scenario;
  final ZDefStorage storage;
  final int seed;

  @override
  State<PlayScreen> createState() => PlayScreenState();
}

class PlayScreenState extends State<PlayScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late Game game;
  late final Ticker _ticker;
  late ThemeData _theme;
  Duration _last = Duration.zero;
  int _units = 0;
  int speed = 1;
  bool paused = false;
  int? best;
  String? _notice;
  bool _storageError = false;
  int? selected;
  TowerType preview = TowerType.gun;
  _Mode _mode = _Mode.select;

  Tower? get _tower => selected == null ? null : game.at(selected!);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_frame);
    _reset();
    unawaited(_readBest());
  }

  Future<void> _readBest() async {
    try {
      final value = await widget.storage.read();
      if (mounted && value != null && value > (best ?? 0)) {
        setState(() => best = value);
      }
    } catch (_) {
      if (mounted) setState(() => _storageError = true);
    }
  }

  Future<void> _save(int hp) async {
    try {
      await widget.storage.saveBest(hp);
      if (mounted) {
        setState(() {
          if (hp > (best ?? 0)) best = hp;
          _storageError = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _storageError = true);
    }
  }

  void _reset() {
    game = Game(widget.scenario, seed: widget.seed, effects: true);
    _units = 0;
    speed = 1;
    paused = false;
    preview = TowerType.gun;
    _clear();
  }

  void _clear() {
    _mode = _Mode.select;
    selected = null;
    _notice = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && !game.over) setState(_pause);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _theme = ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
      colorSchemeSeed: GcColors.pulse,
    );
    // AlarmHost có thể đẩy màn chuông trong cùng Activity.
    if (ModalRoute.isCurrentOf(context) == false && !game.over) _pause();
  }

  void _pause() {
    paused = true;
    _ticker.stop();
  }

  void _run() {
    paused = false;
    if (!_ticker.isActive && game.phase != Phase.prepare) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _frame(Duration elapsed) {
    final micros = (elapsed - _last).inMicroseconds.clamp(0, 100000);
    _last = elapsed;
    advance(micros);
  }

  void advance(int micros) {
    if (paused || game.over || game.phase == Phase.prepare) return;
    _units += micros * hz * speed;
    if (_units < 1000000) return;
    final before = game.phase;
    while (_units >= 1000000 && !game.over) {
      _units -= 1000000;
      game.step();
    }
    _onPhaseChange(before);
    setState(() {});
  }

  void _onPhaseChange(Phase before) {
    if (before == game.phase) return;
    _clear();
    if (game.over) {
      _ticker.stop();
      if (game.wall > (best ?? 0)) unawaited(_save(game.wall));
    }
  }

  void _start() {
    game.start();
    _clear();
    _run();
  }

  void _touch(Offset point, Size size, {bool hold = false}) {
    final col = (point.dx * columns / size.width).floor() + 1;
    final row = (point.dy * wallRow / size.height).floor() + 1;
    _notice = null;
    if (hold) {
      if (row != wallRow || game.at(col) == null || !game.fighting) return;
      _clear();
      selected = col;
      final t = _tower!;
      if (game.overload(col)) {
        _onPhaseChange(Phase.battle);
      } else {
        _notice = t.cooldown > 0
            ? null
            : game.energy < overloadCost
            ? 'Cần 50 điện để quá tải'
            : t.offline > 0
            ? 'Tháp đang dời'
            : 'Chưa có robot trong vùng';
      }
      return;
    }
    switch (_mode) {
      case _Mode.strike:
        if (game.strike(row)) {
          _clear();
          _onPhaseChange(Phase.battle);
        }
        return;
      case _Mode.focus:
        Robot? chosen;
        var distance = size.width / columns * .7;
        for (final r in game.robots) {
          final d = (point - BoardPainter.robotCenter(r, size)).distance;
          if (d < distance) {
            distance = d;
            chosen = r;
          }
        }
        if (chosen != null && game.aim(selected!, Priority.focus, chosen.id)) {
          _mode = _Mode.select;
        }
        return;
      case _Mode.move:
        if (row == wallRow && game.move(selected!, col)) {
          selected = col;
          _mode = _Mode.select;
        }
        return;
      case _Mode.select:
        if (row != wallRow || !slots.contains(col)) {
          _clear();
        } else if (selected == col && _tower != null) {
          _priority();
        } else {
          selected = col;
        }
    }
  }

  void _priority() {
    final t = _tower!;
    if (t.type == TowerType.ice) return;
    _notice = null;
    final p = Priority.values[(t.priority.index + 1) % Priority.values.length];
    if (p == Priority.focus && game.fighting) {
      _mode = _Mode.focus;
    } else {
      game.aim(t.column, p == Priority.focus ? Priority.nearest : p);
    }
  }

  String get _hint {
    if (_notice != null) return _notice!;
    if (_mode == _Mode.move) {
      return game.fighting
          ? 'Chạm ô trống · ngừng bắn 2 giây'
          : 'Chạm ô trống hoặc tháp cần đổi chỗ';
    }
    if (_mode == _Mode.focus) return 'Chạm robot cần tập trung bắn';
    if (_mode == _Mode.strike) {
      return 'Chạm một hàng để Không kích · 80 sát thương';
    }
    final t = _tower;
    if (t == null) {
      if (selected == null) {
        if (game.phase == Phase.rest && game.freeMove) {
          return 'Chạm tháp để dời hoặc đổi chỗ miễn phí 1 lần';
        }
        if (game.towers.length == slots.length) {
          return 'Chạm tháp để đổi ưu tiên · Giữ để quá tải';
        }
        return 'Chạm ô + trên tường để xem vùng bắn';
      }
      return '${preview.label} · ${preview.width} × ${preview.depth} · ${switch (preview) {
        TowerType.gun => '8 sát thương × 5 phát/giây',
        TowerType.cannon => '50 lan 1,2 ô mỗi 2 giây',
        TowerType.ice => 'Làm chậm 40%',
      }}';
    }
    if (game.phase == Phase.rest) {
      return game.freeMove
          ? 'Dời hoặc đổi chỗ miễn phí 1 lần'
          : 'Đã dùng lượt dời miễn phí';
    }
    if (t.cooldown > 0) {
      return '${t.type.label} · Hồi quá tải ${(t.cooldown / hz).ceil()} giây';
    }
    return 'Giữ ${t.type.label} để quá tải · 50 điện · ${switch (t.type) {
      TowerType.gun => '×2 trong 6 giây',
      TowerType.cannon => '3 quả',
      TowerType.ice => 'Đóng băng 2 giây',
    }}';
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: game.over || game.phase == Phase.prepare || paused,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) setState(_pause);
    },
    child: Theme(
      data: _theme,
      child: Scaffold(
        backgroundColor: GcColors.background,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: game.over
                  ? _result()
                  : paused
                  ? _paused()
                  : _play(),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _paused() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text(
        'Đang tạm dừng',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () => setState(_run),
        child: const Text('Chơi tiếp'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Bỏ ván'),
      ),
    ],
  );

  Widget _play() {
    final prepare = game.phase == Phase.prepare;
    final status = prepare
        ? 'Chuẩn bị'
        : game.fighting
        ? 'Đợt ${game.wave}/4 · ${game.wave == 4 ? "Tổng tấn công" : "Giao chiến"}'
        : 'Nghỉ · ${(game.rest / hz).ceil()} giây';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Quay lại',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.arrow_back),
              ),
              const Text(
                'Z def',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              if (game.fighting)
                Text(
                  '${game.waveTick ~/ hz} s',
                  style: gcNumbers.copyWith(color: GcColors.textMuted),
                ),
              TextButton(
                onPressed: () => setState(() => speed = 3 - speed),
                child: Text('×$speed'),
              ),
              IconButton(
                tooltip: 'Tạm dừng',
                onPressed: () => setState(_pause),
                icon: const Icon(Icons.pause_rounded),
              ),
            ],
          ),
          _fit(
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.shield_outlined,
                  color: GcColors.core,
                  size: 18,
                ),
                Text(
                  ' ${game.wall}   ',
                  style: gcNumbers.copyWith(
                    color: GcColors.core,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  status,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 14),
                const Icon(Icons.bolt, color: GcColors.energy, size: 20),
                Text(
                  _number(game.energy),
                  style: gcNumbers.copyWith(
                    color: GcColors.energy,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final size = box.biggest;
                return GestureDetector(
                  key: const Key('z-board'),
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (e) => setState(() => _touch(e.localPosition, size)),
                  onLongPressStart: (e) =>
                      setState(() => _touch(e.localPosition, size, hold: true)),
                  child: CustomPaint(
                    size: size,
                    painter: BoardPainter(
                      game,
                      selected,
                      preview,
                      DefaultTextStyle.of(context).style,
                    ),
                  ),
                );
              },
            ),
          ),
          SizedBox(
            height: 32,
            child: _fit(
              Text(_hint, style: const TextStyle(color: GcColors.text)),
            ),
          ),
          SizedBox(height: 54, child: _actions()),
          const SizedBox(height: 4),
          SizedBox(
            height: 48,
            child: Row(
              children: [
                if (_mode == _Mode.select && selected != null && _tower == null)
                  _button(
                    'Đặt · ${preview.cost}',
                    game.energy >= preview.cost
                        ? () {
                            game.build(selected!, preview);
                          }
                        : null,
                    accent: GcColors.tower(preview),
                  ),
                if (prepare && selected == null)
                  Expanded(
                    child: _fit(
                      Text(
                        _storageError
                            ? 'Không đọc được kỷ lục'
                            : best == null
                            ? 'Tường · 1.000 máu'
                            : 'Kỷ lục · $best máu',
                      ),
                    ),
                  ),
                if (game.fighting)
                  _button(
                    game.airCooldown > 0
                        ? 'Không kích · ${(game.airCooldown / hz).ceil()}s'
                        : 'Không kích',
                    game.airCooldown == 0 && _mode == _Mode.select
                        ? () {
                            _clear();
                            _mode = _Mode.strike;
                          }
                        : null,
                    accent: GcColors.cannon,
                  )
                else
                  _button(
                    prepare ? 'Bắt đầu' : 'Đợt tiếp',
                    _start,
                    accent: GcColors.core,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _fit(Widget child) => Center(
    child: FittedBox(fit: BoxFit.scaleDown, child: child),
  );

  Widget _button(
    String label,
    VoidCallback? action, {
    Color? accent,
    bool active = false,
  }) {
    final color = accent ?? GcColors.text;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: TextButton(
          style: TextButton.styleFrom(
            backgroundColor: accent == GcColors.core
                ? color
                : active
                ? color.withValues(alpha: .19)
                : GcColors.panel,
            foregroundColor: accent == GcColors.core
                ? GcColors.background
                : color,
            side: BorderSide(color: active ? color : GcColors.panelBorder),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: const Size(0, 48),
          ),
          onPressed: action == null
              ? null
              : () => setState(() {
                  _notice = null;
                  action();
                }),
          child: _fit(
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }

  Widget _actions() {
    final t = _tower;
    if (_mode != _Mode.select) {
      return Row(
        children: [
          if (_mode == _Mode.focus)
            _button('Gần nhất', () {
              game.aim(selected!, Priority.nearest);
              _mode = _Mode.select;
            }),
          _button('Hủy', _clear),
        ],
      );
    }
    if (t == null) {
      return Row(
        children: [
          for (final type in TowerType.values)
            _button(
              '${type.label}\n${type.cost} điện',
              () => preview = type,
              accent: GcColors.tower(type),
              active: type == preview,
            ),
        ],
      );
    }
    final canMove =
        game.freeMove ||
        (game.fighting &&
            t.offline == 0 &&
            game.energy >= moveCost &&
            game.towers.length < slots.length);
    return Row(
      children: [
        if (t.type != TowerType.ice)
          _button(
            '${t.priority.label} ↻',
            _priority,
            accent: GcColors.tower(t.type),
          ),
        _button(
          game.fighting ? 'Dời · 25' : 'Dời / đổi',
          canMove ? () => _mode = _Mode.move : null,
        ),
        _button('Bán +${_number(t.type.cost / 2)}', () {
          game.sell(t.column);
          _clear();
        }, accent: GcColors.enemyFast),
      ],
    );
  }

  Widget _result() => SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        Icon(
          Icons.shield_outlined,
          size: 56,
          color: game.wall > 0 ? GcColors.core : GcColors.enemy,
        ),
        Text(
          game.wall > 0 ? 'Chiến thắng' : 'Thất bại',
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        Text('Tường ${game.wall}/1000 · Dư ${_number(game.energy)} điện'),
        if (_storageError)
          const Text('Không lưu được kỷ lục')
        else if (best != null)
          Text('Kỷ lục · $best máu'),
        const Divider(height: 36),
        for (final t in game.history)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${t.type.label} · Cột ${t.column}${t.sold ? " (đã bán)" : ""}',
                    style: TextStyle(color: GcColors.tower(t.type)),
                  ),
                ),
                Text(
                  t.type == TowerType.ice
                      ? '${(t.slowTicks / hz).toStringAsFixed(1)} s làm chậm'
                      : '${t.damage} sát thương',
                ),
              ],
            ),
          ),
        const SizedBox(height: 22),
        FilledButton(
          onPressed: () => setState(_reset),
          child: const Text('Chơi lại'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Trang chủ'),
        ),
      ],
    ),
  );
}
