import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

import '../core/battle_log.dart';
import '../core/config.dart';
import '../core/game.dart';
import '../core/game_map.dart';
import '../core/replay.dart';
import 'board_painter.dart';
import 'palette.dart';
import 'records.dart';
import 'texts.dart';

/// Một ván: Chuẩn bị đợt → Giao tranh → ... → Kết quả.
class PlayScreen extends StatefulWidget {
  const PlayScreen({
    super.key,
    required this.config,
    required this.map,
    required this.seed,
    required this.onFinished,
    this.autoRun = true,
  });

  final GameConfig config;
  final GameMap map;
  final int seed;

  /// Gọi khi ván kết thúc, để lưu kết quả. Trả về true nếu là kết quả tốt nhất mới.
  final Future<bool> Function(Replay replay, BestResult result) onFinished;

  /// Tắt để test tự gọi nhịp.
  final bool autoRun;

  @override
  State<PlayScreen> createState() => PlayScreenState();
}

class PlayScreenState extends State<PlayScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late Game game;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _acc = 0;
  double _alpha = 0;
  double prepLeft = 0;
  bool paused = false;
  double speed = 1;
  TowerType selectedType = TowerType.pulse;
  String? selectedSlot;
  bool _savedResult = false;
  bool _newBest = false;
  String? _toast;
  Timer? _toastTimer;

  GameConfig get config => widget.config;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick);
    _newGame(widget.seed);
    if (widget.autoRun) _ticker.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _toastTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Ra nền, khóa máy hay báo thức che lên: tự tạm dừng.
    if (state != AppLifecycleState.resumed && !game.isOver && !paused) {
      setState(() => paused = true);
    }
  }

  void _newGame(int seed) {
    game = Game(config: config, map: widget.map, seed: seed, recordEffects: true);
    prepLeft = config.prepSeconds.first.toDouble();
    paused = false;
    speed = 1;
    selectedSlot = null;
    _savedResult = false;
    _newBest = false;
    _acc = 0;
    _alpha = 0;
  }

  void _onTick(Duration elapsed) {
    var dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (dt > 0.1) dt = 0.1;
    if (dt <= 0) return;
    advance(dt);
  }

  /// Cho thời gian thật trôi [seconds] giây (test gọi trực tiếp).
  void advance(double seconds) {
    if (!mounted || paused || game.isOver) return;
    if (game.phase == GamePhase.prepare) {
      prepLeft -= seconds;
      if (prepLeft <= 0) startWave();
      setState(() {});
      return;
    }
    final step = config.dt;
    _acc += seconds * speed;
    var guard = 0;
    while (_acc >= step && guard++ < 12) {
      game.step();
      _acc -= step;
      if (game.phase != GamePhase.battle) break;
    }
    if (_acc > step) _acc = step;
    _alpha = (_acc / step).clamp(0, 1);
    _pruneEffects();
    if (game.phase == GamePhase.prepare) {
      prepLeft = config.prepSeconds[game.wave - 1].toDouble();
      selectedSlot = null;
      _acc = 0;
      _alpha = 0;
      game.effects.clear();
    }
    if (game.isOver) unawaited(_finish());
    setState(() {});
  }

  void _pruneEffects() {
    final keepTicks = (0.3 * config.tickRate).ceil();
    game.effects.removeWhere((e) => game.totalTicks - e.tick > keepTicks);
    if (game.effects.length > 40) game.effects.removeRange(0, game.effects.length - 40);
  }

  Future<void> _finish() async {
    if (_savedResult) return;
    _savedResult = true;
    final replay = Replay(mapId: widget.map.id, seed: game.seed, builds: List.of(game.commands));
    final best = await widget.onFinished(
      replay,
      BestResult(won: game.phase == GamePhase.won, coreHp: game.coreHp),
    );
    if (mounted) setState(() => _newBest = best);
  }

  void startWave() {
    if (game.phase != GamePhase.prepare) return;
    setState(() {
      selectedSlot = null;
      game.startWave();
    });
  }

  void _say(String text) {
    _toastTimer?.cancel();
    setState(() => _toast = text);
    _toastTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  /// Chạm một ô trên bàn.
  void tapCell(Cell cell) {
    if (game.phase != GamePhase.prepare || paused) return;
    final slot = widget.map.slotAt(cell);
    if (slot == null) {
      setState(() => selectedSlot = null);
      return;
    }
    final tower = game.towerAt(slot.id);
    if (tower != null) {
      setState(() => selectedSlot = selectedSlot == slot.id ? null : slot.id);
      return;
    }
    final spec = config.tower(selectedType);
    if (game.energy < spec.cost) {
      _say('Thiếu điện: ${spec.name} cần ${spec.cost}, bạn còn ${game.energy}.');
      setState(() => selectedSlot = null);
      return;
    }
    setState(() {
      game.build(slot.id, selectedType);
      selectedSlot = slot.id;
    });
  }

  void removeSelected() {
    final id = selectedSlot;
    if (id == null) return;
    setState(() {
      game.remove(id);
      selectedSlot = null;
    });
  }

  void _togglePause() => setState(() => paused = !paused);

  void _replay() => setState(() => _newGame(game.seed));

  Future<bool> _confirmLeave() async {
    if (game.isOver) return true;
    final wasPaused = paused;
    setState(() => paused = true);
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bỏ ván này?'),
        content: const Text('Ván đang chơi không được lưu lại.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Chơi tiếp')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Bỏ ván')),
        ],
      ),
    );
    if (leave != true && mounted) setState(() => paused = wasPaused);
    return leave == true;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: game.isOver,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmLeave()) navigator.pop();
      },
      child: Theme(
        data: Theme.of(context).copyWith(brightness: Brightness.dark),
        child: Scaffold(
          backgroundColor: GcColors.background,
          body: SafeArea(
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: GcColors.text),
              child: game.isOver ? _result() : _playing(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _playing() {
    return Stack(
      children: [
        Column(
          children: [
            _hud(),
            const SizedBox(height: 8),
            _statusBar(),
            const SizedBox(height: 6),
            _aiCard(),
            const SizedBox(height: 8),
            Expanded(child: _board()),
            const SizedBox(height: 8),
            game.phase == GamePhase.prepare ? _buildBar() : _battleBar(),
          ],
        ),
        if (_toast != null)
          Positioned(
            left: 24,
            right: 24,
            bottom: 210,
            child: _Panel(
              key: const Key('gc-toast'),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(_toast!, textAlign: TextAlign.center),
            ),
          ),
        if (paused) _pauseOverlay(),
      ],
    );
  }

  Widget _hud() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 14, 0),
      child: Row(
        children: [
          IconButton(
            key: const Key('gc-back'),
            tooltip: 'Về chọn map',
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.chevron_left_rounded, color: GcColors.text),
          ),
          _Chip(
            color: GcColors.core,
            icon: Icons.hexagon_rounded,
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '${game.coreHp}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                TextSpan(text: ' /${config.coreHp}', style: const TextStyle(color: GcColors.textMuted, fontSize: 12)),
              ]),
              key: const Key('gc-core-hp'),
              style: gcNumbers,
            ),
          ),
          const SizedBox(width: 8),
          _Chip(
            color: GcColors.energy,
            icon: Icons.bolt_rounded,
            child: Text(
              '${game.energy}',
              key: const Key('gc-energy'),
              style: gcNumbers.copyWith(fontWeight: FontWeight.w700, fontSize: 17),
            ),
          ),
          const Spacer(),
          Text('Đợt ${game.wave}/${config.waveCount}', style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(width: 6),
          for (var w = 1; w <= config.waveCount; w++)
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(left: 4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: w <= game.wave ? GcColors.text : Colors.transparent,
                border: Border.all(color: GcColors.textMuted),
              ),
            ),
        ],
      ),
    );
  }

  Widget _statusBar() {
    if (game.phase == GamePhase.prepare) {
      final total = config.prepSeconds[game.wave - 1];
      final left = prepLeft.ceil().clamp(0, total);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: _Panel(
          child: Row(
            children: [
              SizedBox(
                width: 34,
                height: 34,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: (prepLeft / total).clamp(0, 1),
                      strokeWidth: 3,
                      color: GcColors.core,
                      backgroundColor: GcColors.panelBorder,
                    ),
                    Text('$left', style: gcNumbers.copyWith(fontWeight: FontWeight.w700, fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Chuẩn bị đợt ${game.wave}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    Text('Còn $left giây · xây xong thì bắt đầu',
                        style: const TextStyle(color: GcColors.textMuted, fontSize: 12)),
                  ],
                ),
              ),
              FilledButton.icon(
                key: const Key('gc-start'),
                style: FilledButton.styleFrom(
                  backgroundColor: GcColors.core,
                  foregroundColor: const Color(0xFF062A1E),
                ),
                onPressed: startWave,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Bắt đầu'),
              ),
            ],
          ),
        ),
      );
    }
    final total = game.waveRobotTotal;
    final remaining = game.robots.length + game.pendingSpawns;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: _Panel(
        child: Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Giao tranh', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  Text('Tháp tự bắn · không xây giữa đợt', style: TextStyle(color: GcColors.textMuted, fontSize: 12)),
                ],
              ),
            ),
            SizedBox(
              width: 110,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Còn $remaining/$total', style: gcNumbers.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : 1 - remaining / total,
                      minHeight: 5,
                      color: GcColors.enemy,
                      backgroundColor: GcColors.panelBorder,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _aiCard() {
    final choice = game.currentPlan;
    final prepare = game.phase == GamePhase.prepare;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Container(
        key: const Key('gc-ai-card'),
        padding: const EdgeInsets.fromLTRB(0, 8, 12, 8),
        decoration: BoxDecoration(
          color: GcColors.enemy.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: GcColors.enemy.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Container(width: 3, height: 34, margin: const EdgeInsets.only(right: 9), color: GcColors.enemy),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(TextSpan(children: [
                    TextSpan(text: prepare ? 'AI báo trước: ' : 'AI chọn: '),
                    TextSpan(
                      text: planHeadline(choice.plan),
                      style: const TextStyle(fontWeight: FontWeight.w700, color: GcColors.enemy),
                    ),
                  ])),
                  const SizedBox(height: 2),
                  Text(
                    prepare ? describeLanes(choice.plan, config) : planReason(choice, game.wave),
                    style: const TextStyle(color: GcColors.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Tooltip(
              message: 'Đã khóa: AI không đổi hướng sau khi bạn xây',
              child: Icon(Icons.lock_outline_rounded, size: 18, color: GcColors.enemy),
            ),
          ],
        ),
      ),
    );
  }

  Widget _board() {
    final preview = game.phase == GamePhase.prepare &&
        selectedSlot != null &&
        game.towerAt(selectedSlot!) == null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          return GestureDetector(
            key: const Key('gc-board'),
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) {
              final cell = cellAt(details.localPosition, size, widget.map);
              if (cell != null) tapCell(cell);
            },
            child: CustomPaint(
              size: size,
              painter: BoardPainter(
                game: game,
                alpha: _alpha,
                highlightBuild: game.phase == GamePhase.prepare &&
                    game.energy >= config.tower(selectedType).cost,
                selectedSlot: selectedSlot,
                previewType: preview ? selectedType : null,
                textStyle: DefaultTextStyle.of(context).style,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _bottomPanel({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: const BoxDecoration(
        color: GcColors.panel,
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        border: Border(top: BorderSide(color: GcColors.panelBorder)),
      ),
      child: child,
    );
  }

  Widget _buildBar() {
    final slotId = selectedSlot;
    final tower = slotId == null ? null : game.towerAt(slotId);
    final removable = slotId != null && game.canRemove(slotId);
    return _bottomPanel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tower != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      removable
                          ? '${config.tower(tower.type).name} vừa đặt ở lượt này'
                          : '${config.tower(tower.type).name} đặt từ đợt ${tower.builtWave}, không gỡ được',
                      style: const TextStyle(color: GcColors.textMuted, fontSize: 13),
                    ),
                  ),
                  if (removable)
                    OutlinedButton(
                      key: const Key('gc-remove'),
                      onPressed: removeSelected,
                      child: Text('Gỡ, hoàn ${config.tower(tower.type).cost} điện'),
                    ),
                ],
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text('Chọn tháp rồi chạm ô sáng để đặt',
                  style: TextStyle(color: GcColors.textMuted, fontSize: 13)),
            ),
          Row(
            children: [
              for (final type in TowerType.values) ...[
                if (type != TowerType.values.first) const SizedBox(width: 8),
                Expanded(child: _towerCard(type)),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _towerCard(TowerType type) {
    final spec = config.tower(type);
    final color = GcColors.tower(type);
    final selected = selectedType == type;
    final affordable = game.energy >= spec.cost;
    return Opacity(
      opacity: affordable ? 1 : 0.45,
      child: Material(
        color: selected ? color.withValues(alpha: 0.12) : GcColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? color : GcColors.panelBorder, width: selected ? 1.6 : 1),
        ),
        child: InkWell(
          key: Key('gc-tower-${type.name}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() {
            selectedType = type;
            if (selectedSlot != null && game.towerAt(selectedSlot!) == null) selectedSlot = null;
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Column(
              children: [
                SizedBox(
                  width: 36,
                  height: 36,
                  child: CustomPaint(painter: _TowerIcon(type)),
                ),
                const SizedBox(height: 6),
                Text(spec.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.bolt_rounded, size: 14, color: GcColors.energy),
                    Text('${spec.cost}', style: gcNumbers.copyWith(color: GcColors.energy, fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  towerBlurb(spec),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: const TextStyle(color: GcColors.textMuted, fontSize: 10.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _battleBar() {
    final leaked = game.leaks.where((e) => e.wave == game.wave).length;
    final reward = game.wave < config.waveCount
        ? 'Qua đợt ${game.wave} nhận +${config.waveRewards[game.wave - 1]} điện'
        : 'Đợt cuối · giữ được lõi là thắng';
    return _bottomPanel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton.outlined(
                key: const Key('gc-pause'),
                tooltip: 'Tạm dừng',
                onPressed: _togglePause,
                icon: const Icon(Icons.pause_rounded),
                iconSize: 28,
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: GcColors.enemy.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: GcColors.enemy.withValues(alpha: 0.35)),
                ),
                child: Text.rich(TextSpan(children: [
                  const TextSpan(text: 'Lọt lõi '),
                  TextSpan(
                    text: '$leaked',
                    style: gcNumbers.copyWith(color: GcColors.enemy, fontWeight: FontWeight.w700),
                  ),
                ])),
              ),
              const Spacer(),
              SegmentedButton<double>(
                key: const Key('gc-speed'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 1, label: Text('×1')),
                  ButtonSegment(value: 1.5, label: Text('×1.5')),
                ],
                selected: {speed},
                onSelectionChanged: (value) => setState(() => speed = value.first),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(reward, style: const TextStyle(color: GcColors.textMuted, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _pauseOverlay() {
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0xCC060A14),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Đang tạm dừng', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('gc-resume'),
                onPressed: _togglePause,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Chơi tiếp'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _result() {
    final won = game.phase == GamePhase.won;
    return Padding(
      key: const Key('gc-result'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Icon(
            won ? Icons.shield_rounded : Icons.heart_broken_rounded,
            size: 56,
            color: won ? GcColors.core : GcColors.enemy,
          ),
          const SizedBox(height: 12),
          Text(
            won ? 'Giữ được cổng' : 'Lõi đã vỡ',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            '${widget.map.name} · lõi còn ${game.coreHp}/${config.coreHp}'
            '${won ? '' : ' · thua ở đợt ${game.wave}'}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: GcColors.textMuted),
          ),
          if (_newBest)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Kết quả tốt nhất của map này', textAlign: TextAlign.center,
                  style: TextStyle(color: GcColors.energy, fontWeight: FontWeight.w600)),
            ),
          const SizedBox(height: 20),
          _Panel(
            child: Text(
              leakSentence(game.leaks, config),
              key: const Key('gc-leak-sentence'),
              style: const TextStyle(fontSize: 15),
            ),
          ),
          const Spacer(),
          FilledButton(
            key: const Key('gc-replay'),
            style: FilledButton.styleFrom(
              backgroundColor: GcColors.core,
              foregroundColor: const Color(0xFF062A1E),
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _replay,
            child: const Text('Chơi lại'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const Key('gc-to-maps'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: () => Navigator.maybePop(context),
            child: const Text('Về chọn map'),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({super.key, required this.child, this.padding = const EdgeInsets.all(10)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: GcColors.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GcColors.panelBorder),
      ),
      child: child,
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.color, required this.icon, required this.child});

  final Color color;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(icon, size: 16, color: color), const SizedBox(width: 6), child],
      ),
    );
  }
}

class _TowerIcon extends CustomPainter {
  _TowerIcon(this.type);

  final TowerType type;

  @override
  void paint(Canvas canvas, Size size) {
    final color = GcColors.tower(type);
    final c = size.center(Offset.zero);
    final s = size.width;
    final rrect = RRect.fromRectAndRadius(Rect.fromCircle(center: c, radius: s * 0.45), Radius.circular(s * 0.2));
    canvas.drawRRect(rrect, Paint()..color = color.withValues(alpha: 0.15));
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color,
    );
    final fill = Paint()..color = color;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = color;
    switch (type) {
      case TowerType.pulse:
        canvas.drawCircle(c + Offset(0, s * 0.08), s * 0.15, fill);
        canvas.drawLine(c, c - Offset(0, s * 0.27), stroke);
      case TowerType.slow:
        canvas.drawCircle(c, s * 0.24, stroke);
        canvas.drawCircle(c, s * 0.08, fill);
      case TowerType.cannon:
        final path = Path();
        for (var i = 0; i < 6; i++) {
          final a = i * math.pi / 3;
          final p = c + Offset(s * 0.25 * math.cos(a), s * 0.25 * math.sin(a));
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(path..close(), fill);
        canvas.drawCircle(c, s * 0.08, Paint()..color = const Color(0xFF2A1405));
    }
  }

  @override
  bool shouldRepaint(_TowerIcon oldDelegate) => oldDelegate.type != type;
}
