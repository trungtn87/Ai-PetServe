import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

import '../core/pilot.dart';
import '../core/progress.dart';
import '../core/storage.dart';
import 'art.dart';
import 'mech_painter.dart';
import 'palette.dart';
import 'pieces.dart';
import 'result.dart';
import 'steel.dart';

/// Cửa vào chế độ Lái máy ở căn cứ.
class MechDoor extends StatelessWidget {
  const MechDoor({super.key, required this.hangar, required this.onTap});
  final Hangar hangar;
  final VoidCallback onTap;
  static const sheet = 'mech';

  @override
  Widget build(BuildContext context) => SteelTap(
    key: const Key('mech-door'),
    onTap: onTap,
    radius: 16,
    colors: const [Color(0xff7a4a12), Color(0xff3a2208)],
    outline: GcColors.amberTop,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
    child: Row(
      children: [
        ArtIcon(
          'mech${hangar.floor > 1 ? 3 : 1}_0',
          size: 54,
          zoom: 1.25,
          plain: GcColors.amberTop,
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Lái máy',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              Text(
                'Một ngón tay, ván ngắn',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: GcColors.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Tag('Tầng ${hangar.floor}', GcColors.energy),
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
  late int floor = progress.hangar.floor;
  PilotRun? run;
  PilotPay? _pay;
  bool paused = false, _storageError = false;
  Duration _last = Duration.zero;
  int _units = 0, _ending = 0;

  Progress get progress => widget.campaign.progress;
  Hangar get hangar => progress.hangar;
  DateTime get _now => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_frame);
    _focus();
  }

  void _focus() => ZArt.focus(this, mechSheets(floor));

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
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

  void _start() => setState(() {
    run = PilotRun(
      floor: floor,
      level: hangar.level,
      seed: widget.seed ?? _now.microsecondsSinceEpoch & 0x7fffffff,
    );
    _pay = null;
    _units = 0;
    _ending = 0;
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
    _units += micros * pilotHz;
    while (_units >= 1000000) {
      _units -= 1000000;
      if (!run.over) {
        run.step();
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
    }
  }

  /// Thưởng được chốt ngay khi ngã ngũ, thoát app lúc đó cũng không mất.
  void _settle() {
    _pay = progress.finishPilot(
      floor: run!.floor,
      kills: run!.kills,
      won: run!.won,
      now: _now,
    );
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
    r.armor.ceil(),
    r.shield.ceil(),
    _earned(r),
    r.charge,
    r.surge ~/ 6,
    (r.seconds * 2).floor(),
    ((r.boss?.hp ?? 0) / Prey.queen.hp * 200).ceil(),
    r.over,
  ].join('/');

  static int _earned(PilotRun r) =>
      Hangar.reward(floor: r.floor, kills: r.kills, first: false, full: true);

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
                _floorPicker(),
                const SizedBox(height: 8),
                _Showcase(floor: floor, stage: hangar.floor > 1 ? 3 : 1),
                const SizedBox(height: 8),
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
                  first
                      ? 'Thắng để mở Tầng ${floor + 1} và nhận thêm ${left > 0 ? Hangar.winBonus(floor) : Hangar.winBonus(floor) ~/ 3} linh kiện.'
                      : 'Tầng đã thắng, chơi lại vẫn nhận linh kiện từ quái.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: GcColors.textMuted),
                ),
                const SizedBox(height: 4),
                Text(
                  _allowance(left),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: GcColors.energy),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
          child: MainButton(
            'Vào trận',
            icon: Icons.play_arrow_rounded,
            onTap: _start,
          ),
        ),
      ],
    );
  }

  static String _decimal(double v) =>
      v < 100 ? v.toStringAsFixed(1) : '${v.round()}';

  static String _allowance(int left) => left > 0
      ? 'Hôm nay còn $left ván thưởng đủ'
      : 'Hết ván thưởng đủ hôm nay, mỗi ván nhận một phần ba';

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
      FilledButton(
        onPressed: () => setState(_resume),
        child: const Text('Chơi tiếp'),
      ),
      TextButton(
        onPressed: () => setState(() {
          paused = false;
          _stage = _Stage.garage;
        }),
        child: const Text('Bỏ ván'),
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
                      : run.seconds / bossSecond,
                  boss != null ? const Color(0xffe64ab0) : GcColors.amberTop,
                  boss != null ? 13 : 8,
                  label: boss != null ? 'Máu Nữ chúa' : 'Đường tới Nữ chúa',
                ),
              ),
              const SizedBox(width: 4),
              const ArtIcon('queen_face', size: 26, zoom: 1.3),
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
                  place: 'Lái máy · Tầng ${run.floor}',
                  badge: Opacity(
                    opacity: run.won ? 1 : .6,
                    child: ArtIcon(
                      'mech${run.stage}_0',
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
                      (
                        icon: Icons.lock_open_rounded,
                        text: 'Đã mở Tầng ${run.floor + 1}',
                        label: '',
                        color: GcColors.core,
                        count: null,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                SteelPlate(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hạ ${run.kills} quái trong ${_clock(run.seconds)} · Bùng sức ${run.surges} lần',
                      ),
                      if (run.boss case final b?)
                        Text(
                          'Nữ chúa còn ${(b.hp / b.maxHp * 100).ceil()}% máu',
                        ),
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
                if (!run.won)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 6),
                    child: Text(
                      'Nâng máy ở gara, hoặc ưu tiên bắn con ở gần tường và hứng pin để Bùng sức.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                Text(
                  _allowance(pay.left),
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
                    floor = math.min(
                      hangar.floor,
                      run.floor + (run.won ? 1 : 0),
                    );
                    _stage = _Stage.garage;
                    _focus();
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: MainButton(
                  run.won ? 'Tầng tiếp' : 'Chơi lại',
                  icon: Icons.play_arrow_rounded,
                  onTap: () {
                    if (run.won) floor = run.floor + 1;
                    _start();
                  },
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

/// Máy đứng trên sàn của khu, có quầng sáng phía sau.
class _Showcase extends StatelessWidget {
  const _Showcase({required this.floor, required this.stage});
  final int floor, stage;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: CustomPaint(
        size: Size(
          box.maxWidth,
          math.min(box.maxWidth * .72, MediaQuery.sizeOf(context).height * .31),
        ),
        painter: _ShowcasePainter(zoneOf(floor).board, stage),
      ),
    ),
  );
}

class _ShowcasePainter extends CustomPainter {
  _ShowcasePainter(this.board, this.stage) : super(repaint: ZArt.current);
  final String board;
  final int stage;

  @override
  void paint(Canvas canvas, Size size) {
    final art = ZArt.current.value, image = art?.picture(board);
    final room = Offset.zero & size;
    canvas.drawRect(room, Paint()..color = GcColors.deck);
    if (image != null) {
      final w = image.width.toDouble();
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, w * .5, w, w * size.height / size.width),
        room,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    canvas.drawRect(room, Paint()..color = const Color(0x55000814));
    final c = size.center(Offset.zero);
    if (art != null) {
      canvas.drawImageRect(
        art.glow,
        const Rect.fromLTWH(0, 0, 64, 64),
        Rect.fromCircle(center: c, radius: size.height * .75),
        Paint()
          ..blendMode = BlendMode.plus
          ..colorFilter = const ColorFilter.mode(
            Color(0x99ffa21a),
            BlendMode.modulate,
          ),
      );
    }
    canvas.drawOval(
      Rect.fromCenter(
        center: c + Offset(0, size.height * .33),
        width: size.height * .8,
        height: size.height * .2,
      ),
      Paint()..color = const Color(0x77000000),
    );
    if (art?.draw(canvas, 'mech${stage}_0', c, size.height * 1.32) != true) {
      canvas.drawCircle(
        c,
        size.height * .3,
        Paint()..color = GcColors.amberTop,
      );
    }
  }

  @override
  bool shouldRepaint(_ShowcasePainter old) =>
      old.board != board || old.stage != stage;
}
