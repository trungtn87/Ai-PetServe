import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

import '../core/bosses.dart';
import '../core/pilot.dart';
import '../core/progress.dart';
import '../core/storage.dart';
import 'art.dart';
import 'boss_intro.dart';
import 'boss_look.dart';
import 'fx_kit.dart';
import 'mech_painter.dart';
import 'palette.dart';
import 'command_view.dart';
import 'pieces.dart';
import 'result.dart';
import 'steel.dart';

/// Cửa vào một chế độ chơi phụ, đứng cạnh nhau ở căn cứ.
class ModeDoor extends StatelessWidget {
  const ModeDoor({
    super.key,
    required this.title,
    required this.sub,
    required this.frame,
    required this.colors,
    required this.outline,
    required this.onTap,
  });
  ModeDoor.mech(Hangar hangar, {required this.onTap})
    : title = 'Lái máy',
      sub = 'Tầng ${hangar.floor}',
      frame = hangar.rig.frame(stage: hangar.floor > 1 ? 3 : 1),
      colors = GcColors.steel,
      outline = GcColors.amberTop,
      super(key: const Key('mech-door'));
  ModeDoor.siege(Progress p, {required this.onTap})
    : title = 'Sinh tồn',
      sub = p.areas.current != null || p.siege.run != null
          ? 'Đang chơi dở'
          : p.areas.entries.isEmpty
          ? 'Đi mở từng khu'
          : 'Vùng ${p.areas.region} · Đã qua ${p.areas.cleared} khu',
      frame = 'queen_face',
      colors = GcColors.steel,
      outline = const Color(0xffb48cff),
      super(key: const Key('siege-door'));
  final String title, sub, frame;
  final List<Color> colors;
  final Color outline;
  final VoidCallback onTap;
  static const mechSheets = {'mech', 'rigs'};

  @override
  Widget build(BuildContext context) => SteelTap(
    onTap: onTap,
    radius: 16,
    colors: colors,
    outline: outline,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    child: Row(
      children: [
        ArtIcon(frame, size: 50, zoom: 1.2, plain: outline),
        const SizedBox(width: 6),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  sub,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: GcColors.energy,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

enum _Stage { garage, flying, result }

/// Trọn chế độ Lái máy: gara, trận và kết quả nằm trong một màn.
class MechScreen extends StatefulWidget {
  const MechScreen({super.key, required this.campaign, this.seed, this.clock});
  final Campaign campaign;

  /// Cố định cho test. Bình thường mỗi ván một seed mới.
  final int? seed;
  final DateTime Function()? clock;

  @override
  State<MechScreen> createState() => MechScreenState();
}

class MechScreenState extends State<MechScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  final _board = ValueNotifier(0), _hud = ValueNotifier('');
  late ThemeData _theme;
  MechLabels? _labels;
  _Stage _stage = _Stage.garage;
  bool hunting = false, _loadedNext = false;
  late int rank = hangar.nextHunt;
  late int floor = progress.hangar.floor;

  /// Máy đang xem ở gara, có thể chưa mở.
  late Rig rig = progress.hangar.rig;
  PilotRun? run;
  PilotPay? _pay;
  int _xpBefore = 0;
  bool paused = false, _storageError = false;
  Duration _last = Duration.zero;
  int _units = 0, _ending = 0, _intro = 0;
  bool _met = false;

  Progress get progress => widget.campaign.progress;
  Hangar get hangar => progress.hangar;
  DateTime get _now => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_frame);
    FrameMeter.watch();
    _focus();
  }

  void _focus() {
    if (!hunting) {
      ZArt.focus(this, mechSheets(floor));
    } else if (_stage == _Stage.flying) {
      final arena = run!.arena;
      ZArt.focus(this, {
        ...mechSheets(arena),
        if (_loadedNext && arena < 4) ...mechSheets(arena + 1),
      });
    } else {
      ZArt.focus(this, {
        ...ModeDoor.mechSheets,
        'hub_parts',
        for (final k in BossKind.values) k.sheet,
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    FrameMeter.leave();
    _board.dispose();
    _hud.dispose();
    _labels?.dispose();
    ZArt.release(this);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final family = Theme.of(context).textTheme.bodyMedium?.fontFamily;
    _theme = ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      fontFamily: family,
      colorSchemeSeed: GcColors.core,
      outlinedButtonTheme: steelOutlined,
    );
    if (_labels?.family != family || _labels == null) {
      _labels?.dispose();
      _labels = MechLabels(family);
    }
    // Màn chuông có thể đẩy lên trên giữa ván.
    if (ModalRoute.isCurrentOf(context) == false) _pause();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _stage == _Stage.flying) {
      setState(_pause);
    }
  }

  void _pause() {
    if (_stage != _Stage.flying || run!.over) return;
    paused = true;
    _ticker.stop();
  }

  void _resume() {
    paused = false;
    _last = Duration.zero;
    if (!_ticker.isActive) _ticker.start();
  }

  int get _seed => widget.seed ?? _now.microsecondsSinceEpoch & 0x7fffffff;

  void _start() => _launch(
    hunting
        ? PilotRun.hunt(
            rank: rank,
            level: hangar.level,
            seed: _seed,
            rig: hangar.rig,
          )
        : PilotRun(
            floor: floor,
            level: hangar.level,
            seed: _seed,
            rig: hangar.rig,
          ),
  );

  /// Đi tiếp chuỗi đang dở với đồ đang mang.
  void _follow() =>
      _launch(PilotRun.follow(hangar.chain!, level: hangar.level, seed: _seed));

  void _launch(PilotRun next) => setState(() {
    run = next;
    if (!hunting) floor = next.floor;
    _loadedNext = false;
    _pay = null;
    _units = _ending = _intro = 0;
    _met = false;
    _stage = _Stage.flying;
    _focus();
    _resume();
  });

  void _frame(Duration elapsed) {
    final micros = (elapsed - _last).inMicroseconds.clamp(0, 100000);
    _last = elapsed;
    advance(micros);
  }

  /// Chạy trận thêm [micros]. Ticker gọi mỗi khung hình, test gọi thẳng.
  void advance(int micros) {
    final run = this.run!;
    if (paused || _stage != _Stage.flying) return;
    if (_intro > 0) {
      setState(() => _intro = math.max(0, _intro - micros));
      return;
    }
    if (run.bossAt != null && !_met && !run.resting && !run.over) {
      _met = true;
      progress.buzzHard();
      setState(() => _intro = BossIntro.length);
      return;
    }
    _units += micros * pilotHz;
    while (_units >= 1000000) {
      _units -= 1000000;
      if (!run.over) {
        final arena = run.arena;
        run.step();
        if (hunting && run.arena != arena) {
          _met = _loadedNext = false;
          _focus();
        } else if (hunting && !_loadedNext && run.arena < 4) {
          final b = run.boss;
          if (b != null && b.hp <= b.maxHp * .5) {
            _loadedNext = true;
            _focus();
          }
        }
        if (run.over) _settle();
      } else {
        run.settle();
        _ending++;
      }
    }
    _board.value++;
    _hud.value = _state(run);
    // Chờ vụ nổ cuối hiện xong rồi mới sang kết quả.
    if (_ending > (progress.reduced ? 10 : 55)) {
      _ticker.stop();
      setState(() => _stage = _Stage.result);
      _focus();
    }
  }

  /// Thưởng được chốt ngay khi ngã ngũ, thoát app lúc đó cũng không mất.
  void _settle() {
    if (run!.won) {
      if (!hunting) progress.felled(run!.bossKind);
      progress.buzzHard();
    }
    _xpBefore = progress.command.xp;
    _pay = progress.settlePilot(run!, _now);
    progress.tally(_now, {
      Quest.fly: 1,
      Quest.hunt: run!.kills,
      Quest.ace: run!.won ? 1 : 0,
    });
    unawaited(_save());
  }

  Future<void> _save() async {
    try {
      await widget.campaign.save();
      if (mounted) setState(() => _storageError = false);
    } catch (_) {
      if (mounted) setState(() => _storageError = true);
    }
  }

  /// Những thứ hiện trên thanh; chỉ vẽ lại thanh khi một thứ đổi.
  static String _state(PilotRun r) => [
    r.arena,
    r.armor.ceil(),
    r.shield.ceil(),
    _earned(r),
    r.charge,
    r.surge ~/ 6,
    (r.seconds * 2).floor(),
    ((r.boss?.hp ?? 0) / Prey.queen.hp * 200).ceil(),
    r.over,
  ].join('/');

  static int _earned(PilotRun r) => Hangar.reward(
    floor: r.floor,
    kills: r.rewardKills,
    first: false,
    full: true,
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _stage != _Stage.flying || paused,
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
              child: switch (_stage) {
                _Stage.garage => _garage(),
                _Stage.flying => _flight(),
                _Stage.result => _result(),
              },
            ),
          ),
        ),
      ),
    ),
  );

  Widget _garage() {
    final rule = FloorRule.of(floor), owned = hangar.owns(rig);
    final level = hangar.level, price = mechPrice(level);
    final first = floor == hangar.floor, left = hangar.left(_now);
    return Column(
      children: [
        TopBar(
          title: 'Lái máy',
          parts: progress.parts,
          onBack: () => Navigator.maybePop(context),
        ),
        if (_storageError) _retry(),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: _mode(false)),
                    const SizedBox(width: 8),
                    Expanded(child: _mode(true)),
                  ],
                ),
                const SizedBox(height: 10),
                if (hunting) ...[
                  _huntPicker(),
                  const SizedBox(height: 10),
                ] else ...[
                  if (hangar.chain case final chain?) ...[
                    _chainPlate(chain, resume: true),
                    const SizedBox(height: 10),
                  ],
                  _floorPicker(),
                  const SizedBox(height: 8),
                  Showcase(
                    board: zoneOf(floor).board,
                    frame: rig.frame(stage: hangar.floor > 1 ? 3 : 1),
                    glow: rig.color.withValues(alpha: .6),
                  ),
                  const SizedBox(height: 8),
                  if (rule != FloorRule.none) ...[
                    _rulePlate(rule),
                    const SizedBox(height: 8),
                  ],
                ],
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final r in Rig.values) ...[
                        if (r.index > 0) const SizedBox(width: 6),
                        Expanded(child: _rigCard(r)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${rig.label}: ${rig.tip.toLowerCase()}.',
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  key: const Key('combo-list'),
                  onPressed: _combos,
                  child: const Text('Xem năm món ghép'),
                ),
                if (!owned) ...[const SizedBox(height: 8), _openButton()],
                const SizedBox(height: 10),
                Text(
                  'Máy chiến đấu cấp $level',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                _stat(
                  Icons.whatshot,
                  const Color(0xffff7a4a),
                  'Sát thương',
                  _decimal(mechPower(level)),
                  _decimal(mechPower(level + 1)),
                ),
                const SizedBox(height: 6),
                _stat(
                  Icons.shield,
                  GcColors.core,
                  'Giáp',
                  '${mechArmor(level)}',
                  '${mechArmor(level + 1)}',
                ),
                const SizedBox(height: 10),
                MainButton(
                  'Nâng máy lên cấp ${level + 1}',
                  key: const Key('mech-upgrade'),
                  sub: progress.parts < price
                      ? '$price linh kiện, còn thiếu ${price - progress.parts}'
                      : '$price linh kiện',
                  icon: Icons.memory,
                  colors: const [GcColors.tealTop, GcColors.tealBottom],
                  onTap: progress.parts < price
                      ? null
                      : () {
                          setState(progress.upgradeMech);
                          unawaited(_save());
                        },
                ),
                const SizedBox(height: 12),
                Text(
                  hunting
                      ? (rank <= hangar.hunt
                            ? 'Chơi lại vẫn nhận linh kiện từ quái.'
                            : 'Hạ đủ bốn trùm lần đầu ở bậc này để nhận thêm ${Hangar.winBonus(rank * 4) ~/ (left > 0 ? 1 : 3)} linh kiện và 1 lõi ${Hangar.huntCore(rank).label}.')
                      : first
                      ? 'Thắng để mở Tầng ${floor + 1} và nhận thêm ${left > 0 ? Hangar.winBonus(floor) : Hangar.winBonus(floor) ~/ 3} linh kiện.'
                      : 'Tầng đã thắng, chơi lại vẫn nhận linh kiện từ quái.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: GcColors.textMuted),
                ),
                const SizedBox(height: 4),
                Text(
                  dailyAllowance(left),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: GcColors.energy),
                ),
                if (!hunting && hangar.streak > 1)
                  Text(
                    'Chuỗi dài nhất ${hangar.streak} tầng',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: GcColors.pulse),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
          child: MainButton(
            hunting ? 'Săn bậc $rank' : 'Vào trận',
            icon: Icons.play_arrow_rounded,
            sub: owned ? null : 'Mở ${rig.label} trước',
            onTap: owned ? _start : null,
          ),
        ),
      ],
    );
  }

  /// Chuỗi đang chạy: mang gì và tầng sau có gì.
  Widget _chainPlate(MechChain chain, {bool resume = false}) {
    final rule = FloorRule.of(chain.floor);
    return SteelPlate(
      key: const Key('chain'),
      radius: 16,
      colors: const [Color(0xff4a3216), Color(0xff2a1c0c)],
      outline: GcColors.amberTop,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            resume
                ? 'Chuỗi đang dở · Tầng ${chain.floor}'
                : 'Chạy tiếp Tầng ${chain.floor}',
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: GcColors.energy,
            ),
          ),
          if (rule != FloorRule.none)
            Text('Luật tầng: ${rule.label}. ${rule.tip}'),
          const SizedBox(height: 4),
          Text(
            'Đã thắng liền ${chain.leg} tầng, mang ${chain.gifts.length} món, giáp ${chain.armor}%.',
          ),
          if (!resume) ...[
            const SizedBox(height: 4),
            const Text(
              'Quái trâu hơn hẳn. Hỏng thì vẫn giữ phần thưởng đã có.',
              style: TextStyle(color: GcColors.textMuted),
            ),
          ],
          if (chain.combos.isNotEmpty) ...[
            const SizedBox(height: 8),
            _comboTags(chain.combos),
          ],
          if (resume) ...[
            const SizedBox(height: 10),
            MainButton(
              'Chạy tiếp',
              key: const Key('chain-go'),
              icon: Icons.double_arrow_rounded,
              onTap: _follow,
            ),
          ],
        ],
      ),
    );
  }

  Widget _comboTags(Iterable<MechCombo> combos) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [for (final c in combos) Tag(c.label, c.color, icon: c.icon)],
  );

  void _combos() => unawaited(
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: GcColors.background,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => Theme(
        data: _theme,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final c in MechCombo.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SteelPlate(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(c.icon, color: c.color, size: 22),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  c.label,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: c.color,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Text('${c.detail}.'),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final g in [c.first, c.second])
                                Tag(g.label, g.color, icon: g.icon),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _rulePlate(FloorRule rule) {
    final suits = rule.suits;
    return SteelPlate(
      key: const Key('floor-rule'),
      radius: 14,
      colors: const [Color(0xff4a3216), Color(0xff2a1c0c)],
      outline: GcColors.amberTop,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Luật tầng này · ${rule.label}',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: GcColors.energy,
            ),
          ),
          Text(
            suits == null
                ? rule.tip
                : '${rule.tip} ${suits.label} hợp tầng này.',
          ),
        ],
      ),
    );
  }

  Widget _rigCard(Rig r) {
    final owned = hangar.owns(r), picked = r == rig;
    return SteelTap(
      key: Key('rig-${r.name}'),
      radius: 12,
      selected: picked,
      outline: picked ? GcColors.core : null,
      colors: picked ? GcColors.selected : GcColors.steel,
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 6),
      onTap: () {
        setState(() {
          rig = r;
          if (owned) hangar.rig = r;
        });
        if (owned) unawaited(_save());
      },
      child: Column(
        children: [
          Opacity(
            opacity: owned ? 1 : .55,
            child: ArtIcon(r.frame(), size: 52, zoom: 1.35, plain: r.color),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              r.label,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              !owned
                  ? 'Chưa mở'
                  : r == hangar.rig
                  ? 'Đang dùng'
                  : 'Đã mở',
              style: TextStyle(
                fontSize: 12.5,
                color: owned && r == hangar.rig
                    ? GcColors.pulse
                    : GcColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _openButton() {
    final kind = rig.core!, needs = progress.rigNeeds(rig);
    return MainButton(
      'Mở ${rig.label}',
      key: const Key('rig-open'),
      sub: needs.isEmpty
          ? '1 lõi ${kind.label} và ${Rig.price} linh kiện'
          : 'Còn thiếu ${needs.join(' và ')}',
      icon: Icons.lock_open_rounded,
      onTap: needs.isNotEmpty
          ? null
          : () {
              setState(() => progress.openRig(rig));
              unawaited(_save());
            },
    );
  }

  static String _decimal(double v) =>
      v < 100 ? v.toStringAsFixed(1) : '${v.round()}';

  Widget _mode(bool hunt) {
    final active = hunting == hunt, locked = hunt && !hangar.canHunt;
    return SteelTap(
      selected: active,
      colors: active ? GcColors.selected : GcColors.steel,
      outline: active ? GcColors.core : null,
      onTap: locked
          ? null
          : () => setState(() {
              hunting = hunt;
              _focus();
            }),
      child: Column(
        children: [
          Text(
            hunt ? 'Săn trùm' : 'Leo tầng',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          if (locked) const FittedBox(child: Text('Qua Tầng 4 để mở')),
        ],
      ),
    );
  }

  Widget _faces({int defeated = 4}) => Row(
    children: [
      for (final k in BossKind.values)
        Expanded(
          child: Opacity(
            opacity: k.index >= defeated ? .32 : 1,
            child: Column(
              children: [
                BossPortrait(k, size: 64),
                FittedBox(
                  child: Text(
                    '${k.index + 1}. ${k.label}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _huntPicker() => SteelPlate(
    radius: 16,
    padding: const EdgeInsets.all(12),
    colors: const [Color(0xff472330), Color(0xff25131d)],
    outline: const Color(0xfff67691),
    child: Column(
      children: [
        Row(
          children: [
            SteelTap(
              tooltip: 'Bậc trước',
              padding: const EdgeInsets.all(8),
              onTap: rank > 1 ? () => setState(() => rank--) : null,
              child: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Column(
                children: [
                  FittedBox(
                    child: Text(
                      'Bậc nguy hiểm $rank / 10',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    rank == hangar.nextHunt && hangar.hunted > 0
                        ? 'Kỷ lục ${hangar.hunted}/4 trùm'
                        : 'Đã qua ${hangar.hunt} bậc',
                    style: const TextStyle(color: GcColors.pulse),
                  ),
                ],
              ),
            ),
            SteelTap(
              tooltip: 'Bậc sau',
              padding: const EdgeInsets.all(8),
              onTap: rank < hangar.nextHunt
                  ? () => setState(() => rank++)
                  : null,
              child: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _faces(),
        const SizedBox(height: 12),
        Text(
          'Hạ liền bốn trùm. Mỗi chặng có hai cổng và một hộp đồ. Qua chặng được vá ${rank >= 7 ? 15 : 30}% giáp.',
          textAlign: TextAlign.center,
        ),
        if (rank >= 4)
          Text(
            rank == 10
                ? 'Trùm giận ngay khi ra.'
                : 'Trùm giận khi còn 75% máu.',
            style: const TextStyle(
              color: GcColors.energy,
              fontWeight: FontWeight.bold,
            ),
          ),
        Text(
          'Hợp với máy cấp ${Hangar.recommended(rank)} trở lên',
          textAlign: TextAlign.center,
          style: const TextStyle(color: GcColors.textMuted),
        ),
      ],
    ),
  );

  Widget _floorPicker() {
    void go(int to) => setState(() {
      floor = to;
      _focus();
    });
    return Row(
      children: [
        SteelTap(
          tooltip: 'Tầng trước',
          onTap: floor > 1 ? () => go(floor - 1) : null,
          padding: const EdgeInsets.all(8),
          child: const Icon(Icons.chevron_left_rounded, size: 26),
        ),
        Expanded(
          child: Column(
            children: [
              FittedBox(
                child: Text(
                  'Tầng $floor',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                zoneOf(floor).label,
                style: const TextStyle(color: GcColors.textMuted),
              ),
            ],
          ),
        ),
        SteelTap(
          tooltip: 'Tầng sau',
          onTap: floor < hangar.floor ? () => go(floor + 1) : null,
          padding: const EdgeInsets.all(8),
          child: const Icon(Icons.chevron_right_rounded, size: 26),
        ),
      ],
    );
  }

  Widget _stat(IconData icon, Color color, String label, String a, String b) =>
      SteelPlate(
        radius: 14,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 10),
            Expanded(child: Text(label)),
            Text(a, style: gcNumbers.copyWith(color: GcColors.textMuted)),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Icon(
                Icons.arrow_forward,
                size: 16,
                color: GcColors.pulse,
                semanticLabel: 'lên',
              ),
            ),
            Text(
              b,
              style: gcNumbers.copyWith(
                color: GcColors.pulse,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );

  Widget _retry() => TextButton(
    onPressed: _save,
    child: const Text('Không lưu được · Thử lại'),
  );

  Widget _flight() {
    final run = this.run!;
    return LayoutBuilder(
      builder: (context, box) {
        final cell = MechPainter.cellOf(box.biggest);
        return Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              label: 'Kéo sang trái hoặc phải để lái máy',
              child: Listener(
                behavior: HitTestBehavior.opaque,
                // Kéo tương đối: đặt ngón ở đâu cũng được, không che máy.
                onPointerMove: paused
                    ? null
                    : (e) => run.target += e.delta.dx / cell * 1.25,
                child: RepaintBoundary(
                  child: CustomPaint(
                    key: const Key('mech-board'),
                    size: Size.infinite,
                    painter: MechPainter(
                      run,
                      _labels!,
                      still: progress.reduced,
                      repaint: Listenable.merge([_board, ZArt.current]),
                    ),
                  ),
                ),
              ),
            ),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.2,
              child: ValueListenableBuilder(
                valueListenable: _hud,
                builder: (_, _, _) => _status(run),
              ),
            ),
            const Align(alignment: Alignment(-1, -.62), child: FrameTag()),
            if (_intro > 0)
              BossIntro(
                run.bossKind,
                tip: run.bossKind.dodge,
                extra: 'Phá hai bộ phận bên hông trước',
                time: 1 - _intro / BossIntro.length,
                still: progress.reduced,
                onSkip: () => setState(() => _intro = 0),
              ),
            if (paused)
              ColoredBox(
                color: GcColors.background.withValues(alpha: .72),
                child: Center(child: _paused()),
              ),
          ],
        );
      },
    );
  }

  Widget _paused() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text(
        'Đang tạm dừng',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 16),
      SteelButton(
        onPressed: () => setState(_resume),
        child: const Text('Chơi tiếp'),
      ),
      TextButton(
        onPressed: () => setState(() {
          paused = false;
          _stage = _Stage.garage;
          _focus();
        }),
        child: Text(run!.leg > 0 ? 'Về gara, giữ chuỗi' : 'Bỏ ván'),
      ),
    ],
  );

  Widget _status(PilotRun run) {
    final boss = run.boss;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
          child: Row(
            children: [
              SteelTap(
                tooltip: 'Tạm dừng',
                onTap: () => setState(_pause),
                padding: const EdgeInsets.all(8),
                child: const Icon(Icons.pause, size: 26),
              ),
              const SizedBox(width: 8),
              Expanded(child: _armor(run)),
              const SizedBox(width: 8),
              SteelPlate(
                radius: 14,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: SizedBox(
                  height: 44,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.memory,
                        color: GcColors.energy,
                        size: 18,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '+${_earned(run)}',
                        semanticsLabel: '${_earned(run)} linh kiện',
                        style: gcNumbers.copyWith(
                          color: GcColors.energy,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36),
          child: Row(
            children: [
              Expanded(
                child: _meter(
                  boss != null
                      ? boss.hp / boss.maxHp
                      : run.won
                      ? 0
                      : run.seconds / run.roadSeconds,
                  boss != null ? const Color(0xffe64ab0) : GcColors.amberTop,
                  boss != null ? 13 : 8,
                  label: hunting
                      ? '${run.arena}/4 · ${run.bossKind.label}'
                      : boss != null
                      ? 'Máu ${run.bossKind.label}'
                      : 'Đường tới ${run.bossKind.label}',
                ),
              ),
              const SizedBox(width: 4),
              if (run.bossKind == BossKind.queen)
                const ArtIcon('queen_face', size: 26, zoom: 1.3)
              else
                BossPortrait(run.bossKind, size: 30),
            ],
          ),
        ),
        if (hangar.floor == 1 && run.seconds < 5)
          const Padding(
            padding: EdgeInsets.only(top: 60),
            child: SteelPlate(
              radius: 14,
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                'Kéo ngón tay để lái, máy tự bắn',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        if (run.rule != FloorRule.none && run.seconds < 4)
          Padding(
            padding: const EdgeInsets.only(top: 60),
            child: SteelPlate(
              radius: 14,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                'Luật tầng: ${run.rule.label}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: GcColors.energy,
                ),
              ),
            ),
          ),
        const Spacer(),
        _surge(run),
      ],
    );
  }

  Widget _armor(PilotRun run) {
    final part = run.armor / run.maxArmor;
    return SteelPlate(
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            const Icon(Icons.shield, color: GcColors.core, size: 20),
            const SizedBox(width: 6),
            Expanded(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  _meter(
                    part,
                    part > .35 ? const Color(0xff33c9ae) : GcColors.enemy,
                    18,
                    label: 'Giáp',
                  ),
                  Text(
                    run.shield > 0
                        ? '${run.armor.ceil()} + ${run.shield.ceil()}'
                        : '${run.armor.ceil()}',
                    style: gcNumbers.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      shadows: lifted,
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

  Widget _meter(double value, Color color, double height, {String? label}) =>
      Semantics(
        label: label,
        value: '${(value.clamp(0, 1) * 100).round()}%',
        child: ExcludeSemantics(
          child: LinearProgressIndicator(
            value: value.clamp(0, 1),
            minHeight: height,
            color: color,
            backgroundColor: GcColors.edge,
            borderRadius: BorderRadius.circular(height / 2),
          ),
        ),
      );

  Widget _surge(PilotRun run) => Padding(
    padding: const EdgeInsets.fromLTRB(60, 0, 60, 10),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (run.surge > 0)
          const Text(
            'Bùng sức',
            style: TextStyle(
              color: GcColors.amberTop,
              fontWeight: FontWeight.w800,
              shadows: lifted,
            ),
          ),
        Row(
          children: [
            const Icon(Icons.bolt, color: GcColors.energy, size: 22),
            for (var i = 0; i < 5; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: _meter(
                    run.surge > 0
                        ? run.surge / (6 * pilotHz) * 5 - i
                        : i < run.charge
                        ? 1
                        : 0,
                    run.surge > 0 ? GcColors.amberTop : GcColors.energy,
                    10,
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _result() {
    final run = this.run!, pay = _pay!;
    final counts = {for (final g in run.gifts) g: run.count(g)};
    final combos = MechCombo.values.where(run.has);
    final chain = run.won && !hunting ? hangar.chain : null;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ResultHeader(
                  won: run.won,
                  still: progress.reduced,
                  place: hunting
                      ? 'Hạ ${run.felled}/4 trùm · Bậc $rank'
                      : run.leg == 0
                      ? 'Lái máy · Tầng ${run.floor}'
                      : 'Lái máy · Tầng ${run.floor} · chặng ${run.leg + 1}',
                  badge: Opacity(
                    opacity: run.won ? 1 : .6,
                    child: ArtIcon(
                      run.rig.frame(stage: run.stage),
                      size: 128,
                      plain: GcColors.amberTop,
                    ),
                  ),
                  rewards: [
                    (
                      icon: Icons.memory,
                      text: 'linh kiện',
                      label: pay.full ? '' : 'Một phần ba thưởng',
                      color: GcColors.energy,
                      count: pay.parts,
                    ),
                    if (pay.first)
                      coreReward(
                        hunting ? Hangar.huntCore(rank) : run.bossKind,
                      ),
                    if (pay.first && (!hunting || rank < 10))
                      (
                        icon: Icons.lock_open_rounded,
                        text: hunting
                            ? 'Đã mở Bậc ${rank + 1}'
                            : 'Đã mở Tầng ${run.floor + 1}',
                        label: '',
                        color: GcColors.core,
                        count: null,
                      ),
                  ],
                ),
                CommandResult(progress, _xpBefore, _save),
                if (hunting) _faces(defeated: run.felled),
                const SizedBox(height: 12),
                SteelPlate(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hạ ${run.kills} quái trong ${_clock(run.totalSeconds)} · Bùng sức ${run.surges} lần',
                      ),
                      if (hunting && !run.won && run.boss == null)
                        Text('${run.bossKind.label} còn 100% máu'),
                      if (run.boss case final b?)
                        Text(
                          '${run.bossKind.label} còn ${(b.hp / b.maxHp * 100).ceil()}% máu',
                        ),
                      if (combos.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _comboTags(combos),
                      ],
                      if (counts.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final e in counts.entries)
                              Tag(
                                e.value > 1
                                    ? '${e.key.label} ×${e.value}'
                                    : e.key.label,
                                e.key.color,
                                icon: e.key.icon,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (chain != null) ...[
                  _chainPlate(chain),
                  const SizedBox(height: 10),
                ],
                if (!run.won && run.leg > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      'Chuỗi dừng sau ${run.leg} tầng. Thưởng và lõi của các tầng trước vẫn giữ.',
                      textAlign: TextAlign.center,
                    ),
                  )
                else if (!run.won)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 6),
                    child: Text(
                      'Nâng máy ở gara, hoặc ưu tiên bắn con ở gần tường và hứng pin để Bùng sức.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                Text(
                  dailyAllowance(pay.left),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: GcColors.textMuted),
                ),
                if (_storageError) _retry(),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
          child: Row(
            children: [
              Expanded(
                child: MainButton(
                  'Gara',
                  colors: GcColors.steel,
                  onTap: () => setState(() {
                    if (hunting) {
                      if (pay.first) rank = hangar.nextHunt;
                    } else {
                      floor = math.min(
                        hangar.floor,
                        run.floor + (run.won ? 1 : 0),
                      );
                    }
                    _stage = _Stage.garage;
                    _focus();
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: MainButton(
                  chain != null ? 'Chạy tiếp' : 'Chơi lại',
                  icon: chain != null
                      ? Icons.double_arrow_rounded
                      : Icons.play_arrow_rounded,
                  onTap: chain != null ? _follow : _start,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _clock(double seconds) {
    final s = seconds.round();
    return s < 60 ? '$s giây' : '${s ~/ 60} phút ${s % 60} giây';
  }
}
