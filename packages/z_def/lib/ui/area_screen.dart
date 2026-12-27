import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

import '../core/area_bot.dart';
import '../core/catalog.dart';
import '../core/config.dart';
import '../core/game.dart';
import '../core/progress.dart';
import '../core/storage.dart';
import 'area_ranking.dart';
import 'boss_intro.dart';
import 'art.dart';
import 'board_fx.dart';
import 'board_painter.dart';
import 'palette.dart';
import 'pieces.dart';
import 'steel.dart';
import 'zones.dart';

/// Chỉ giữ tốc độ trong phiên mở ứng dụng.
int _speed = 2;

class AreaScreen extends StatefulWidget {
  const AreaScreen({
    super.key,
    required this.progress,
    required this.initial,
    this.campaign,
    this.id,
    this.clock,
  });
  final Progress progress;
  final (AreaRun, AreaMarks) initial;
  final Campaign? campaign;
  final int? id;
  final DateTime Function()? clock;
  @override
  State<AreaScreen> createState() => _AreaScreenState();
}

class _AreaScreenState extends State<AreaScreen>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_frame);
  final _grid = GlobalKey();
  late AreaRun run;
  late AreaMarks marks;
  AreaGame get game => run.board;
  BoardFx fx = BoardFx();
  bool swapping = false, upgrading = false;
  int count = 1, units = 0;
  Timer? _stopTimer;
  Duration last = Duration.zero;
  int? slot, card, hover, pointer, confirm;
  Offset origin = Offset.zero;
  Offset? finger;
  Tower? get selected => slot == null ? null : game.at(slot!);
  Tower? get source => card == null ? selected : run.tray[card!];
  RenderBox get box => _grid.currentContext!.findRenderObject()! as RenderBox;
  bool get passed => run.score.total >= marks.pass;

  @override
  void initState() {
    super.initState();
    _open(widget.initial.$1, widget.initial.$2);
    if (game.fighting) _startClock();
  }

  int _intro = 0;
  AreaPay? pay;
  DateTime get _now => (widget.clock ?? DateTime.now)();

  Future<bool> _save() async {
    if (widget.campaign == null) return true;
    try {
      await widget.campaign!.save();
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Chưa lưu được ván'),
            action: SnackBarAction(
              label: 'Thử lại',
              onPressed: () => _persist(),
            ),
          ),
        );
      }
      return false;
    }
  }

  Future<void> _persist() async {
    if (widget.id != null && !run.done) {
      widget.progress.areas.save(widget.id!, run);
    }
    final pending = game;
    final start = pending.fighting && !run.done;
    if (await _save() &&
        mounted &&
        start &&
        pending == game &&
        game.fighting &&
        !run.done &&
        !_ticker.isActive) {
      _startClock();
    }
  }

  void _finish() {
    _cancelStop();
    if (widget.id != null) {
      pay = widget.progress.finishArea(widget.id!, run, _now);
    }
    unawaited(_save());
  }

  void _account(AreaGame battle) {
    if (widget.campaign == null) return;
    final won = battle.phase == Phase.won;
    widget.progress.tally(_now, {
      Quest.purge: battle.killed,
      if (won) Quest.hold: battle.count,
    });
    if (battle.mother?.core.hp == 0) {
      widget.progress.felled(battle.bossKind);
      widget.progress.buzzHard();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Đã hạ ${battle.bossKind.label}')));
    }
  }

  void _open(AreaRun next, AreaMarks goals) {
    run = next;
    marks = goals;
    count = 1;
    pay = null;
    fx = BoardFx();
    _clear();
    ZArt.focus(this, sheetsFor(game));
  }

  @override
  void dispose() {
    _stopTimer?.cancel();
    _ticker.dispose();
    ZArt.release(this);
    super.dispose();
  }

  void _clear() {
    _shown = pointer = card = slot = hover = confirm = null;
    finger = null;
    upgrading = swapping = false;
  }

  void _begin() {
    if (!run.begin(count)) return;
    _clear();
    ZArt.focus(this, sheetsFor(game));
    setState(() {});
    if (widget.campaign == null) {
      _startClock();
    } else {
      unawaited(_persist());
    }
  }

  void _startClock() {
    units = 0;
    last = Duration.zero;
    _intro = game.mother == null ? 0 : BossIntro.length;
    if (_intro > 0) widget.progress.buzzHard();
    _ticker.start();
    setState(() {});
  }

  void _frame(Duration elapsed) {
    if (_intro > 0) {
      setState(() => _intro = max(0, _intro - (elapsed - last).inMicroseconds));
      last = elapsed;
      return;
    }
    final battle = game;
    // Khi máy chậm chỉ chạy tối đa 6 nhịp liên tục. Mọi nhịp luật
    // vẫn đi qua step, không nhảy tick theo đồng hồ.
    units += min(100000, (elapsed - last).inMicroseconds) * hz * _speed;
    last = elapsed;
    if (units < 1000000) return;
    final before = passed;
    for (
      var i = 0;
      i < 6 && units >= 1000000 && !run.done && game.fighting;
      i++
    ) {
      units -= 1000000;
      run.step();
    }
    // Máy vừa hết chậm chỉ được bù tối đa một nhịp.
    units = min(units, 1000000);
    if (!before && passed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đủ điểm qua khu!'),
          duration: Duration(seconds: 2),
        ),
      );
    }
    if (run.done || run.arranging) {
      _ticker.stop();
      count = 1;
      _account(battle);
      if (run.done) {
        _finish();
      } else {
        unawaited(_persist());
      }
      fx = BoardFx();
      ZArt.focus(this, sheetsFor(game));
    } else if (!game.progress.reduced) {
      fx.observe(game);
    }
    setState(() {});
  }

  void _cancelStop() {
    _stopTimer?.cancel();
    _stopTimer = null;
  }

  Widget _stopButton() => _button(
    _stopTimer == null ? 'Dừng' : 'Chốt ván?',
    _stop,
    on: _stopTimer != null,
  );

  void _stop() {
    if (_stopTimer == null) {
      setState(() {
        _stopTimer = Timer(
          const Duration(seconds: 3),
          () => setState(_cancelStop),
        );
      });
      return;
    }
    _cancelStop();
    _ticker.stop();
    setState(() {
      _clear();
      if (game.fighting) _account(game);
      run.stop();
      _finish();
    });
  }

  int? _hit(Offset p) {
    final size = box.size;
    if (!(Offset.zero & size).contains(p)) return null;
    int? pick;
    var distance = .8;
    for (final s in game.positions) {
      final d = Offset(
        p.dx * columns / size.width - slotColumn(s) + .5,
        p.dy * wallRow / size.height - slotRow(s) + .5,
      ).distance;
      if (d < distance) {
        distance = d;
        pick = s;
      }
    }
    return pick;
  }

  void _down(PointerDownEvent e, {int? index}) {
    if (!run.arranging || pointer != null) return;
    pointer = e.pointer;
    origin = e.position;
    if (index != null) {
      setState(() {
        card = index;
        slot = confirm = null;
        swapping = upgrading = false;
      });
    }
  }

  void _drag(PointerMoveEvent e) {
    if (e.pointer != pointer ||
        (finger == null && (origin - e.position).distance <= 12)) {
      return;
    }
    final p = box.globalToLocal(e.position);
    setState(() {
      if (finger == null && card == null) {
        final start = _hit(box.globalToLocal(origin));
        if (start == null || game.at(start) == null) return;
        slot = start;
      }
      if (source == null) return;
      finger = p;
      hover = _hit(p);
      confirm = null;
    });
  }

  void _up(PointerUpEvent e, {bool tray = false}) {
    if (pointer != e.pointer) return;
    pointer = null;
    final drag = finger != null;
    if (!drag && tray) return;
    final to = _hit(box.globalToLocal(e.position));
    setState(() {
      if (to == null) {
        _clear();
      } else if (upgrading) {
        run.upgrade(to);
        _clear();
      } else if (source == null || to == slot) {
        _clear();
        if (game.at(to) != null) slot = to;
      } else {
        final drop = run.planDrop(source!, game.at(to), swap: swapping);
        if (drop.action == AreaAction.fuse &&
            (!drag || hover != to || _shown != to)) {
          confirm = to;
        } else {
          _place(to);
        }
      }
      finger = null;
      hover = null;
      _shown = null;
    });
  }

  void _place(int to) {
    if (card != null) {
      run.put(card!, to, swap: swapping);
    } else {
      run.move(slot!, to, swap: swapping);
    }
    _clear();
  }

  // Kéo quá nhanh để bảng quà kịp hiện thì cần bấm Ghép.
  int? _shown;
  Widget _listener(Widget child, {int? index}) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (e) => _down(e, index: index),
    onPointerMove: _drag,
    onPointerUp: (e) => _up(e, tray: index != null),
    onPointerCancel: (e) {
      if (e.pointer == pointer) setState(_clear);
    },
    child: child,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: GcColors.background,
    body: SafeArea(
      child: DefaultTextStyle(
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
          color: GcColors.text,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: run.done ? _result() : _playing(),
          ),
        ),
      ),
    ),
  );

  Future<void> _askLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: GcColors.panel,
        title: Text(widget.id == null ? 'Bỏ ván này?' : 'Về bản đồ?'),
        content: widget.id == null
            ? null
            : Text(
                game.fighting
                    ? 'Lần sau sẽ đánh lại lượt này với đúng cách xếp đã chọn.'
                    : 'Ván đang dở sẽ được giữ lại.',
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Chơi tiếp'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(widget.id == null ? 'Bỏ ván' : 'Về bản đồ'),
          ),
        ],
      ),
    );
    if (!mounted || leave != true) return;
    if (widget.id != null && run.arranging) {
      widget.progress.areas.save(widget.id!, run);
      if (!await _save() || !mounted) return;
    }
    if (mounted) Navigator.pop(context);
  }

  Widget _playing() {
    final to = confirm ?? hover, add = source;
    final drop = to == null || add == null
        ? null
        : run.planDrop(add, game.at(to), swap: swapping);
    final range = drop == null ? null : game.previewDrop(drop, to!);
    final intro = _intro > 0
        ? Stack(
            fit: StackFit.expand,
            children: [
              _board(null),
              BossIntro(
                game.bossKind,
                tip: game.bossKind.tip,
                time: 1 - _intro / BossIntro.length,
                still: game.progress.reduced,
                onSkip: () => setState(() => _intro = 0),
              ),
            ],
          )
        : null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askLeave();
      },
      child:
          intro ??
          Column(
            children: [
              _status(),
              Expanded(
                child: ClipRect(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 18, 12, 2),
                    child: _board(range),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(7, 2, 7, 5),
                child: game.fighting ? _battle() : _setup(drop?.action, range),
              ),
            ],
          ),
    );
  }

  Widget _line(String text, {double size = 14, Color color = GcColors.text}) =>
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          maxLines: 1,
          style: TextStyle(
            color: color,
            fontSize: size,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
  Widget _button(String title, VoidCallback? tap, {bool on = false}) =>
      SteelTap(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        onTap: tap,
        outline: on ? GcColors.core : null,
        child: Center(
          heightFactor: 1,
          child: _line(title, color: on ? GcColors.core : GcColors.text),
        ),
      );

  Widget _status() => SteelPlate(
    radius: 12,
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              flex: 4,
              child: _line(
                '${run.score.total} điểm',
                size: 19,
                color: GcColors.energy,
              ),
            ),
            Expanded(flex: 3, child: _line('Đợt ${run.wave}')),
            Expanded(
              flex: 4,
              child: _line(
                'Tường ${game.wall}/${game.maxWall}',
                color: GcColors.core,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        _milestones(),
      ],
    ),
  );
  Widget _milestones() {
    final goals = [marks.pass, marks.silver, marks.gold];
    return Row(
      children: [
        for (final (i, goal) in goals.indexed)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(
                children: [
                  LinearProgressIndicator(
                    value:
                        ((run.score.total - (i == 0 ? 0 : goals[i - 1])) /
                                max(1, goal - (i == 0 ? 0 : goals[i - 1])))
                            .clamp(0.0, 1.0),
                    minHeight: 5,
                    color: [GcColors.core, GcColors.text, GcColors.energy][i],
                    backgroundColor: GcColors.edge,
                  ),
                  _line(
                    '${const ["Qua", "Bạc", "Vàng"][i]} $goal',
                    size: 12,
                    color: run.score.total >= goal
                        ? GcColors.pulse
                        : GcColors.text,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _board(Tower? range) => _listener(
    CustomPaint(
      key: _grid,
      size: Size.infinite,
      painter: BoardPainter(
        game,
        confirm ?? (finger == null ? slot : hover),
        source?.type ?? run.next,
        Theme.of(context).textTheme.bodyMedium!,
        fx: fx,
        rangePreview: range,
        dragging: finger == null ? null : source,
        hover: hover == null ? null : game.at(hover!),
        finger: finger,
      ),
    ),
  );

  Widget _battle() => Row(
    children: [
      Expanded(flex: 2, child: _stopButton()),
      for (var i = 1; i <= 3; i++)
        Expanded(
          child: _button(
            '×$i',
            () => setState(() => _speed = i),
            on: _speed == i,
          ),
        ),
    ],
  );

  Widget _setup(AreaAction? action, Tower? range) {
    final w = run.wave;
    final waves = switch (count) {
      1 => '$w',
      2 => '$w và ${w + 1}',
      _ => '$w, ${w + 1} và ${w + 2}',
    };
    return Column(
      children: [
        SizedBox(height: 53, child: _actions(action, range)),
        Row(
          children: [
            for (var i = 0; i < max(3, run.tray.length); i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  child: i >= run.tray.length
                      ? const SteelPlate(child: SizedBox(height: 46))
                      : _listener(
                          Semantics(
                            button: true,
                            label: run.tray[i].label,
                            child: SteelPlate(
                              key: Key('area-card-$i'),
                              radius: 12,
                              outline: card == i ? GcColors.core : null,
                              child: Center(
                                child: Stack(
                                  children: [
                                    _icon(run.tray[i].type, 46),
                                    if (run.tray[i].battleLevel > 1)
                                      Positioned(
                                        right: 0,
                                        bottom: 0,
                                        child: ColoredBox(
                                          color: GcColors.edge,
                                          child: _line(
                                            ' ${run.tray[i].battleLevel} ',
                                            size: 12,
                                            color: GcColors.energy,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          index: i,
                        ),
                ),
              ),
            SizedBox(
              width: 53,
              child: Column(
                children: [_line('Kế tiếp', size: 11), _icon(run.next, 34)],
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: _button(
                'Nâng · ${run.chips}',
                run.chips == 0
                    ? null
                    : () => setState(() {
                        if (slot != null && run.upgrade(slot!)) {
                          _clear();
                          return;
                        }
                        final enable = !upgrading;
                        _clear();
                        upgrading = enable;
                      }),
                on: upgrading,
              ),
            ),
            Expanded(
              child: _button(
                'Gộp $count',
                !run.canGroup(2)
                    ? null
                    : () => setState(
                        () => count = run.canGroup(count + 1) ? count + 1 : 1,
                      ),
                on: count > 1,
              ),
            ),
            Expanded(child: _stopButton()),
          ],
        ),
        MainButton(
          'Đánh đợt $waves${count == 1 ? "" : ", điểm ×1,5"}',
          onTap: run.ready ? _begin : null,
        ),
      ],
    );
  }

  Widget _icon(TowerType t, double size) =>
      TowerIcon(t, size: size, tier: towerTier(game.progress.level(t)));

  Widget _actions(AreaAction? action, Tower? range) {
    final t = source, to = confirm ?? hover;
    final n = range == null ? 0 : game.coverage(range).length;
    if (action == AreaAction.fuse && t != null) {
      final keep = range!;
      if (hover != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && hover == to && source == t) _shown = to;
        });
      }
      final f = recipeFor(keep.type, t.type);
      final name = f != null && game.progress.recipes.contains(f)
          ? f.label
          : pairedName(keep.type, t.type);
      return Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _line(
                  '$name · +2 lượt nâng · $n ô đường',
                  color: GcColors.energy,
                ),
                _line(t.type.effectOn(keep.type), size: 12),
              ],
            ),
          ),
          if (confirm != null) ...[
            _button('Hủy', () => setState(_clear)),
            _button(
              'Ghép',
              () => setState(() {
                _place(to!);
              }),
              on: true,
            ),
          ],
        ],
      );
    }
    if (range != null) {
      final label = switch (action) {
        AreaAction.upgrade => 'Nâng lên cấp ${range.battleLevel}',
        AreaAction.swap => 'Đổi chỗ',
        _ => 'Đặt',
      };
      return _line(
        '$label · ${range.type.label} · $n ô đường',
        color: GcColors.core,
      );
    }
    if (upgrading || swapping) {
      return _line(
        upgrading ? 'Chạm súng cần nâng' : 'Chạm ô muốn đổi',
        color: GcColors.core,
      );
    }
    if (card != null) {
      return Row(
        children: [
          Expanded(child: _line(run.tray[card!].label)),
          if (run.tray[card!].battleLevel == 3)
            _button('Đổi chỗ', () => setState(() => swapping = true)),
          _button(
            'Bỏ súng',
            () => setState(() {
              run.discard(card!);
              _clear();
            }),
          ),
        ],
      );
    }
    if (t != null) {
      final options = Module.values.where((m) => game.canSwitch(t, m));
      return Row(
        children: [
          Expanded(child: _line('${t.label} · ${t.battleLevel}')),
          if (t.module != null)
            Expanded(
              child: _button(
                '↻ ${t.module!.label}',
                options.isEmpty
                    ? null
                    : () => setState(() => run.equip(slot!, options.first)),
              ),
            ),
          _button('Đổi chỗ', () => setState(() => swapping = true)),
        ],
      );
    }
    if (run.area.bossAt(run.wave)) {
      return _line(
        'Trùm · ${run.area.bossKind.label} · Không gộp đợt',
        color: GcColors.energy,
      );
    }
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final type in run.area.kinds)
              Semantics(label: type.label, child: _icon(type, 30)),
            const SizedBox(width: 8),
            Flexible(
              child: _line('Quái chính · ${run.area.lead.label}', size: 13),
            ),
          ],
        ),
        if (!run.ready)
          Flexible(
            child: _line(
              'Xếp hoặc bỏ bớt · Khay giữ 3 súng',
              size: 11,
              color: GcColors.energy,
            ),
          ),
      ],
    );
  }

  Widget _result() {
    final s = run.score;
    Widget row(String label, int score) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Align(alignment: Alignment.centerLeft, child: _line(label)),
          ),
          _line('$score', color: GcColors.core),
        ],
      ),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: _line(
              passed ? 'Đủ điểm qua khu!' : 'Đã qua ${run.wave - 1} đợt',
              size: 21,
            ),
          ),
          Center(
            child: _line('${s.total} điểm', size: 32, color: GcColors.energy),
          ),
          const SizedBox(height: 14),
          _milestones(),
          const SizedBox(height: 20),
          SteelPlate(
            padding: const EdgeInsets.all(15),
            child: Column(
              children: [
                _line('Điểm từ đâu', size: 18),
                row('Hạ trên vạch ×2', s.above.round()),
                row('Hạ dưới vạch', s.total - s.wall - s.above.round()),
                row('Giữ tường', s.wall),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (pay case final award?) ...[
            _line(
              'Mở thêm ${award.opened} khu · +${award.parts} linh kiện',
              color: GcColors.energy,
            ),
            if (award.first && run.area.boss)
              _line('+1 lõi ${run.area.bossKind.label}'),
            AreaRanking(
              widget.progress.areas.entries[widget.id]!,
              latest: award.result,
            ),
          ],
          MainButton(
            'Đánh lại cùng súng',
            onTap: () {
              setState(() => _open(AreaRun(run.area, effects: true), marks));
              unawaited(_persist());
            },
          ),
          _button('Về bản đồ', () => Navigator.pop(context)),
        ],
      ),
    );
  }
}
