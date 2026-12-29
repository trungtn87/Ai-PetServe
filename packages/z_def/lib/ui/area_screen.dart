import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

import 'area_session.dart';
import 'area_rank.dart';
import '../core/catalog.dart';
import '../core/config.dart';
import '../core/game.dart';
import '../core/progress.dart';
import 'art.dart';
import 'boss_intro.dart';
import 'board_fx.dart';
import 'board_painter.dart';
import 'fx_kit.dart';
import 'palette.dart';
import 'command_view.dart';
import 'pieces.dart';
import 'steel.dart';
import 'zones.dart';

class AreaScreen extends StatefulWidget {
  const AreaScreen({
    super.key,
    required this.progress,
    required this.initial,
    this.session,
    this.id,
  });
  final AreaSession? session;
  final int? id;
  final Progress progress;
  final (AreaRun, AreaMarks) initial;
  @override
  State<AreaScreen> createState() => _AreaScreenState();
}

class _AreaScreenState extends State<AreaScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  AreaSession? get session => widget.session;
  AreaPay? pay;
  int _xpBefore = 0;
  late int _speed = widget.progress.areas.speed;
  void _save() {
    if (!run.done) session?.checkpoint(run);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && run.arranging) _save();
  }

  late final Ticker _ticker = createTicker(_frame);
  final _grid = GlobalKey();
  late AreaRun run;
  late AreaMarks marks;
  AreaGame get game => run.board;
  BoardFx fx = BoardFx();
  bool swapping = false, upgrading = false;
  int _intro = 0;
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
    WidgetsBinding.instance.addObserver(this);
    _open(widget.initial.$1, widget.initial.$2);
    if (game.fighting) _play();
    FrameMeter.watch();
  }

  void _open(AreaRun next, AreaMarks goals) {
    run = next;
    marks = goals;
    count = 1;
    _xpBefore = widget.progress.command.xp;
    pay = null;
    fx = BoardFx();
    _clear();
    ZArt.focus(this, sheetsFor(game));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopTimer?.cancel();
    _ticker.dispose();
    FrameMeter.leave();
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
    _save();
    _play();
  }

  void _play() {
    _clear();
    ZArt.focus(this, sheetsFor(game));
    if (game.mother != null) {
      _intro = BossIntro.length;
      game.progress.buzzHard();
    }
    units = 0;
    last = Duration.zero;
    _ticker.start();
    setState(() {});
  }

  void _frame(Duration elapsed) {
    // Khi máy chậm chỉ chạy tối đa 6 nhịp liên tục. Mọi nhịp luật
    // vẫn đi qua step, không nhảy tick theo đồng hồ.
    final delta = min(100000, (elapsed - last).inMicroseconds);
    last = elapsed;
    if (_intro > 0) {
      setState(() => _intro = max(0, _intro - delta));
      return;
    }
    units += delta * hz * _speed;
    if (units < 1000000) {
      fx.pace.value = units / 1000000;
      return;
    }
    final before = passed, turn = game;
    for (
      var i = 0;
      i < 6 && units >= 1000000 && !run.done && game.fighting;
      i++
    ) {
      units -= 1000000;
      fx.remember(game);
      run.step();
    }
    // Máy vừa hết chậm chỉ được bù tối đa một nhịp.
    units = min(units, 1000000);
    if (session != null && (turn.over || turn.mother?.core.hp == 0)) {
      if (session!.recordTurn(turn)) {
        widget.progress.buzzHard();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Đã hạ ${turn.bossKind.label}')));
        if (!turn.over && (before || !passed)) _save();
      }
    }
    if (!before && passed) {
      session?.checkPass(run);
      if (!run.done && !run.arranging) _save();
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
      if (run.done) {
        _cancelStop();
        pay = session?.finish(run);
      } else {
        _save();
      }
      fx = BoardFx();
      ZArt.focus(this, sheetsFor(game));
    } else {
      if (!game.progress.reduced) fx.observe(game);
      fx.pace.value = min(1, units / 1000000);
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
      run.stop();
      pay = session?.finish(run);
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
            child: run.done
                ? _result()
                : Stack(
                    children: [
                      _playing(),
                      if (_intro > 0)
                        Positioned.fill(
                          child: BossIntro(
                            game.bossKind,
                            tip: game.bossKind.tip,
                            time: 1 - _intro / BossIntro.length,
                            still: game.progress.reduced,
                            onSkip: () => setState(() => _intro = 0),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    ),
  );

  void _leave() {
    _ticker.stop();
    _save();
    Navigator.pop(context);
  }

  Widget _playing() {
    final to = confirm ?? hover, add = source;
    final drop = to == null || add == null
        ? null
        : run.planDrop(add, game.at(to), swap: swapping);
    final range = drop == null ? null : game.previewDrop(drop, to!);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Column(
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
        colors: on ? GcColors.selected : GcColors.steel,
        child: Center(
          heightFactor: 1,
          child: _line(title, color: on ? GcColors.core : GcColors.text),
        ),
      );

  Widget _status() => SteelPlate(
    radius: 12,
    colors: const [GcColors.panel, GcColors.ink],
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
                    borderRadius: BorderRadius.circular(3),
                    color: [GcColors.core, GcColors.text, GcColors.energy][i],
                    backgroundColor: GcColors.edge,
                  ),
                  _line(
                    '${const ["Qua", "Bạc", "Vàng"][i]} $goal',
                    size: 12,
                    color: run.score.total >= goal
                        ? GcColors.core
                        : GcColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _board(Tower? range) => _listener(
    Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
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
        ),
        const Align(alignment: Alignment(-1, -.88), child: FrameTag()),
      ],
    ),
  );

  Widget _battle() => Row(
    children: [
      Expanded(flex: 2, child: _stopButton()),
      for (var i = 1; i <= 3; i++)
        Expanded(
          child: _button(
            '×$i',
            () => setState(() {
              _speed = i;
              if (session != null) {
                widget.progress.areas.speed = i;
                _save();
              }
            }),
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
                run.area.maxCount(w) == 1
                    ? null
                    : () => setState(
                        () => count = count % run.area.maxCount(w) + 1,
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

  Widget _icon(TowerType t, double size) => TowerIcon(
    t,
    coating: widget.progress.command.paint(t),
    size: size,
    tier: towerTier(game.progress.level(t)),
  );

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

  Widget _opened(int id) {
    final e = widget.progress.areas.entries[id]!;
    if (e.pending != null) {
      return _line(
        'Khu $id · ${session!.failed.contains(id) ? "Chưa tính được mốc" : "Máy đang đánh thử"}',
      );
    }
    final a = e.build(widget.progress);
    return _line('Khu $id · ${a.map.label} · ${a.lead.label}');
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
    final entry = widget.progress.areas.entries[widget.id];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (entry != null && entry.medal > 0)
            AreaMedal(
              s.total >= marks.gold
                  ? 3
                  : s.total >= marks.silver
                  ? 2
                  : passed
                  ? 1
                  : 0,
              size: 48,
            ),
          Center(
            child: _line(
              passed ? 'Đủ điểm qua khu!' : 'Đã qua ${run.wave - 1} đợt',
              size: 21,
            ),
          ),
          Center(
            child: _line('${s.total} điểm', size: 32, color: GcColors.energy),
          ),
          if (pay != null && session != null)
            CommandResult(widget.progress, _xpBefore, session!.save),
          if (entry != null) ...[
            _line('Trụ ${run.wave - 1} đợt · +${pay?.parts ?? 0} linh kiện'),
            if (pay?.record == true)
              _line('Kỷ lục mới của khu ${entry.id}', color: GcColors.core),
            if (pay?.first == true && entry.boss)
              _line(
                '+1 lõi ${BossKind.at(entry.region).label}',
                color: GcColors.energy,
              ),
            const SizedBox(height: 12),
            AreaRank(entry, latest: pay),
          ] else ...[
            const SizedBox(height: 14),
            _milestones(),
          ],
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
          if (pay != null && pay!.opened.isNotEmpty) ...[
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: session!,
              builder: (_, _) => SteelPlate(
                outline: GcColors.core,
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    _line(
                      'Mở thêm ${pay!.opened.length} khu',
                      size: 17,
                      color: GcColors.core,
                    ),
                    for (final id in pay!.opened) _opened(id),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          MainButton(
            'Đánh lại cùng súng',
            onTap: () => setState(
              () => _open(
                session?.start(widget.id!) ?? AreaRun(run.area, effects: true),
                marks,
              ),
            ),
          ),
          MainButton(
            'Về bản đồ',
            colors: const [GcColors.tealTop, GcColors.tealBottom],
            onTap: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}
