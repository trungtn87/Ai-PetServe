import 'dart:async';

import 'package:flutter/scheduler.dart' show Ticker;

import '../core/progress.dart';
import '../core/storage.dart';

import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/catalog.dart';
import '../core/game.dart';
import 'board_painter.dart';
import 'palette.dart';
import 'evolution_view.dart';
import '../core/evolution.dart';

enum _Mode { select, move, strike, focus }

String _number(num value) => value.toStringAsFixed(
  value % 1 == 0
      ? 0
      : value % .5 == .25
      ? 2
      : 1,
);

class PlayScreen extends StatefulWidget {
  const PlayScreen({
    super.key,
    required this.scenario,
    required this.campaign,
    required this.level,
    required this.loadout,
    this.seed = 1,
    this.next,
    this.prepareChapter,
  });
  final Scenario scenario;
  final Scenario? next;
  final VoidCallback? prepareChapter;
  final Campaign campaign;
  final int level;
  final Loadout loadout;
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
  bool paused = false, _forecastOpen = false;
  Payout? payout;
  Discovery? discovery;
  String? _notice;
  bool _storageError = false;
  int? selected;
  Fusion? fusion;
  TowerType preview = TowerType.gun;
  _Mode _mode = _Mode.select;

  Tower? get _tower => selected == null ? null : game.at(selected!);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_frame);
    _reset();
  }

  Future<void> _save() async {
    try {
      await widget.campaign.save();
      if (mounted) setState(() => _storageError = false);
    } catch (_) {
      if (mounted) setState(() => _storageError = true);
    }
  }

  void _reset() {
    payout = null;
    discovery = null;
    game = Game(
      widget.scenario,
      seed: widget.seed,
      level: widget.level,
      effects: true,
      progress: widget.campaign.progress,
      loadout: widget.loadout,
    );
    _units = 0;
    _forecastOpen = false;
    speed = 1;
    paused = false;
    fusion = game.loadout.towers.isEmpty ? game.loadout.fusion : null;
    preview = fusion?.base ?? game.loadout.towers.first;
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
    if (!_ticker.isActive &&
        game.phase != Phase.prepare &&
        game.phase != Phase.choice &&
        !_forecastOpen) {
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
    if (paused ||
        game.over ||
        game.phase == Phase.prepare ||
        game.phase == Phase.choice ||
        _forecastOpen) {
      return;
    }
    _units += micros * hz * speed;
    if (_units < 1000000) return;
    final before = game.phase;
    while (_units >= 1000000 && !game.over && game.phase != Phase.choice) {
      _units -= 1000000;
      game.step();
    }
    _onPhaseChange(before);
    setState(() {});
  }

  void _onPhaseChange(Phase before) {
    if (before == game.phase) return;
    _clear();
    if (game.phase == Phase.choice) {
      _ticker.stop();
      _units = 0;
    }
    if (game.over) {
      _ticker.stop();
      payout = widget.campaign.progress.finish(
        level: widget.level,
        earnedStars: game.stars,
        killsReward: game.partsFromKills,
        waves: game.durations.length,
        stats: game.matchStats,
      );
      if (payout!.firstWin && stageOf(widget.level) == 5) {
        widget.prepareChapter?.call();
      }
      if (widget.next != null) discovery = payout!.discovery;
      unawaited(_save());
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
    final slot = slotAt(col, row);
    final valid = game.positions.contains(slot);
    _notice = null;
    if (hold) {
      if (!valid || game.at(slot) == null || !game.fighting) return;
      _clear();
      selected = slot;
      final t = _tower!;
      if (game.overload(slot)) {
        _onPhaseChange(Phase.battle);
      } else {
        _notice = t.cooldown > 0
            ? null
            : game.energy < game.overloadPrice
            ? 'Cần 50 nhựa sống để Bùng sức'
            : t.offline > 0
            ? 'Tháp đang tạm ngừng'
            : t.type == TowerType.antiAir
            ? 'Chưa có ong vò vẽ trong vùng'
            : 'Chưa có bọ trong vùng';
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
        if (valid && game.move(selected!, slot)) {
          selected = slot;
          _mode = _Mode.select;
        }
        return;
      case _Mode.select:
        if (!valid) {
          _clear();
        } else if (selected == slot && _tower != null) {
          _priority();
        } else {
          selected = slot;
        }
    }
  }

  void _priority() {
    final t = _tower!;
    if (t.type == TowerType.ice) return;
    _notice = null;
    final choices = [
      Priority.nearest,
      Priority.strongest,
      Priority.weakest,
      Priority.danger,
      if (t.type == TowerType.antiAir) Priority.air,
      Priority.focus,
    ];
    final p = choices[(choices.indexOf(t.priority) + 1) % choices.length];
    if (p == Priority.focus && game.fighting) {
      _mode = _Mode.focus;
    } else {
      game.aim(t.slot, p == Priority.focus ? Priority.nearest : p);
    }
  }

  String get _hint {
    if (_notice != null) return _notice!;
    if (_mode == _Mode.move) {
      return game.fighting
          ? 'Chạm ô trống · ngừng bắn 2 giây'
          : 'Chạm ô trống hoặc tháp cần đổi chỗ';
    }
    if (_mode == _Mode.focus) return 'Chạm vào bọ cần tập trung đánh';
    if (_mode == _Mode.strike) {
      return 'Chạm ${game.progress.skills[Skill.strike] == 5 ? "hàng đầu (2 hàng)" : "một hàng"} để gọi Mưa đá · ${game.stats(Skill.strike).power} sát thương';
    }
    final t = _tower;
    if (t == null) {
      if (selected == null) {
        if (game.phase == Phase.rest && game.freeMove) {
          return 'Chạm tháp để dời hoặc đổi chỗ miễn phí ${game.movesLeft} lần';
        }
        if (game.mother case final m? when m.core.hp > 0) {
          final stage = switch (m.phase) {
            BossPhase.factory => 'Phá túi trứng ở cột 3 và 5',
            BossPhase.shield =>
              'Khiên ${(m.core.shield / 1000).ceil()} · Chặn hai cánh',
            BossPhase.exposed => 'Hở bụng · Tập trung vào cột 4',
          };
          return '${m.core.hp}/${m.core.maxHp} · $stage';
        }
        if (game.towers.length == game.positions.length) {
          return 'Chạm tháp để đổi ưu tiên · Giữ để Bùng sức';
        }
        return 'Chạm ô + trên rào đá để xem vùng bắn';
      }
      if (fusion case final f?) {
        return game.canBuildFusion
            ? '${f.label} · ${f.effect}'
            : 'Chỉ đặt được một tháp ghép cùng lúc';
      }
      final tower = game.preview(selected!, preview);
      final damage = _number(tower.displayDamage);
      return '${preview.label} · ${preview.element.label} · ${tower.width} × ${_number(tower.reach)} · ${switch (preview) {
        TowerType.spore => 'Độc dọc cột · $damage mỗi lớp/giây, tối đa 5 lớp trong 4 giây',
        TowerType.vine => 'Trói bọ nhanh hoặc chúa · $damage mỗi ${_number(1 / tower.rate)} giây',
        TowerType.swamp => 'Bùn chậm ${tower.mudStrength}% · $damage mỗi đòn, kéo Dế trũi lên',
        TowerType.coil => '$damage mỗi ${_number(1 / tower.rate)} giây · 3 × 3, cả Ong vò vẽ',
        TowerType.mortar => '$damage lan 0,8 ô · hàng 8–14, chỉ mặt đất',
        TowerType.gun => '$damage sát thương × ${_number(tower.rate)} phát/giây',
        TowerType.cannon => '$damage lan ${_number(game.splashRadius)} ô mỗi ${_number(1 / tower.rate)} giây',
        TowerType.ice => 'Làm chậm ${game.slow}%',
        TowerType.antiAir => '$damage mỗi ${(1 / tower.rate).toStringAsFixed(2)} giây · đất 30%',
        TowerType.beam => 'Xuyên cột · $damage–${_number(60 * tower.factor * tower.speedFactor)} mỗi giây',
      }}';
    }
    if (game.phase == Phase.rest) {
      return game.freeMove
          ? 'Dời hoặc đổi chỗ miễn phí ${game.movesLeft} lần'
          : 'Đã dùng lượt dời miễn phí';
    }
    if (t.cooldown > 0) {
      return '${t.label} · Hồi Bùng sức ${(t.cooldown / hz).ceil()} giây';
    }
    return 'Giữ ${t.label} để Bùng sức · ${game.overloadPrice} nhựa sống · ${switch (t.type) {
      TowerType.spore || TowerType.vine || TowerType.swamp || TowerType.coil || TowerType.mortar => 'Bắn ngay 1 loạt',
      TowerType.gun => '×2 trong 6 giây',
      TowerType.cannon => '3 quả',
      TowerType.ice => 'Đóng băng 2 giây',
      TowerType.antiAir => 'Tối đa 5 ong vò vẽ',
      TowerType.beam => 'Tối đa trong 6 giây',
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
                  ? _afterBattle()
                  : paused
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        ExcludeSemantics(child: IgnorePointer(child: _play())),
                        ColoredBox(
                          color: GcColors.background.withValues(alpha: .72),
                          child: Center(child: _paused()),
                        ),
                      ],
                    )
                  : game.phase == Phase.choice
                  ? _orders()
                  : _forecastOpen
                  ? _forecast()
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

  Widget _orders() => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.all(20),
    children: [
      const Icon(Icons.water_drop_outlined, size: 42, color: GcColors.energy),
      const Text(
        'Z · Mệnh lệnh chiến thuật',
        textAlign: TextAlign.center,
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 21),
      ),
      const SizedBox(height: 8),
      Text(
        'Đã xong đợt 2 · Rào đá ${game.wall}/${game.maxWall} · ${_number(game.energy)} nhựa sống',
        textAlign: TextAlign.center,
      ),
      const Text(
        'Chọn một lệnh cho trận này',
        textAlign: TextAlign.center,
        style: TextStyle(color: GcColors.textMuted),
      ),
      const SizedBox(height: 16),
      for (final t in game.choices)
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.all(14),
            title: Text(
              t.label,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: GcColors.pulse,
              ),
            ),
            subtitle: Text(game.explain(t)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => setState(() {
              if (!game.choose(t)) return;
              _forecastOpen = t == Tactic.scout;
              _run();
            }),
          ),
        ),
    ],
  );

  Widget _forecast() {
    final groups = <(int, RobotType), List<int>>{};
    for (final r in game.forecast) {
      (groups[(r.tick ~/ hz, r.type)] ??= []).add(r.column);
    }
    final rows = groups.entries.toList();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const Text(
            'Dò tổ · Đợt 3',
            style: TextStyle(
              color: GcColors.pulse,
              fontWeight: FontWeight.bold,
              fontSize: 20,
            ),
          ),
          const Text('Giây xuất hiện · Loại và số lượng · Cột'),
          const Divider(),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) {
                final row = rows[i];
                final columns = row.value.toSet().toList()..sort();
                return ListTile(
                  leading: Text('${row.key.$1} s', style: gcNumbers),
                  title: Text('${row.key.$2.label} × ${row.value.length}'),
                  subtitle: Text('Cột ${columns.join(", ")}'),
                );
              },
            ),
          ),
          FilledButton(
            onPressed: () => setState(() {
              _forecastOpen = false;
              _run();
            }),
            child: const Text('Tiếp tục'),
          ),
        ],
      ),
    );
  }

  Widget _challengeLine() {
    final ok = game.challengeOnTrack;
    final color = ok ? GcColors.energy : GcColors.enemy;
    final status = game.challengeProgress;
    return _fit(
      Semantics(
        label: 'Thử thách ${ok ? "✓" : "✗"} $status',
        excludeSemantics: true,
        child: DefaultTextStyle(
          style: Theme.of(context).textTheme.bodySmall!.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: color,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Thử thách '),
              Icon(
                ok ? Icons.check_rounded : Icons.close_rounded,
                color: color,
                size: 17,
              ),
              Text(' $status'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _play() {
    final prepare = game.phase == Phase.prepare;
    final status = prepare
        ? 'Chuẩn bị'
        : game.fighting
        ? 'Đợt ${game.wave}/${game.scenario.waves.length} · ${game.mother != null
              ? "Kiến chúa"
              : game.wave == game.scenario.waves.length
              ? "Tổng tấn công"
              : "Giao chiến"}'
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
          if (game.challenge != null) _challengeLine(),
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
                  ' ${game.gateWalls.length == 1 ? game.wall : game.gateWalls.join(" · ")}${game.barrier > 0 ? " +${game.barrier}" : ""}   ',
                  style: gcNumbers.copyWith(
                    color: GcColors.core,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  !game.fighting && game.scenario.direction(game.wave) != null
                      ? '$status · Hướng ${game.scenario.direction(game.wave)}'
                      : status,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 14),
                const Icon(
                  Icons.water_drop_outlined,
                  color: GcColors.energy,
                  size: 20,
                ),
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
                      fusion: fusion,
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
                    game.energy >= preview.cost &&
                            (fusion == null || game.canBuildFusion)
                        ? () {
                            if (fusion != null) {
                              if (game.buildFusion(selected!) &&
                                  game.loadout.towers.isNotEmpty) {
                                fusion = null;
                                preview = game.loadout.towers.first;
                              }
                            } else {
                              game.build(selected!, preview);
                            }
                          }
                        : null,
                    accent: GcColors.tower(preview),
                  ),
                if (prepare && selected == null)
                  Expanded(child: _fit(Text('Rào đá · ${game.maxWall} máu'))),
                if (game.fighting)
                  for (final skill in game.loadout.skills) _skill(skill)
                else
                  _button(
                    prepare ? 'Bắt đầu' : 'Đợt tiếp',
                    _start,
                    accent: GcColors.core,
                    primary: true,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _skill(Skill skill) {
    final remaining = game.cooldown(skill);
    final ready = remaining == 0 && _mode == _Mode.select;
    return _button(
      remaining > 0
          ? '${skill.label} · ${(remaining / hz).ceil()}s'
          : skill.label,
      ready
          ? () {
              if (skill == Skill.strike) {
                _clear();
                _mode = _Mode.strike;
              } else if (!game.cast(skill)) {
                _notice = skill == Skill.repair
                    ? 'Rào đá còn nguyên'
                    : 'Chưa có bọ';
              }
            }
          : null,
      accent: skill == Skill.emp
          ? GcColors.slow
          : skill == Skill.repair
          ? GcColors.pulse
          : GcColors.cannon,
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
    bool primary = false,
    String? tooltip,
  }) {
    final color = accent ?? GcColors.text;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: TextButton(
          style: TextButton.styleFrom(
            backgroundColor: primary
                ? color
                : active
                ? color.withValues(alpha: .19)
                : GcColors.panel,
            foregroundColor: primary ? GcColors.background : color,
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
          child: Tooltip(
            message: tooltip ?? label,
            child: _fit(
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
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
          for (final type in game.loadout.towers)
            _button(
              '${type.label}\n${type.element.label} · ${type.cost}',
              () {
                preview = type;
                fusion = null;
              },
              accent: GcColors.tower(type),
              active: fusion == null && type == preview,
            ),
          if (game.loadout.fusion case final f?)
            _button(
              '${f.label}\n${f.cost}',
              !game.canBuildFusion
                  ? null
                  : () {
                      fusion = f;
                      preview = f.base;
                    },
              accent: GcColors.tower(f.base),
              active: fusion == f,
            ),
        ],
      );
    }
    final canMove =
        game.freeMove ||
        (game.fighting &&
            t.offline == 0 &&
            game.energy >= game.movePrice &&
            game.towers.length < game.positions.length);
    return Row(
      children: [
        _button(
          t.upgradeCost == null
              ? 'Cấp trận\n3 / 3'
              : 'Nâng ${t.battleLevel + 1}\n${_number(t.upgradeCost!)} nhựa sống',
          t.upgradeCost != null &&
                  t.offline == 0 &&
                  game.energy >= t.upgradeCost!
              ? () {
                  if (game.upgrade(t.slot)) {
                    _notice = 'Cấp trận ${t.battleLevel} · Ngừng bắn 1 giây';
                  }
                }
              : null,
          accent: GcColors.core,
          tooltip: t.upgradeCost == null
              ? null
              : '${t.nextEffect} · Ngừng bắn 1 giây',
        ),
        if (game.fighting)
          _button(
            'Bùng sức\n${game.overloadPrice} nhựa sống',
            t.cooldown == 0 &&
                    t.offline == 0 &&
                    game.energy >= game.overloadPrice
                ? () {
                    if (game.overload(t.slot)) {
                      _onPhaseChange(Phase.battle);
                    } else {
                      _notice = 'Chưa có mục tiêu phù hợp';
                    }
                  }
                : null,
            accent: GcColors.energy,
          ),
        if (t.type != TowerType.ice)
          _button(
            t.type == TowerType.vine && t.priority == Priority.nearest
                ? 'Nhanh nhất ↻'
                : '${t.priority.label} ↻',
            _priority,
            accent: GcColors.tower(t.type),
          ),
        _button(
          game.fighting ? 'Dời · ${game.movePrice}' : 'Dời / đổi',
          canMove ? () => _mode = _Mode.move : null,
        ),
        _button('Bán +${_number(t.refund)}', () {
          game.sell(t.slot);
          _clear();
        }, accent: GcColors.enemyFast),
      ],
    );
  }

  Widget _afterBattle() {
    final d = discovery;
    if (d == null) return _result();
    final plan = MutationPlan(
      widget.next!,
      widget.campaign.progress.evolution.at(widget.level + 1),
    );
    return DiscoveryView(
      discovery: d,
      robots: plan.affected[d.mutation] ?? {},
      onWorkshop: () => Navigator.pop(context, true),
      onContinue: () => setState(() => discovery = null),
    );
  }

  Widget _result() => SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        Text(
          widget.level <= 5
              ? 'BÀI ${widget.level}'
              : 'CHƯƠNG ${chapterOf(widget.level)} · BÀI ${stageOf(widget.level)}',
          style: const TextStyle(color: GcColors.textMuted, letterSpacing: 2),
        ),
        const SizedBox(height: 8),
        Text(
          game.wall > 0 ? 'Chiến thắng' : 'Thất bại',
          style: TextStyle(
            color: game.wall > 0 ? GcColors.core : GcColors.enemy,
            fontSize: 28,
            fontWeight: FontWeight.bold,
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 3; i++)
              Icon(
                i < game.stars
                    ? Icons.star_rounded
                    : Icons.star_outline_rounded,
                color: i < game.stars ? GcColors.energy : GcColors.textMuted,
                size: 42,
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, reason) in game.starReasons.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    'Sao ${i + 1} · ${i < game.stars ? "Đạt" : "Trượt"} · $reason',
                    style: TextStyle(
                      color: i < game.stars ? GcColors.core : GcColors.enemy,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (game.phase == Phase.lost)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(game.lossHint, textAlign: TextAlign.center),
          ),
        if (payout case final result?) ...[
          Text(
            '+${result.parts} hạt giống',
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w700,
              color: GcColors.pulse,
            ),
          ),
          if (chapterOf(widget.level) >= 12 && stageOf(widget.level) == 5) ...[
            if (result.firstWin)
              Text('Ngọc · ${Gem.drop(widget.level, 0).label}'),
            if (result.stars == 3 && result.newStars > 0)
              Text('Ngọc 3 sao · ${Gem.drop(widget.level, 1).label}'),
          ],
          if (result.firstWin)
            Text(
              'Đã mở ${unlockLabel(widget.level, widget.campaign.progress, result: true)}',
              style: const TextStyle(
                color: GcColors.energy,
                fontWeight: FontWeight.bold,
              ),
            ),
          if (result.newStars > 0)
            Text('${result.newStars} sao mới +${30 * result.newStars}'),
        ],
        if (_storageError)
          TextButton(
            onPressed: _save,
            child: const Text('Lưu thất bại · Thử lại'),
          ),
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(
            color: GcColors.panel,
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                game.gateWalls.length == 1
                    ? 'Rào đá ${game.wall}/${game.maxWall} · ${game.tick ~/ hz} giây'
                    : '${game.layout.gateName(game.weakestGate)} yếu nhất ${game.gateWalls[game.weakestGate]}/${game.gateMaxWalls[game.weakestGate]} · ${game.tick ~/ hz} giây',
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: game.wall / game.maxWall,
                color: GcColors.core,
              ),
              const SizedBox(height: 12),
              Text('Bọ đã hạ ${game.killed}  ·  Chạm rào đá ${game.touched}'),
              Text(
                'Nhựa sống đã dùng ${_number(game.spent)}  ·  Dư ${_number(game.energy)}',
              ),
              Text('Bùng sức ${game.overloads} lần'),
              for (final pair in game.combos)
                Text(
                  '${pair.label} thêm ${((game.bonus[pair] ?? 0) / 1000).round()} ${pair == Combo.ion ? "sát thương khiên" : "sát thương"}',
                  style: const TextStyle(color: GcColors.core),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        for (final t in game.history)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${t.label} · ${t.fusion?.pair ?? t.type.element.label} · Cột ${t.column}${t.slot > columns ? " · H13" : ""}${t.sold ? " (đã bán)" : ""}',
                    style: TextStyle(color: GcColors.tower(t.type)),
                  ),
                ),
                Flexible(
                  child: Text(
                    t.type == TowerType.ice
                        ? '${(t.slowTicks / hz).toStringAsFixed(1)} s làm chậm'
                        : '${_number(t.damage + t.damageFraction / 1000)} sát thương · ${game.contribution(t)}%',
                    textAlign: TextAlign.end,
                  ),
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
          child: const Text('Khu vườn'),
        ),
      ],
    ),
  );
}
