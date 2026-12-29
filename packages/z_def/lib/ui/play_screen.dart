import 'dart:async';

import 'package:flutter/scheduler.dart' show Ticker;

import '../core/progress.dart';
import '../core/storage.dart';

import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/catalog.dart';
import '../core/game.dart';
import 'art.dart';
import 'board_fx.dart';
import 'board_painter.dart';
import 'fx_kit.dart';
import 'boss_intro.dart';
import 'palette.dart';
import 'command_view.dart';
import 'pieces.dart';
import 'result.dart';
import 'steel.dart';
import 'zones.dart';
import 'evolution_view.dart';
import 'extra_view.dart';
import 'mech_painter.dart' show RigLook;
import '../core/evolution.dart';

part 'deputy_play.dart';
part 'fusion_drag.dart';

enum _Mode { select, move, strike, focus }

String _number(num value) => value.toStringAsFixed(
  value % 1 == 0
      ? 0
      : value % .5 == .25
      ? 2
      : 1,
);

/// Đi đâu sau trận. Không có gì nghĩa là về căn cứ.
enum BattleExit { workshop, next }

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
    this.clock,
  });
  final Scenario scenario;
  final Scenario? next;
  final VoidCallback? prepareChapter;
  final Campaign campaign;
  final int level;
  final Loadout loadout;
  final int seed;

  /// Cố định cho test.
  final DateTime Function()? clock;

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

  /// Thời gian còn lại của màn trùm ra mắt và của đoạn chậm lúc ngã ngũ,
  /// tính bằng phần triệu giây. [_met] là trùm của đợt này đã ra mắt.
  int _intro = 0, _ending = 0;
  bool _met = false;
  static const _finale = 900000, _bossFinale = 1900000;

  /// Trùm vừa gục ở nhịp cuối nên cảnh nổ dây chuyền diễn trọn, chạm để qua.
  bool _toppled = false;
  int _xpBefore = 0, _paidThrough = -1;
  Payout? payout;
  Discovery? discovery;
  String? _notice;

  /// Đã báo quái đầu đàn ra sân.
  bool _led = false;
  String get _chief => Zone.of(chapterOf(game.level)).chief;
  bool _storageError = false;

  /// Đợt thêm: đang hỏi, đã bỏ giữa chừng, linh kiện thêm và lõi đã nhận.
  bool _offering = false, _left = false;
  int extraParts = 0;
  BossKind? _core, _newCore;

  /// Máy chỉ huy và Sinh tồn không có đợt thêm.
  bool get _extendable => Extra.open(widget.level) && !widget.scenario.boss;
  bool get _won => game.victory != null || game.phase == Phase.won;
  int? selected;
  BoardFx _fx = BoardFx();
  Fusion? fusion;
  final _drag = _FusionDrag();
  void _updateDrag(VoidCallback change) => setState(change);
  TowerType preview = TowerType.gun;
  _Mode _mode = _Mode.select;

  Tower? get _tower => selected == null ? null : game.at(selected!);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_frame);
    FrameMeter.watch();
    _reset();
  }

  Future<void> _save() => _saveProgress(upload: true);

  Future<void> _saveProgress({required bool upload}) async {
    try {
      await widget.campaign.save(upload: upload);
      if (mounted) setState(() => _storageError = false);
    } catch (_) {
      if (mounted) setState(() => _storageError = true);
    }
  }

  Game _create() => Game(
    widget.scenario,
    seed: widget.seed,
    level: widget.level,
    effects: true,
    progress: widget.campaign.progress,
    battleModules: true,
    freeFusion: true,
    doctrines: widget.campaign.progress.command.doctrines,
    zoneMachines: true,
    missions: true,
    bossActs: widget.scenario.boss,
    loadout: Loadout(
      towers: widget.loadout.towers,
      skills: widget.loadout.skills,
      modules: widget.campaign.progress.defaultsFor(widget.loadout.towers),
    ),
  );

  Set<String> _sheets() => {
    ...sheetsFor(game),
    if (_extendable) widget.campaign.progress.hangar.rig.sheet,
  };

  final _cards = <Herd>[];
  Timer? _cardTimer;
  void _nextCard() {
    _cardTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      setState(() => _cards.removeAt(0));
      if (_cards.isNotEmpty) _nextCard();
    });
  }

  void _reset() {
    _lastBlock = _lastAttack = -1;
    _cards.clear();
    _cardTimer?.cancel();
    _paidThrough = -1;
    _xpBefore = widget.campaign.progress.command.xp;
    payout = null;
    discovery = null;
    _offering = _left = false;
    extraParts = 0;
    _core = _newCore = null;
    game = _create();
    ZArt.focus(this, _sheets());
    _fx = BoardFx();
    _units = _intro = _ending = 0;
    _led = false;
    _met = _toppled = false;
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
    _cardTimer?.cancel();
    _ticker.dispose();
    FrameMeter.leave();
    ZArt.release(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && !_done) setState(_pause);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _theme = ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
      colorSchemeSeed: GcColors.core,
      outlinedButtonTheme: steelOutlined,
    );
    // AlarmHost có thể đẩy màn chuông trong cùng Activity.
    if (ModalRoute.isCurrentOf(context) == false && !_done) _pause();
  }

  /// Trận đã khép lại, không còn gì để tạm dừng.
  bool get _done => game.over || _left;

  void _pause() {
    _drag.clear();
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

  /// Trùm vừa vào trận thì dừng lại cho nó ra mắt. Trả về true khi trận
  /// đang chờ.
  bool _greet(int micros) {
    if (game.mother == null || !game.fighting) return false;
    if (!_met) {
      _met = true;
      _intro = BossIntro.length;
      game.progress.buzzHard();
    } else if (_intro > 0) {
      _intro = _intro > micros ? _intro - micros : 0;
    } else {
      return false;
    }
    setState(() {});
    return true;
  }

  /// Trận đã ngã ngũ: chỉ vụ nổ cuối diễn nốt ở nửa tốc độ.
  bool _linger(int micros) {
    if (_ending <= 0) return false;
    _ending = _ending > micros ? _ending - micros : 0;
    _fx.after += micros * hz / (_toppled ? 1050000 : 2000000);
    if (_ending == 0 && _done) _ticker.stop();
    setState(() {});
    return true;
  }

  void _skipFinale() => setState(() {
    _ending = 0;
    if (_done) _ticker.stop();
  });

  /// Thắng thì diễn đoạn cuối rồi mới sang màn sau.
  void _celebrate() {
    final p = widget.campaign.progress;
    if (game.mother != null) {
      p.buzzHard();
    } else {
      p.buzzSoft();
    }
    if (p.reduced) return;
    _toppled = game.tick - (_fx.fellAt ?? -hz) < hz ~/ 2;
    _ending = _toppled ? _bossFinale : _finale;
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  int _lastBlock = -1, _lastAttack = -1;
  void _step() {
    final lost = game.mission?.lost;
    _fx.remember(game);
    game.step();
    if (game.mission?.lost != lost) game.progress.buzzSoft();
    if (game.mother case final m?) {
      if (m.blockAt > _lastBlock) {
        _lastBlock = m.blockAt;
        game.progress.buzzSoft();
      }
      if (m.attackAt > _lastAttack) {
        _lastAttack = m.attackAt;
        game.progress.buzzHard();
      }
    }
    final before = _cards.length;
    for (final h in game.encountered) {
      if (!widget.campaign.progress.herds.add(h.name)) continue;
      _cards.add(h);
      if (_cards.length == 1) _nextCard();
    }
    if (_cards.length > before) unawaited(_saveProgress(upload: false));
  }

  void advance(int micros) {
    if (_drag.source != null) return;
    if (_linger(micros)) return;
    if (!paused && _greet(micros)) return;
    if (paused ||
        game.over ||
        game.phase == Phase.prepare ||
        game.phase == Phase.choice ||
        _forecastOpen) {
      return;
    }
    _units += micros * hz * speed;
    if (_units < 1000000) {
      _fx.pace.value = _units / 1000000;
      return;
    }
    final before = game.phase;
    while (_units >= 1000000 && !game.over && game.phase != Phase.choice) {
      _units -= 1000000;
      _step();
    }
    _fx.observe(game);
    if (game.leader != null && !_led) {
      _led = true;
      _notice = '$_chief ra sân · Dồn đòn trước khi nó tới tường';
      game.progress.buzzHard();
    }
    _onPhaseChange(before);
    // Trận dừng ở đây thì vẽ đúng nhịp cuối.
    _fx.pace.value = game.over || game.phase == Phase.choice
        ? 1
        : _units / 1000000;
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
      if (_paidThrough >= game.extra) return;
      _paidThrough = game.extra;
      if (game.phase == Phase.won) {
        if (game.mother != null) {
          widget.campaign.progress.felled(game.bossKind);
        }
        _celebrate();
      } else if (game.mission?.failed == true && !game.progress.reduced) {
        _ending = _finale;
      }
      if (_ending == 0) _ticker.stop();
      if (game.extra == 0) {
        _settle();
      } else {
        _settleExtra();
      }
      _offering = _extendable && game.canExtend;
      unawaited(_save());
    }
  }

  DateTime get _now => (widget.clock ?? DateTime.now)();
  int get _felled => game.kills.values.fold(0, (a, b) => a + b);

  /// Trận xong: trả thưởng, chấm sao và ghi việc trong ngày.
  void _settle() {
    final p = widget.campaign.progress;
    payout = p.finish(
      level: widget.level,
      earnedStars: game.stars,
      killsReward: game.partsFromKills,
      waves: game.durations.length,
      stats: game.matchStats,
      day: _now,
    );
    p.tally(_now, {
      Quest.win: game.phase == Phase.won ? 1 : 0,
      Quest.sweep: _felled,
    });
    if (payout!.firstWin && stageOf(widget.level) == 5) {
      widget.prepareChapter?.call();
    }
    if (widget.next != null) discovery = payout!.discovery;
  }

  /// Xong một đợt thêm. Vỡ tường thì phần cược đã rút từ lúc bấm Đánh tiếp.
  void _settleExtra() {
    if (game.phase != Phase.won) return;
    final pay = widget.campaign.progress.clearExtra(
      widget.level,
      game.extra,
      payout!,
    );
    extraParts += pay.parts;
    _core ??= _newCore = pay.core;
  }

  void _extend() {
    final cleared = game.cleared;
    if (!game.extend()) return;
    extraParts -= widget.campaign.progress.stakeExtra(cleared, payout!);
    _offering = false;
    _newCore = null;
    _units = 0;
    _clear();
    _run();
    unawaited(_save());
  }

  /// Bỏ đợt thêm đang đánh: về màn kết quả như khi vỡ tường.
  void _abandon() {
    paused = false;
    _left = true;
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
            ? 'Cần 50 năng lượng để Bùng sức'
            : t.offline > 0
            ? 'Tháp đang tạm ngừng'
            : t.type == TowerType.antiAir
            ? 'Chưa có mắt bay trong vùng'
            : 'Chưa có quái trong vùng';
      }
      return;
    }
    switch (_mode) {
      case _Mode.strike:
        if (game.strike(row)) {
          _fx.observe(game);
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

  static String _weakness(Mother m) => switch (m.kind) {
    BossKind.eye =>
      m.shut
          ? 'Đang nhắm mắt · Để dành đòn mạnh'
          : 'Mở mắt rồi · Đánh mạnh ngay',
    BossKind.giant when m.sides > 0 => 'Bắn vỡ bình ở cột 3 và 5',
    BossKind.hound when m.sides > 0 => 'Hạ đầu bên ở cột 3 và 5 trước',
    _ => 'Hở rồi · Tập trung vào cột 4',
  };

  /// Dòng nhắc riêng của đợt thêm khi chưa chọn gì.
  String get _extraHint {
    final p = widget.campaign.progress, m = game.mech!;
    if (m.active) {
      return '${m.rig.label} còn ${(m.left / hz).ceil()} giây · Kéo ngang để lái';
    }
    final ahead = p.extraPot(game.extra, payout!);
    return 'Đang giữ +$extraParts · Qua đợt này: +$ahead${game.extra == Extra.coreAt && !p.extraCore(chapterOf(widget.level)) ? ' và 1 lõi' : ''}';
  }

  String get _hint {
    if (_notice != null) return _notice!;
    if (_mode == _Mode.move) {
      return game.fighting
          ? 'Chạm ô trống · ngừng bắn 2 giây'
          : 'Chạm ô trống hoặc tháp cần đổi chỗ';
    }
    if (_mode == _Mode.focus) return 'Chạm vào quái cần tập trung đánh';
    if (_mode == _Mode.strike) {
      return 'Chạm ${game.progress.skills[Skill.strike] == 5 ? "hàng đầu (2 hàng)" : "một hàng"} để gọi Không kích · ${game.stats(Skill.strike).power} sát thương';
    }
    final t = _tower;
    if (t == null) {
      if (selected == null) {
        if (game.extra > 0) return _extraHint;
        if (game.phase == Phase.rest && game.freeMove) {
          return 'Chạm tháp để dời hoặc đổi chỗ miễn phí ${game.movesLeft} lần';
        }
        if (game.mother case final m? when m.core.hp > 0) {
          if (m.casting) {
            return 'Chặn đòn lớn! Dồn Không kích, máy và Bùng sức vào trùm';
          }
          if (m.stagger > 0) return 'Trùm đang choáng · Đánh mạnh ngay';
          final stage = switch (m.phase) {
            _ when m.mad =>
              m.sides > 0 ? m.kind.advice(true) : 'Tập trung vào cột 4',
            _ when m.kind != BossKind.queen => _weakness(m),
            BossPhase.factory => 'Phá túi trứng ở cột 3 và 5',
            BossPhase.shield =>
              'Màng nhầy ${(m.core.shield / 1000).ceil()} · Chặn hai cánh',
            BossPhase.exposed => 'Hở bụng · Tập trung vào cột 4',
          };
          return '${m.core.hp}/${m.core.maxHp} · $stage';
        }
        if (game.towers.any(game.canSurge)) {
          return 'Chạm tháp có mũi tên vàng để lên Siêu tháp';
        }
        if (game.towers.length == game.positions.length) {
          return 'Chạm tháp để đổi ưu tiên · Giữ để Bùng sức';
        }
        return 'Chạm ô + trên tường thép để xem vùng bắn';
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
        TowerType.vine => 'Trói quái nhanh hoặc trùm · $damage mỗi ${_number(1 / tower.rate)} giây',
        TowerType.swamp => 'Axit chậm ${tower.mudStrength}% · $damage mỗi đòn, kéo Quái đào đất lên',
        TowerType.coil => '$damage mỗi ${_number(1 / tower.rate)} giây · 3 × 3, cả Mắt bay',
        TowerType.mortar => '$damage lan 0,8 ô · hàng 8–14, chỉ mặt đất',
        TowerType.gun => '$damage sát thương × ${_number(tower.rate)} phát/giây',
        TowerType.cannon => '$damage lan ${_number(game.splashRadius)} ô mỗi ${_number(1 / tower.rate)} giây',
        TowerType.ice => 'Làm chậm ${game.slow}%',
        TowerType.antiAir => '$damage mỗi ${(1 / tower.rate).toStringAsFixed(2)} giây · đất 30%',
        TowerType.seer => 'Soi con khỏe nhất cả bàn, chịu thêm ${tower.sight}% từ tháp khác',
        TowerType.jar => 'Bẫy quái đi đất · $damage lan ${_number(game.blast(tower))} ô, để dành ${tower.stock} bình',
        TowerType.kennel => 'Giữ ${tower.jaws} quái đi đất trong ${_number(tower.gripSeconds)} giây · $damage mỗi nhát cắn',
        TowerType.beam => 'Xuyên cột · $damage–${_number(60 * tower.factor * tower.speedFactor)} mỗi giây',
      }}';
    }
    if (t.absorbed case final gift?) {
      return '${t.label} · ${gift.effectOn(t.type)}';
    }
    if (game.fusionOpen &&
        t.readyToFuse &&
        !t.surged &&
        game.towers.any((keep) => game.canFuse(keep, t))) {
      return 'Kéo lên tháp cấp 3 khác để ghép';
    }
    if (game.phase == Phase.rest) {
      return game.freeMove
          ? 'Dời hoặc đổi chỗ miễn phí ${game.movesLeft} lần'
          : 'Đã dùng lượt dời miễn phí';
    }
    if (t.cooldown > 0) {
      return '${t.label} · Hồi Bùng sức ${(t.cooldown / hz).ceil()} giây';
    }
    return 'Giữ ${t.label} để Bùng sức · ${game.overloadPrice} năng lượng · ${switch (t.type) {
      TowerType.spore || TowerType.vine || TowerType.swamp || TowerType.coil || TowerType.mortar => 'Bắn ngay 1 loạt',
      TowerType.gun => '×2 trong 6 giây',
      TowerType.cannon => '3 quả',
      TowerType.ice => 'Đóng băng 2 giây',
      TowerType.antiAir => 'Tối đa 5 mắt bay',
      TowerType.beam => 'Tối đa trong 6 giây',
      TowerType.seer => 'Soi cả bàn 4 giây',
      TowerType.jar => 'Thả ngay 3 bình',
      TowerType.kennel => 'Chó ra ngay, cắn mạnh gấp đôi',
    }}';
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _done || game.phase == Phase.prepare || paused,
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
              child: _content(),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _content() => _done && _ending == 0
      ? _afterBattle()
      : paused
      ? _covered(_paused())
      : game.phase == Phase.choice
      ? _covered(_orders())
      : _forecastOpen
      ? _forecast()
      : _play();

  /// Bàn đấu mờ phía sau, [child] nổi lên trên.
  Widget _covered(Widget child) => Stack(
    fit: StackFit.expand,
    children: [
      ExcludeSemantics(child: IgnorePointer(child: _play())),
      ColoredBox(
        color: GcColors.background.withValues(alpha: .72),
        child: Center(child: child),
      ),
    ],
  );

  Widget _paused() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text(
        'Đang tạm dừng',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      if (game.doctrines.isNotEmpty)
        Text(
          'Học thuyết · ${game.doctrines.map((d) => d.label).join(" · ")}',
          textAlign: TextAlign.center,
        ),
      const SizedBox(height: 16),
      SteelButton(
        onPressed: () => setState(_run),
        child: const Text('Chơi tiếp'),
      ),
      if (game.extra > 0)
        TextButton(
          onPressed: () => setState(_abandon),
          child: Text('Dừng ở đây, giữ +$extraParts linh kiện thêm'),
        )
      else
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Bỏ ván'),
        ),
    ],
  );

  /// Ba thẻ lệnh nổi trên bàn trận mờ, chạm một thẻ là vào đợt 3.
  Widget _orders() => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.all(16),
    children: [
      const Center(child: ArtIcon('core_0', size: 92, plain: GcColors.core)),
      const Text(
        'Z · Mệnh lệnh chiến thuật',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 22,
          shadows: lifted,
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          const Tag('Đã xong đợt 2', GcColors.pulse),
          Tag(
            'Tường ${game.wall}/${game.maxWall}',
            GcColors.core,
            icon: Icons.shield,
          ),
          Tag(
            '${_number(game.energy)} năng lượng',
            GcColors.energy,
            icon: Icons.bolt,
          ),
        ],
      ),
      const SizedBox(height: 10),
      const Text(
        'Chọn một lệnh cho trận này',
        textAlign: TextAlign.center,
        style: TextStyle(color: GcColors.textMuted),
      ),
      const SizedBox(height: 10),
      for (final t in game.choices)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: _order(t)),
    ],
  );

  Widget _order(Tactic t) {
    final (icon, color) = switch (t) {
      Tactic.energy => (Icons.bolt, GcColors.energy),
      Tactic.barrier => (Icons.shield, GcColors.slow),
      Tactic.mend => (Icons.build, GcColors.core),
      Tactic.focus => (Icons.gps_fixed, GcColors.enemy),
      Tactic.power => (Icons.speed, GcColors.amberTop),
      Tactic.discharge => (Icons.flash_on, GcColors.mutation),
      Tactic.refresh => (Icons.refresh, GcColors.pulse),
      Tactic.scout => (Icons.radar, GcColors.cannon),
    };
    return SteelTap(
      key: ValueKey('order-${t.name}'),
      radius: 16,
      outline: color.withValues(alpha: .7),
      padding: const EdgeInsets.all(12),
      onTap: () => setState(() {
        if (!game.choose(t)) return;
        _forecastOpen = t == Tactic.scout;
        _run();
      }),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .17),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.label,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16.5,
                    color: color,
                  ),
                ),
                Text(game.explain(t)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _forecast() {
    final groups = <(int, String), List<int>>{};
    for (final r in game.forecast) {
      (groups[(r.tick ~/ hz, r.herd?.label ?? r.type.label)] ??= []).add(
        r.column,
      );
    }
    final rows = groups.entries.toList();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const Text(
            'Dò hang · Đợt 3',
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
                  title: Text('${row.key.$2} × ${row.value.length}'),
                  subtitle: Text('Cột ${columns.join(", ")}'),
                );
              },
            ),
          ),
          SteelButton(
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
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Semantics(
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

  static const _sheet = BoardPainter.sheet;
  static const _grid = BoardPainter.grid;

  /// Sàn trận phủ hết chiều ngang; lưới chạm nằm lọt giữa hai dãy ống thép.
  Widget _stage() => LayoutBuilder(
    builder: (context, box) {
      final side = box.maxWidth * _grid.left / _sheet.width;
      // Thử thách đã chốt từ lúc thắng nên đợt thêm không nhắc nữa.
      final tasked = game.challenge != null && game.extra == 0;
      final top = _hudHeight + (tasked ? 24 : 0);
      final size = Size(
        box.maxWidth - side * 2,
        (box.maxHeight - top).clamp(1, double.infinity),
      );
      return ClipRect(
        child: Stack(
          children: [
            Positioned(
              left: side,
              top: top,
              width: size.width,
              height: size.height,
              child: Listener(
                onPointerDown: _down,
                onPointerMove: (e) => _movePointer(e, size),
                onPointerUp: (e) => _dropPointer(e.pointer),
                onPointerCancel: (e) => _dropPointer(e.pointer, cancel: true),
                child: GestureDetector(
                  key: const Key('z-board'),
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (e) {
                    if (!_drag.moved) {
                      setState(() => _touch(e.localPosition, size));
                    }
                  },
                  onLongPressStart: (e) {
                    if (_drag.moved) return;
                    _drag.pointer = null;
                    setState(() => _touch(e.localPosition, size, hold: true));
                  },
                  // Chờ đủ tranh của trận rồi mới hiện để không nháy hình thay.
                  child: ValueListenableBuilder(
                    valueListenable: ZArt.current,
                    builder: (context, art, board) => AnimatedOpacity(
                      opacity: art?.busy ?? false ? 0 : 1,
                      duration: const Duration(milliseconds: 150),
                      child: board,
                    ),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: size,
                        painter: BoardPainter(
                          game,
                          selected,
                          preview,
                          DefaultTextStyle.of(context).style,
                          fusion: fusion,
                          dragging: _drag.source,
                          hover: _drag.target,
                          finger: _drag.finger,
                          fx: _fx,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: side,
              top: top + size.height * .06,
              child: const FrameTag(),
            ),
            if (_cards.firstOrNull case final h? when _drag.source == null)
              Positioned(
                left: side + 8,
                right: side + 8,
                top: top + size.height * (game.mission == null ? .22 : .26),
                child: IgnorePointer(
                  child: ColoredBox(
                    color: const Color(0xe6222f3c),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Row(
                        children: [
                          ArtIcon('${h.name}_0', size: 36),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${h.label} · ${h.rule.toLowerCase()}, ${h.tip.toLowerCase()}.',
                              style: const TextStyle(
                                fontSize: 12,
                                color: GcColors.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (game.extra > 0 && game.phase == Phase.rest)
              Positioned(
                left: 24,
                right: 24,
                top: top + size.height * .22,
                child: _banner(),
              ),
            if (_ending > 0 && _toppled)
              Positioned.fill(
                child: GestureDetector(
                  key: const Key('boss-finale'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _skipFinale,
                  child: const Align(
                    alignment: Alignment(0, .5),
                    child: SkipHint(),
                  ),
                ),
              ),
            if (_intro > 0)
              Positioned.fill(
                child: BossIntro(
                  game.bossKind,
                  mad: game.mad,
                  tip: game.bossKind.advice(game.mad),
                  time: 1 - _intro / BossIntro.length,
                  still: game.progress.reduced,
                  onSkip: () => setState(() => _intro = 0),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: top,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [GcColors.background, Color(0x00141a22)],
                    stops: [.35, 1],
                  ),
                ),
                child: Column(
                  children: [
                    SizedBox(height: _hudHeight, child: _hud()),
                    if (tasked)
                      Container(
                        height: 22,
                        constraints: BoxConstraints(
                          maxWidth: box.maxWidth - 24,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xe6141a22),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: _challengeLine(),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  static const _hudHeight = 52.0;

  /// Máy đang ra trận thì kéo ngang trên bàn là lái.
  bool get _driving => game.mech?.active ?? false;
  void _drive(Offset at, Size size) => setState(
    () => game.steer(
      (at.dx * columns / size.width).floor().clamp(0, columns - 1) + 1,
    ),
  );

  Widget _banner() => Center(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xe63a1212),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GcColors.enemy, width: 2),
      ),
      child: FittedBox(
        child: Text(
          'Đợt thêm ${game.extra} · Quái trâu gấp ${times(game.extraHealth)} lần',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
      ),
    ),
  );

  /// Tên đợt và một dòng nhỏ bên dưới.
  (String, String?) _title() {
    if (game.extra > 0) {
      return (
        'Đợt thêm ${game.extra}',
        game.phase == Phase.rest
            ? 'Nghỉ · ${(game.rest / hz).ceil()} giây'
            : 'Trâu gấp ${times(game.extraHealth)} · ${game.waveTick ~/ hz} s',
      );
    }
    // Vừa ngã ngũ thì không còn đợt sau để báo hướng.
    final direction = game.fighting || game.over
        ? null
        : game.scenario.direction(game.wave);
    return game.phase == Phase.prepare
        ? ('Chuẩn bị', direction)
        : game.fighting || game.over
        ? (
            'Đợt ${game.wave}/${game.scenario.waves.length}',
            '${game.mother != null
                ? game.bossKind.title(game.mad)
                : (game.leader?.hp ?? 0) > 0
                ? _chief
                : game.wave == game.scenario.waves.length
                ? "Tổng tấn công"
                : "Giao chiến"} · ${game.waveTick ~/ hz} s',
          )
        : ('Nghỉ · ${(game.rest / hz).ceil()} giây', direction);
  }

  Widget _back() => SizedBox(
    width: 34,
    child: IconButton(
      tooltip: 'Quay lại',
      padding: EdgeInsets.zero,
      onPressed: () => Navigator.maybePop(context),
      icon: const Icon(Icons.arrow_back),
    ),
  );

  /// Thanh trên: tường thép, đợt, năng lượng, tốc độ và tạm dừng.
  Widget _hud() {
    final (title, detail) = _title();
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 6, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _back(),
          const SizedBox(width: 2),
          Expanded(flex: 11, child: _wallPlate()),
          const SizedBox(width: 4),
          Expanded(
            flex: 11,
            child: SteelPlate(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              child: _fit(
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (detail != null)
                      Text(
                        game.fighting || game.over || game.extra > 0
                            ? detail
                            : 'Hướng $detail',
                        style: gcNumbers.copyWith(
                          fontSize: 11,
                          height: 1.2,
                          color: GcColors.textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            flex: 8,
            child: SteelPlate(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: _fit(
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Nảy nhẹ khi năng lượng của quái vừa bay tới.
                    Transform.scale(
                      scale: 1 + .3 * _fx.landing(game),
                      child: const Icon(
                        Icons.bolt,
                        color: GcColors.energy,
                        size: 22,
                      ),
                    ),
                    Text(
                      _number(game.energy),
                      style: gcNumbers.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 38,
            child: SteelPlate(
              radius: 14,
              child: TextButton(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  foregroundColor: speed == 2 ? GcColors.energy : GcColors.text,
                ),
                onPressed: () => setState(() => speed = 3 - speed),
                child: Text(
                  '×$speed',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 38,
            child: SteelPlate(
              radius: 14,
              child: IconButton(
                tooltip: 'Tạm dừng',
                padding: EdgeInsets.zero,
                onPressed: () => setState(_pause),
                icon: const Icon(Icons.pause_rounded),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _wallPlate() {
    final walls = game.gateWalls, maxima = game.gateMaxWalls;
    return SteelPlate(
      padding: const EdgeInsets.fromLTRB(7, 3, 9, 3),
      child: Row(
        children: [
          const Icon(Icons.shield, color: Color(0xff58d86b), size: 19),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: _fit(
                    Text(
                      '${walls.length == 1 ? game.wall : walls.join(" · ")}${game.barrier > 0 ? " +${game.barrier}" : ""}',
                      style: gcNumbers.copyWith(
                        fontSize: 14,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    for (final (i, wall) in walls.indexed) ...[
                      if (i > 0) const SizedBox(width: 3),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            minHeight: 8,
                            value: maxima[i] == 0 ? 0 : wall / maxima[i],
                            backgroundColor: GcColors.edge,
                            color: wall * 100 < maxima[i] * 35
                                ? GcColors.enemy
                                : const Color(0xff6fe04f),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _play() => Column(
    children: [
      Expanded(child: _stage()),
      DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: GcColors.edge, width: 3)),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xff39434f), Color(0xff20262f)],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(7, 0, 7, 6),
          child: _controls(),
        ),
      ),
    ],
  );

  /// Bảng điều khiển dưới bàn: gợi ý, thẻ tháp và hàng nút.
  Widget _controls() {
    final t = _mode == _Mode.select ? _tower : null;
    if (_drag.source case final add?) return _fusionPanel(add);
    final options =
        !game.battleModules ||
            t == null ||
            (t.fusion != null && t.absorbed == null)
        ? const <Module>[]
        : game.progress.researched(t.type).toList();
    final next = t?.battleLevel == 2 && options.isNotEmpty
        ? game.nextModule(t!.type)
        : null;
    final locked = options.isNotEmpty && t!.battleLevel < 3;
    final prepare = game.phase == Phase.prepare;
    return Column(
      children: [
        SizedBox(
          height: 26,
          child: _fit(
            Text(
              game.rage > 0 && game.fighting
                  ? 'Quái nổi giận · Sát thương lên tường ×${1 << game.rage}'
                  : locked && _notice == null
                  ? (next == null
                        ? 'Module mở ở cấp 3'
                        : 'Module mở ở cấp 3 · Nâng 3 gắn ${next.label}')
                  : _hint,
              style: const TextStyle(
                color: GcColors.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        // Chia lại đúng 92 điểm, giữ nguyên sân và hàng kỹ năng.
        if (options.isNotEmpty)
          SizedBox(
            height: 44,
            child: Row(
              children: [for (final m in options) _moduleButton(t!, m)],
            ),
          ),
        SizedBox(height: options.isEmpty ? 92 : 48, child: _actions()),
        const SizedBox(height: 6),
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
                  fill: _amber,
                ),
              if (prepare && selected == null)
                Expanded(child: _fit(Text('Tường thép · ${game.maxWall} máu'))),
              if (game.fighting || game.over) ...[
                for (final skill in game.loadout.skills) _skill(skill),
                if (game.machine case final m?) _machineButton(m),
                if (game.mech case final m?) _callButton(m),
              ] else
                _button(prepare ? 'Bắt đầu' : 'Đợt tiếp', _start, fill: _teal),
            ],
          ),
        ),
      ],
    );
  }

  static const _amber = [GcColors.amberTop, GcColors.amberBottom];
  static const _teal = [GcColors.tealTop, GcColors.tealBottom];
  static const _blue = [Color(0xff4fb0f0), Color(0xff1f5fa8)];

  Widget _machineButton(MachineState m) {
    final color = m.kind.color;
    final charged = m.charges > 0;
    final number = charged
        ? '${m.power}%'
        : '${((m.rechargeTicks - m.chargeTicks) / hz).ceil()}s';
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Tooltip(
          message: m.kind.hint,
          child: Semantics(
            label: '${m.kind.label}, ${m.charges} lượt, $number',
            button: true,
            enabled: m.ready,
            child: GestureDetector(
              key: const ValueKey('zone-machine'),
              behavior: HitTestBehavior.opaque,
              onTap: m.ready && _intro == 0
                  ? () => setState(() {
                      if (!game.activateMachine()) return;
                      _notice = null;
                      game.progress.buzzSoft();
                      _fx.observe(game);
                      _onPhaseChange(Phase.battle);
                    })
                  : null,
              child: SteelPlate(
                radius: 20,
                outline: charged && m.power > 0 ? color : null,
                shade: charged ? 0 : 1 - m.chargeTicks / m.rechargeTicks,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: LayoutBuilder(
                  builder: (_, bounds) {
                    final small = bounds.maxWidth < 90;
                    final icon = ArtIcon(
                      m.kind.frame(m.running),
                      size: small ? 18 : 24,
                      zoom: 1.38,
                      plain: color,
                    );
                    final info = Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          height: 18,
                          child: _fit(
                            Text(
                              m.kind.label,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          height: 18,
                          child: _fit(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (small) icon,
                                for (int i = 0; i < 3; i++)
                                  Container(
                                    width: small ? 6 : 8,
                                    height: small ? 6 : 8,
                                    margin: EdgeInsets.only(
                                      right: small ? 2 : 3,
                                    ),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: i < m.charges
                                          ? color
                                          : GcColors.background,
                                      border: Border.all(color: Colors.white54),
                                    ),
                                  ),
                                Text(
                                  number,
                                  style: TextStyle(
                                    color: color,
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                    return small
                        ? info
                        : Row(
                            children: [
                              icon,
                              Expanded(child: info),
                            ],
                          );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _callButton(WallMech m) => _button(
    m.active
        ? 'Còn ${(m.left / hz).ceil()}s'
        : m.ready
        ? 'Gọi máy'
        : 'Gọi máy · ${(m.wait / hz).ceil()}s',
    m.ready && _mode == _Mode.select
        ? () {
            if (game.call()) game.progress.buzzSoft();
          }
        : null,
    icon: Icons.smart_toy,
    fill: const [Color(0xffa56bff), Color(0xff5f2fb0)],
    shade: m.active ? .001 : (m.wait / WallMech.recharge).clamp(0, 1),
    tooltip: '${m.rig.label} ra giữ tường 20 giây',
  );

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
              } else if (game.cast(skill)) {
                _fx.cast(skill, game.tick);
              } else {
                _notice = skill == Skill.repair
                    ? 'Tường thép còn nguyên'
                    : 'Chưa có quái';
              }
            }
          : null,
      icon: switch (skill) {
        Skill.strike => Icons.rocket_launch,
        Skill.repair => Icons.build,
        Skill.emp => Icons.wifi_tethering,
      },
      fill: switch (skill) {
        Skill.strike => _amber,
        Skill.repair => _teal,
        Skill.emp => _blue,
      },
      shade: (remaining / game.stats(skill).cooldownTicks).clamp(0, 1),
    );
  }

  Widget _fit(Widget child) => Center(
    child: FittedBox(fit: BoxFit.scaleDown, child: child),
  );

  Widget _button(
    String label,
    VoidCallback? action, {
    Color? accent,
    List<Color>? fill,
    IconData? icon,
    double shade = 0,
    String? sub,
    bool cost = false,
    String? tooltip,
  }) {
    final enabled = action != null;
    final compactSkill =
        game.machine != null &&
        game.mech != null &&
        fill != null &&
        sub == null;
    final amber = fill == _amber && shade == 0;
    final color = amber
        ? GcColors.ink
        : fill != null
        ? Colors.white
        : accent ?? GcColors.text;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        // Nút đang hồi giữ màu, phần tối thu dần; nút chưa dùng được thì mờ.
        child: Opacity(
          opacity: enabled || shade > 0 ? 1 : .5,
          child: SteelPlate(
            colors: fill ?? const [GcColors.steelTop, GcColors.steelBottom],
            radius: fill == null ? 12 : 20,
            shade: shade,
            child: SizedBox.expand(
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: color,
                  disabledForegroundColor: color,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(fill == null ? 12 : 20),
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: sub == null ? 0 : 5,
                  ),
                ),
                onPressed: enabled
                    ? () => setState(() {
                        _notice = null;
                        action();
                      })
                    : null,
                child: Tooltip(
                  message:
                      tooltip ??
                      [label, ?sub, if (cost) 'năng lượng'].join(' '),
                  child: _fit(
                    sub != null
                        ? _stacked(label, sub, cost)
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (icon != null && !compactSkill) ...[
                                Icon(
                                  icon,
                                  size: 20,
                                  shadows: amber ? null : _lift,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Text(
                                label,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: fill == null ? null : 16,
                                  fontWeight: FontWeight.w700,
                                  shadows: fill == null || amber ? null : _lift,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stacked(String label, String sub, bool cost) {
    final compact = _tower?.battleModules == true;
    final height = compact ? 1.1 : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            height: height,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        SizedBox(height: compact ? 1 : 3),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (cost) const Icon(Icons.bolt, size: 18, color: GcColors.energy),
            Text(
              sub,
              style: gcNumbers.copyWith(
                height: height,
                fontSize: cost ? 17 : 14,
                color: GcColors.text,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ],
    );
  }

  static const _lift = [
    Shadow(color: Color(0x99000000), offset: Offset(0, 1.5)),
  ];

  /// Thẻ tháp: hình, tên và giá. Thẻ đủ tiền sáng, thiếu tiền thì mờ.
  Widget _card(TowerType type, {Fusion? fused}) {
    final label = fused?.label ?? type.label;
    final cost = fused?.cost ?? type.cost;
    final active = fused == null
        ? fusion == null && type == preview
        : fusion == fused;
    final locked = fused != null && !game.canBuildFusion;
    final element = fused?.pair ?? type.element.label;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
        child: Opacity(
          opacity: locked || game.energy < cost ? .55 : 1,
          child: SteelPlate(
            colors: active ? GcColors.selected : GcColors.steel,
            radius: 10,
            outline: active ? GcColors.core : null,
            child: SizedBox.expand(
              child: TextButton(
                key: Key('card-${fused?.name ?? type.name}'),
                style: TextButton.styleFrom(
                  foregroundColor: GcColors.text,
                  disabledForegroundColor: GcColors.text,
                  padding: const EdgeInsets.fromLTRB(3, 2, 3, 3),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: locked
                    ? null
                    : () => setState(() {
                        _notice = null;
                        preview = type;
                        fusion = fused;
                      }),
                child: Tooltip(
                  message: '$label · $element · $cost năng lượng',
                  child: Column(
                    children: [
                      Expanded(
                        child: _fit(
                          TowerIcon(
                            type,
                            coating: game.progress.command.paint(type),
                            size: 56,
                            fusion: fused,
                            tier: towerTier(game.progress.level(type)),
                            apex: game.progress.apex[type],
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 15,
                        child: _fit(
                          Text(
                            label,
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 19,
                        child: _fit(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.bolt,
                                size: 17,
                                color: GcColors.amberBottom,
                              ),
                              Text(
                                '$cost',
                                style: gcNumbers.copyWith(
                                  color: GcColors.energy,
                                  fontSize: 16,
                                  height: 1.1,
                                  fontWeight: FontWeight.w800,
                                ),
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
        ),
      ),
    );
  }

  void _remember(Tower t) {
    final p = widget.campaign.progress;
    if (p.lastModules[t.type] == t.module) return;
    p.lastModules[t.type] = t.module!;
    unawaited(_saveProgress(upload: false));
  }

  Widget _moduleButton(Tower t, Module m) {
    final active = t.module == m;
    final enabled = game.canSwitch(t, m);
    final color = Color(m.color);
    final rank = game.progress.modules[m.name]!;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Semantics(
          selected: active,
          child: Opacity(
            opacity: active || enabled ? 1 : .55,
            child: TextButton(
              key: ValueKey('battle-${m.name}'),
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                backgroundColor: GcColors.background,
                disabledBackgroundColor: active ? color : GcColors.background,
                foregroundColor: color,
                disabledForegroundColor: active
                    ? GcColors.background
                    : GcColors.text,
                side: BorderSide(color: active ? Colors.white : color),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: enabled
                  ? () => setState(() {
                      if (!game.switchModule(t.slot, m)) return;
                      _remember(t);
                      _notice =
                          '${m.label} · ${m.atRank(rank).split(".").first}';
                    })
                  : null,
              child: _fit(
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (active) ...[
                      const Icon(
                        Icons.check_circle,
                        color: GcColors.background,
                        size: 17,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      '${m.label} · Cấp $rank',
                      style: TextStyle(
                        color: active ? GcColors.background : GcColors.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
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
          for (final type in game.loadout.towers) _card(type),
          if (game.loadout.fusion case final f? when !game.freeFusion)
            _card(f.base, fused: f),
        ],
      );
    }
    final canMove =
        game.freeMove ||
        (game.fighting &&
            t.offline == 0 &&
            game.energy >= game.movePrice &&
            game.towers.length < game.positions.length);
    final upgrade = t.upgradeCost;
    return Row(
      children: [
        if (upgrade == null && (t.surged || game.surgeOpen))
          _button(
            'Siêu tháp',
            game.canSurge(t)
                ? () {
                    if (game.surge(t.slot)) {
                      _notice = 'Siêu tháp · ${t.surgeEffect}';
                      game.progress.buzzHard();
                    }
                  }
                : null,
            accent: GcColors.energy,
            sub: t.surged ? '×2,5' : _number(surgeCost),
            cost: !t.surged,
            tooltip: t.surgeEffect,
          )
        else
          _button(
            upgrade == null ? 'Cấp trận' : 'Nâng ${t.battleLevel + 1}',
            upgrade != null && t.offline == 0 && game.energy >= upgrade
                ? () {
                    if (game.upgrade(t.slot)) {
                      if (t.module case final m? when game.battleModules) {
                        _remember(t);
                        _notice = 'Đã gắn ${m.label}';
                      } else if (game.battleModules &&
                          game.progress.researched(t.type).isNotEmpty) {
                        _notice = null;
                      } else {
                        _notice =
                            'Cấp trận ${t.battleLevel} · Ngừng bắn 1 giây';
                      }
                    }
                  }
                : null,
            accent: GcColors.core,
            sub: upgrade == null ? '3 / 3' : _number(upgrade),
            cost: upgrade != null,
            tooltip: upgrade == null
                ? null
                : [
                    t.nextEffect,
                    if (t.battleLevel == 2 && t.fusion == null)
                      if (game.nextModule(t.type) case final m?)
                        'Gắn ${m.label}',
                    'Ngừng bắn 1 giây',
                  ].join(' · '),
          ),
        if (game.fighting)
          _button(
            'Bùng sức',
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
            sub: '${game.overloadPrice}',
            cost: true,
          ),
        if (t.type != TowerType.ice)
          _button(
            'Ưu tiên ↻',
            _priority,
            accent: GcColors.tower(t.type),
            sub: t.type == TowerType.vine && t.priority == Priority.nearest
                ? 'Nhanh nhất'
                : t.priority.label,
          ),
        if (game.fighting)
          _button(
            'Dời',
            canMove ? () => _mode = _Mode.move : null,
            sub: '${game.movePrice}',
            cost: true,
          )
        else
          _button('Dời / đổi', canMove ? () => _mode = _Mode.move : null),
        const SizedBox(width: 6),
        _button(
          'Bán',
          () {
            game.sell(t.slot);
            _clear();
          },
          accent: GcColors.enemyFast,
          sub: '+${_number(t.refund)}',
          cost: true,
        ),
      ],
    );
  }

  Widget _wager() {
    final p = widget.campaign.progress, pay = payout!, n = game.cleared;
    final chapter = chapterOf(widget.level);
    return ExtraOffer(
      place: 'Bài ${stageOf(widget.level)}',
      stars: game.stars,
      cleared: n,
      holding: extraParts,
      ahead: p.extraPot(n + 1, pay),
      risk: p.extraSafe(n, pay),
      harder: Extra.health(widget.level, n + 1),
      wall: game.wallPercent,
      mech: p.hangar.rig.label,
      waiting: p.extraCore(chapter) ? null : p.bossOf(chapter * 5),
      gained: _newCore,
      warning: _storageError
          ? TextButton(
              onPressed: _save,
              child: const Text('Lưu thất bại · Thử lại'),
            )
          : null,
      onBank: () => setState(() => _offering = false),
      onMore: () => setState(_extend),
    );
  }

  Widget _afterBattle() {
    if (_offering) return _wager();
    final d = discovery;
    if (d == null) return _result();
    final plan = MutationPlan(
      widget.next!,
      widget.campaign.progress.evolution.at(widget.level + 1),
    );
    return DiscoveryView(
      discovery: d,
      robots: plan.affected[d.mutation] ?? {},
      onWorkshop: () => Navigator.pop(context, BattleExit.workshop),
      onContinue: () => setState(() => discovery = null),
    );
  }

  Widget _missionResult(Mission m, bool won, int bonus) => Column(
    children: [
      Text(
        m.result(won),
        style: TextStyle(
          color: won ? GcColors.core : GcColors.enemy,
          fontWeight: FontWeight.bold,
        ),
      ),
      if (bonus > 0)
        const Text(
          'Làm tốt, thêm ${Progress.missionPercent}% linh kiện',
          style: TextStyle(color: GcColors.energy),
        ),
    ],
  );

  String _reliefHint(Relief r) {
    final hint = r.left > 0
        ? 'Về Căn cứ, vào lại bài để bỏ một luật khó hoặc đổi bản đồ.'
        : 'Thua thêm ${r.next} lượt thì được bỏ một luật khó hoặc đổi bản đồ.';
    final message = 'Đã thua ${r.losses} lượt. $hint';
    if (r.losses < Relief.every || game.mission == null) return message;
    return '$message Ở Trinh sát, bạn có thể chọn “Về bài giữ tường” ngay mà không tốn lượt.';
  }

  Widget _result() {
    final won = _won;
    final campaign = widget.campaign.progress;
    final ahead =
        won && widget.next != null && campaign.available(widget.level + 1);
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ResultHeader(
                  won: won,
                  stars: game.stars,
                  still: campaign.reduced,
                  place: widget.level <= 5
                      ? 'Bài ${widget.level}'
                      : 'Chương ${chapterOf(widget.level)} · Bài ${stageOf(widget.level)}',
                  rewards: _rewards(),
                ),
                if (game.objective case final m?)
                  _missionResult(m, won, payout?.missionBonus ?? 0),
                CommandResult(campaign, _xpBefore, _save),
                const SizedBox(height: 12),
                if (game.extra > 0) ...[
                  ExtraSummary(
                    cleared: game.cleared,
                    lost: game.phase != Phase.won,
                    parts: extraParts,
                    best: campaign.extras[widget.level] ?? 0,
                    core: _core,
                  ),
                  const SizedBox(height: 10),
                ],
                _reasons(),
                if (!won)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(game.lossHint, textAlign: TextAlign.center),
                  ),
                if (campaign.relief[widget.level] case final r? when !won)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      _reliefHint(r),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: GcColors.energy),
                    ),
                  ),
                if (_storageError)
                  TextButton(
                    onPressed: _save,
                    child: const Text('Lưu thất bại · Thử lại'),
                  ),
                const SizedBox(height: 10),
                _shares(),
                const SizedBox(height: 10),
                _numbers(),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
          child: SizedBox(
            height: 54,
            child: Row(
              children: [
                _button('Căn cứ', () => Navigator.pop(context)),
                // Đã thắng thì bài về đủ luật, cần chọn lại đồ mang theo.
                if (widget.scenario.eased.isEmpty || !won)
                  _button('Chơi lại', _reset, fill: ahead ? null : _amber),
                if (ahead)
                  _button(
                    'Bài tiếp',
                    () => Navigator.pop(context, BattleExit.next),
                    fill: _amber,
                    icon: Icons.play_arrow_rounded,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Reward> _rewards() => [
    if (payout case final result?) ...[
      (
        icon: Icons.memory,
        text: 'linh kiện',
        label: result.newStars > 0
            ? '${result.newStars} sao mới +${30 * result.newStars}'
            : '',
        color: GcColors.energy,
        count: result.parts,
      ),
      if (widget.campaign.progress.bossOf(widget.level) case final kind?
          when result.firstWin)
        coreReward(kind),
      if (chapterOf(widget.level) >= 12 && stageOf(widget.level) == 5) ...[
        if (result.firstWin)
          (
            icon: Icons.diamond,
            text: 'Ngọc · ${Gem.drop(widget.level, 0).label}',
            label: '',
            color: GcColors.mutation,
            count: null,
          ),
        if (result.stars == 3 && result.newStars > 0)
          (
            icon: Icons.diamond,
            text: 'Ngọc 3 sao · ${Gem.drop(widget.level, 1).label}',
            label: '',
            color: GcColors.mutation,
            count: null,
          ),
      ],
      if (result.firstWin)
        (
          icon: Icons.lock_open_rounded,
          text:
              'Đã mở ${unlockLabel(widget.level, widget.campaign.progress, result: true)}',
          label: '',
          color: GcColors.core,
          count: null,
        ),
    ],
  ];

  Widget _reasons() => SteelPlate(
    radius: 14,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    child: Column(
      children: [
        for (final (i, reason) in game.starReasons.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.star_rounded,
                  size: 20,
                  color: i < game.stars
                      ? GcColors.energy
                      : GcColors.panelBorder,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Sao ${i + 1} · ${i < game.stars ? "Đạt" : "Trượt"} · $reason',
                    style: TextStyle(
                      color: i < game.stars ? GcColors.text : GcColors.enemy,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _shares() => SteelPlate(
    radius: 14,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    child: Column(
      children: [
        if (game.machine case final m?)
          ShareRow((
            icon: ArtIcon(m.kind.frame(true), size: 54, plain: m.kind.color),
            label: '${m.kind.label} · Chạy ${m.runs} lần',
            value:
                '${_number(m.dealt / 1000)} sát thương${m.kind == ZoneMachine.vent ? " · Đóng băng ${_number(m.freezeTicks / hz)} giây" : ""}',
            share: null,
            color: m.kind.color,
          )),
        if (game.mech case final m? when m.calls > 0)
          ShareRow((
            icon: SizedBox.square(
              dimension: 54,
              child: ArtIcon(m.rig.frame(), size: 54, plain: m.rig.color),
            ),
            label: '${m.rig.label} · Gọi ${m.calls} lần',
            value:
                '${_number(m.dealt ~/ 1000)} sát thương · Gánh ${game.mechShare}% trận',
            share: game.mechShare,
            color: m.rig.color,
          )),
        for (final t in game.history)
          ShareRow((
            icon: TowerIcon(
              t.type,
              coating: game.progress.command.paint(t.type),
              size: 54,
              tier: t.appearance,
              fusion: t.fusion,
              apex: t.apex,
            ),
            label:
                '${t.label} · ${t.fusion?.pair ?? t.type.element.label} · Cột ${t.column}${t.slot > columns ? " · H${slotRow(t.slot)}" : ""}${t.consumed
                    ? " (đã nhập)"
                    : t.sold
                    ? " (đã bán)"
                    : ""}',
            value: t.type == TowerType.ice
                ? '${(t.slowTicks / hz).toStringAsFixed(1)} s làm chậm'
                : '${_number(t.damage + t.damageFraction / 1000)} sát thương · ${game.contribution(t)}%',
            share: t.type == TowerType.ice ? null : game.contribution(t),
            color: GcColors.tower(t.type),
          )),
      ],
    ),
  );

  Widget _numbers() => SteelPlate(
    radius: 14,
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          game.gateWalls.length == 1
              ? 'Tường thép ${game.wall}/${game.maxWall} · ${game.tick ~/ hz} giây'
              : '${game.layout.gateName(game.weakestGate)} yếu nhất ${game.gateWalls[game.weakestGate]}/${game.gateMaxWalls[game.weakestGate]} · ${game.tick ~/ hz} giây',
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
          value: game.wall / game.maxWall,
          color: GcColors.core,
        ),
        const SizedBox(height: 10),
        Text('Quái đã hạ ${game.killed}  ·  Chạm tường thép ${game.touched}'),
        Text(
          'Năng lượng đã dùng ${_number(game.spent)}  ·  Dư ${_number(game.energy)}',
        ),
        if (game.objective case final m?)
          Text('${m.kind.label} · ${m.result(_won)}'),
        Text('Bùng sức ${game.overloads} lần'),
        if (game.bossActs)
          Text('Chặn được ${game.mother?.blocked ?? 0}/2 đòn lớn'),
        for (final pair in game.combos)
          if (!game.battleModules ||
              pair != Combo.burn && pair != Combo.ion ||
              game.bonus.containsKey(pair))
            Text(
              '${pair.label} thêm ${((game.bonus[pair] ?? 0) / 1000).round()} ${pair == Combo.ion ? "sát thương màng nhầy" : "sát thương"}',
              style: const TextStyle(color: GcColors.core),
            ),
      ],
    ),
  );
}
